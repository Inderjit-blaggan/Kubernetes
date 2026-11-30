# Plan: AWS Client VPN for private EKS API and nodes

Status: PROPOSED, awaiting approval. No files edited, no AWS changes made.

## 1. Objective / Ask

* **Core Problem Statement:** Replace the per-session SSM tunnel (`./eks.sh tunnel`) with a persistent AWS Client VPN so the laptop can reach the private EKS API endpoint and worker nodes in the VPC. Add a new Terraform module `modules/client-vpn` and a new layer that calls it, then apply it to dev. Scope is dev only. `02-eks` stays private (`endpoint_public_access = false`).
* **Target Environment:** macOS laptop as the client. AWS account `461729033839`, `dev`, `us-east-1`. Terraform >= 1.10, AWS provider `~> 5.60`. Cluster `my-eks-dev`, Kubernetes 1.36, private subnets across AZs. Layers run through `./eks.sh` with `TerraformExecutionRole` assumed by the provider and the state backend.
* **Prerequisites & Access:**
  - `TerraformExecutionRole` must be allowed to create `ec2:*ClientVpn*`, `acm:ImportCertificate`, `logs:*` for the connection-log group, and security group rules. Verify in `00-bootstrap` (not yet read; see Discovery).
  - Server and client certificates in ACM. Generated offline (easy-rsa) and stored outside the repo. Private keys never go in git or in `terraform.tfvars`.
  - The admin IAM principal (`iblaggan-tfuser` or its SSO role) must already be in `cluster_admin_arns` (access entries) so kubectl works over the VPN with the same kubeconfig.
  - Client VPN endpoint cost: about $0.10/hour per associated subnet plus $0.05/hour per connected user (see earlier estimate).

**Defaults I chose (approve or change in section 6):**
- Auth: mutual TLS with ACM certificates (no IdP). The alternative is SAML via IAM Identity Center.
- Associated subnets: 2 private subnets in different AZs (HA). One subnet halves the association cost but leaves the endpoint in one AZ.
- Client CIDR: `10.250.0.0/22`. Must not overlap the VPC CIDR. Confirm in Discovery.
- Split tunnel on. Only VPC-bound traffic goes through the VPN.
- DNS: push the VPC resolver (VPC CIDR base + 2) so the private EKS endpoint hostname resolves to private IPs.
- Connection logs to CloudWatch, 30-day retention.

## 2. Execution Plan (Sequential)

### 1. Discovery & Validation (read-only, done in next phase before writing code)
- Read `01-vpc/outputs.tf` and remote state (or `terraform output`) for `vpc_cidr` and `private_subnet_ids`. Confirm `10.250.0.0/22` does not overlap.
- Read `02-eks/outputs.tf` and `modules/eks-cluster/main.tf`. Identify the EKS-managed cluster security group ID (`cluster_security_group_id`) and the node security group used by `modules/eks-node-groups`. Confirm neither allows ingress from the VPN client CIDR yet.
- Read `00-bootstrap` IAM policy for `TerraformExecutionRole`. List any missing EC2 Client VPN, ACM, or CloudWatch actions.
- Read `./eks.sh` layer list and command dispatch. Confirm how a new layer folder is added. If the layer order is hardcoded, it needs a small edit.
- Check `02-eks/eks.tfplan`. It is a saved plan file and may be stale. Do not apply it.
- Check whether `02-eks` is already applied (read-only state check, `terraform state list` with the backend).

### 2. Implementation / Staging (after approval)
1. **New module `modules/client-vpn/`** with:
   - `main.tf`: `aws_ec2_client_vpn_endpoint` (mutual auth, server and client certificate ARNs, split tunnel, VPC DNS, connection log to a new CloudWatch log group), `aws_ec2_client_vpn_network_association` per subnet, `aws_ec2_client_vpn_authorization_rule` for VPC CIDR, and a security group for the endpoint with egress.
   - `variables.tf`: `vpc_id`, `subnet_ids`, `vpc_cidr`, `client_cidr_block`, `server_certificate_arn`, `client_certificate_arn`, `log_retention_days`, `tags`.
   - `outputs.tf`: `client_vpn_endpoint_id`, `dns_name`.
   - `README.md`: how to generate certs, the export command for the `.ovpn` file, and how to connect.
2. **Cluster access rules** (in the new layer, not in `02-eks`):
   - `aws_vpc_security_group_ingress_rule` on the EKS cluster security group: tcp/443 from `client_cidr_block`.
   - `aws_vpc_security_group_ingress_rule` on the node security group: from `client_cidr_block` for tcp/10250 (kubelet, for `kubectl logs/exec`) and tcp/443 if needed. Ports beyond that are a decision (section 6).
3. **New layer `accounts/461729033839/dev/us-east-1/02b-client-vpn/`** with `backend.tf`, `backend.hcl`, `provider.tf`, `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars`. Remote state reads `01-vpc` and `02-eks` outputs, as `03-platform` does. Layer order: after `02-eks`, before `03-platform`. Add it to `eks.sh` only if the layer list is hardcoded.
4. **Certificates:** generate server and client certs offline, import to ACM in `us-east-1`, put the ARNs in `terraform.tfvars`. Keys stay in `~/.config/...`, not the repo.
5. **Validate and plan:** `./eks.sh validate`, then `./eks.sh plan 02b-client-vpn`. Review the plan output with `| tail -n 80`.
6. **Apply** after the plan is reviewed: `./eks.sh apply 02b-client-vpn`.
7. **Client setup:** `aws ec2 export-client-vpn-client-configuration --client-vpn-endpoint-id <id>` to get the `.ovpn`, add the client cert and key, and connect with AWS VPN Client or OpenVPN.
8. **Connectivity test:** with the VPN up, `kubectl get nodes` using the existing kubeconfig. Keep `./eks.sh tunnel` off.
9. **03-platform:** `./eks.sh plan 03-platform` through the VPN, no tunnel. If it passes, the tunnel is no longer needed for this layer.

### 3. Rollback / Contingency
- **Apply fails mid-way:** re-run `plan` and `apply` (idempotent). Terraform state records what was created.
- **VPN connects but kubectl fails:** check DNS first (`nslookup <endpoint-host>` should return a 10.x address). Then check the cluster SG ingress rule. Then check that the admin ARN is in access entries.
- **Bad rule breaks the cluster:** revert the SG rule resources only, run `./eks.sh apply 02b-client-vpn`. Do not touch `02-eks` or nodes.
- **Full rollback:** `./eks.sh destroy 02b-client-vpn` (after the plan names it). Endpoint deletion takes several minutes. Keep the SSM tunnel working as fallback until the VPN is verified.
- **Cost stop:** delete associations or the endpoint when not needed.

## 3. Tool & MCP Matrix

| Stage | Tool / MCP Server | Scope (Read / Write / Admin) | Justification |
| :--- | :--- | :--- | :--- |
| Discovery | Shell (`grep`, `sed`, `ls`) | Read-only | Read layer, module, and `eks.sh` config |
| Discovery | `terraform state list` / `output` via `./eks.sh` | Read-only | Confirm `02-eks` state and VPC/cluster IDs |
| Discovery | AWS CLI `describe-*` (EC2, EKS, IAM) | Read-only | Confirm SG IDs, subnet CIDRs, IAM actions |
| Implementation | Filesystem edit (Write/Edit) | Write (repo only) | Create module and layer files |
| Implementation | ACM console / CLI `import-certificate` | Write | Store server and client certs |
| Execution | `./eks.sh validate` / `plan` | Read (plan only) | Show changes before apply |
| Execution | `./eks.sh apply 02b-client-vpn` | Write / Apply | Create endpoint, associations, rules, log group |
| Verification | `aws ec2 describe-client-vpn-*`, `kubectl get nodes` | Read-only | Confirm endpoint available and API reachable |

## 4. Verification & Exit Criteria

* **Validation Commands:**
  - `./eks.sh validate` exits 0 for the new layer.
  - `./eks.sh plan 02b-client-vpn | tail -n 60`: only creates, no destroys of existing resources.
  - `aws ec2 describe-client-vpn-endpoints --filters Name=tag:Project,Values=my-aws-eks-cluster --query 'ClientVpnEndpoints[].Status.Code'` returns `available`.
  - `aws ec2 describe-client-vpn-target-networks --client-vpn-endpoint-id <id> --query 'ClientVpnTargetNetworks[].Status.Code'` returns `associated` for each subnet.
  - With VPN connected: `nslookup <cluster-endpoint-host>` returns a private 10.x address.
  - With VPN connected: `curl -sk https://<cluster-endpoint-host>/healthz` returns `ok`.
  - With VPN connected: `kubectl get nodes` lists all nodes `Ready`.
  - With VPN connected and tunnel closed: `./eks.sh plan 03-platform` completes without the "API not reachable" message.
* **Definition of Done (DoD):**
  1. `02b-client-vpn` applied with no errors, and `02-eks` has no changes in its plan.
  2. Endpoint status is `available`, with 2 target networks in `associated` state (or 1, if that option is chosen).
  3. `kubectl get nodes` works from the laptop over the VPN, with no SSM tunnel running.
  4. `./eks.sh plan 03-platform` runs over the VPN with no tunnel.
  5. Certificate private keys and `.ovpn` files are not in git (`git status` clean for those paths).
  6. `README` in the module and the `eks.sh` docs are updated for the VPN workflow.

## 5. Estimated Token Budget & Footprint

* **Estimated Planning Input / Output:**
  - Input: ~18,000 tokens (planner.md, layer and module reads, grep output).
  - Output: ~3,500 tokens (this plan).
* **Estimated Execution Footprint:**
  - Multi-turn agent loop: discovery, then write files, then plan, then approved apply, then verification.
  - Expected tool output volume: Medium (1k–5k tokens) for discovery and plan output. Heavy (>5k) only if `terraform plan` is printed unfiltered.
  - Total Estimated Task Overhead: ~45,000 tokens.
* **Token Optimization Advice:**
  - Pipe `terraform plan` output through `tail -n 80` or `grep -E 'Plan:|will be|must be'`.
  - Read `modules/eks-cluster/main.tf` by line range (lines 50–125 cover the SG and access entries).
  - Do not print the `.ovpn` file or certificate contents into the chat.

## 6. Decisions needed before /work

1. **Auth:** mutual TLS with ACM certs (default), or SAML via IAM Identity Center?
2. **Subnets:** 2 AZs for HA (default, about $146/mo for associations), or 1 subnet for dev (about $73/mo)?
3. **Node access:** allow only tcp/10250 from the VPN (default, enough for `kubectl logs/exec`), or also other ports such as tcp/443 or NodePort ranges?
4. **Layer name and position:** `02b-client-vpn` (default, after `02-eks`), or another name?
5. **Certificates:** do you want me to generate them with easy-rsa and import them to ACM, or will you provide the ARNs?

Approve to proceed with /work, or tell me what to change.

## Execution Log

1. Discovery: VPC CIDR 10.100.0.0/16 (no overlap with 10.250.0.0/22). Private subnets selected: subnet-006f130b5c3a9ce95, subnet-0f634451e70c3ae50.
2. Discovery: DEVIATION. Node groups have no dedicated node SG. Workers use the EKS-managed cluster SG (`eks-cluster-sg-my-eks-dev-*`). Node kubelet rule targets that SG via `data.aws_eks_cluster`, not a node SG from `eks-node-groups`.
3. Discovery: `eks.sh` layer list is hardcoded. Added `02b-client-vpn` to `ALL_LAYERS` and the `--layer` help text only. `UP_LAYERS` and `DOWN_LAYERS` are unchanged, so `up`/`down` do not touch the VPN.
4. Edit: created `modules/client-vpn/` (main, variables, outputs, README).
5. Edit: created layer `accounts/461729033839/dev/us-east-1/02b-client-vpn/` (backend, provider, versions, variables, main, outputs, tfvars).
6. Certs: generated CA, server, and client1 with openssl in `~/.config/client-vpn/my-eks-dev/` (outside repo, keys chmod 600). Imported server cert (`certificate/e359924f-...`) and CA cert (`certificate/05bad27e-...`) to ACM. Client root is the CA cert.
7. Edit: `eks.sh` layer list updated (see step 3).
8. `./eks.sh --layer 02b-client-vpn init`: success.
9. `terraform validate`: success. `terraform fmt` applied to new files only. `./eks.sh validate` fails its fmt check on the pre-existing `accounts/461729033839/account.tfvars`, which was not touched.
10. `./eks.sh --layer 02b-client-vpn plan`: Plan 9 to add, 0 change, 0 destroy.
11. `./eks.sh --layer 02b-client-vpn --auto-approve apply`: success. Endpoint `cvpn-endpoint-0e11688f0235b4b1c`.
12. Verify: endpoint `available`; target networks both `associated`; auth rule `10.100.0.0/16`.
13. Verify: SG rules present. `sg-0c63179eb760953cf` (cluster SG) tcp/443 from 10.250.0.0/22; `sg-07a650ab60cade6c0` (EKS cluster SG) tcp/10250 from 10.250.0.0/22.
14. Client config built: `~/.config/client-vpn/my-eks-dev/client1.ovpn` (outside repo, contains private key, chmod 600).
15. NOT DONE: connecting the VPN from the laptop, `kubectl get nodes` over VPN, and `./eks.sh --layer 03-platform plan` over VPN. These need the user's VPN client and sudo.

## Execution Log (continued)

16. VPN connected with OpenVPN daemon (`sudo openvpn --config client1.ovpn --daemon`). Client `10.250.0.2` on utun8, AWS connection `active`.
17. Connectivity failed: TCP 443 and 10250 timed out. VPC DNS through tunnel worked. Route tables have no 10.250 route, but DNS return path works without one.
18. Reachability analysis `nia-06789df991298e587` (path `nip-0af70d729f945eeb1`) from endpoint ENI `eni-04579b429e95889ca` to EKS ENI `eni-0516549044107dcae`: no path, ENI_SG_RULES_MISMATCH. Source modeled as endpoint VPC IP 10.100.66.13, not client IP.
19. Edit: added `api_from_vpn_endpoint_sg` (443) and `nodes_kubelet_from_vpn_endpoint_sg` (10250) in layer 02b, referencing endpoint SG `sg-02baf815db96638b2`. Plan 2 to add; applied.
20. Verify: TCP 443 to EKS endpoint succeeds, `/healthz` returns `ok`. TCP 10250 to node 10.100.95.54 succeeds.
21. kubeconfig written to `~/.config/client-vpn/my-eks-dev/kubeconfig` (separate from ~/.kube/config) using `--role-arn TerraformExecutionRole`. Without the role, cluster returns "must be logged in": `terraform-user` is not in admin access entries.
22. `kubectl get nodes`: 1 node Ready (ip-10-100-95-54, v1.36.5-eks). Namespaces: default, kube-node-lease, kube-public, kube-system.
23. `03-platform` plan through VPN, tunnel closed (run directly with terraform, since eks.sh waits for tunnel): Plan 17 to add, 0 change, 0 destroy. Not applied.
24. Open: the two CIDR-based rules from step 2 and the two `(test)` endpoint-SG rules remain. Decide whether to keep both or remove the CIDR rules.

25. `03-platform` applied through VPN, tunnel closed: 17 added, 0 changed, 0 destroyed (plan saved as `03-platform.tfplan` in its layer folder, gitignored).
26. Verify: argocd-server, repo-server, redis, and other ArgoCD deployments 1/1 Running. aws-load-balancer-controller 1/1 Running. aws-node, coredns (2), ebs-csi controller (2) and node, eks-pod-identity-agent, and kube-proxy Running.
