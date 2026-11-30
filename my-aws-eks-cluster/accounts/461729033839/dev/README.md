# Dev account, us-east-1

Builds the dev EKS environment for BLAGGAN: state, network, cluster, add-ons, load balancing, ArgoCD and a test app.

## Key points

- **Build everything:** `./eks.sh validate`, then `./eks.sh up` from the repo root. `up` builds `02b-client-vpn` and then pauses before `03-platform` until the VPN is connected.
- **Connect the client VPN** when `up` asks for it. The steps are in "Connect to the cluster from a terminal" below. Keep it connected until `up` finishes.
- **One-time admin setup** comes first: create `TerraformExecutionRole` and the Terraform user's policy. Terraform never creates these.
- **Everything runs as `iblaggan-tfuser`.** Terraform layers assume `TerraformExecutionRole` for AWS resources. EKS lookups and the VPN steps use the same profile.
- **Audit logging** is set up for dev but not switched on: `00-audit` has `enable_audit_trail = false` until the logging account exists.
- **Values come from** `../../account.tfvars` and `region.tfvars`. Change them there, not in the layers.

<details>
<summary><strong>Values used in this folder</strong></summary>

| Variable | File | Value |
|---|---|---|
| `aws_account_id` | `account.tfvars` | `461729033839` |
| `environment` | `account.tfvars` | `dev` |
| `terraform_role_name` | `account.tfvars` | `TerraformExecutionRole` |
| `terraform_user_name` | `account.tfvars` | `terraform-user` |
| `state_bucket` | `account.tfvars` | `terraform-bootstrap-state-461729033839-blaggan-dev-us-east-1` |
| `aws_region` | `region.tfvars` | `us-east-1` |
| `availability_zones` | `region.tfvars` | `us-east-1a`, `us-east-1b`, `us-east-1c` |
| `cluster_name` | `02-eks/terraform.tfvars` | `my-eks-dev` |
| `cluster_version` | `02-eks/terraform.tfvars` | `1.36` |
| Node group | `02-eks/terraform.tfvars` | One `system` node, `t3.medium`, 50 GB, min/max/desired 1 |
| `admin_principal_arns` | `02-eks/terraform.tfvars` | `TerraformExecutionRole` |
| `gitops_repo_url` | `03-platform/terraform.tfvars` | Empty until the GitOps repo exists |
| `argocd_version` | `03-platform/terraform.tfvars` | `7.7.13` |

</details>

<details>
<summary><strong>Prerequisites: admin setup (one time)</strong></summary>

An administrator creates the Terraform execution role and lets the Terraform user assume it. Use the root login or an IAM admin user. Root can create roles but can't assume them, so use it for this step only.

Trust policy for the role. The principal is the Terraform user:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": "arn:aws:iam::461729033839:user/terraform-user" },
    "Action": "sts:AssumeRole"
  }]
}
```

Attach `AdministratorAccess` for now, and set the maximum session duration to 1 hour. Narrow it once the layers work.

Inline policy on `terraform-user`, named `AssumeTerraformExecutionRole`:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": "sts:AssumeRole",
    "Resource": "arn:aws:iam::461729033839:role/TerraformExecutionRole"
  }]
}
```

Console: IAM, Roles, Create role, Custom trust policy. Attach the permission, name the role `TerraformExecutionRole`, and set the session duration. Then add the inline policy to `terraform-user`.

CLI: save both policies as `trust.json` and `assume.json`, then run with an admin profile:

```bash
aws-vault exec <admin-profile> -- aws iam create-role \
  --role-name TerraformExecutionRole \
  --assume-role-policy-document file://trust.json \
  --max-session-duration 3600

aws-vault exec <admin-profile> -- aws iam attach-role-policy \
  --role-name TerraformExecutionRole \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

aws-vault exec <admin-profile> -- aws iam put-user-policy \
  --user-name terraform-user \
  --policy-name AssumeTerraformExecutionRole \
  --policy-document file://assume.json
```

Delete `trust.json` and `assume.json` afterward, and delete any root access keys.

</details>

<details>
<summary><strong>Prerequisites: local tools and profiles</strong></summary>

**The Terraform user.** Create an IAM user named `terraform-user` with an access key. Store the key in aws-vault as the profile `iblaggan-tfuser`. Never paste keys into chat or commit them.

**Tunnel permissions on `terraform-user`.** Terraform needs only `AssumeRole`. The tunnel also needs to find the cluster and its node, and open an SSM session to that node. Add a second inline policy, named `TunnelAccess`, to `terraform-user`. It allows only those calls, and the session is limited to instances tagged as this cluster's nodes:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DescribeClusterEndpoint",
      "Effect": "Allow",
      "Action": "eks:DescribeCluster",
      "Resource": "arn:aws:eks:us-east-1:461729033839:cluster/my-eks-dev"
    },
    {
      "Sid": "FindClusterNodes",
      "Effect": "Allow",
      "Action": "ec2:DescribeInstances",
      "Resource": "*"
    },
    {
      "Sid": "PortForwardDocument",
      "Effect": "Allow",
      "Action": "ssm:StartSession",
      "Resource": "arn:aws:ssm:us-east-1::document/AWS-StartPortForwardingSessionToRemoteHost"
    },
    {
      "Sid": "PortForwardClusterNodesOnly",
      "Effect": "Allow",
      "Action": "ssm:StartSession",
      "Resource": "arn:aws:ec2:us-east-1:461729033839:instance/*",
      "Condition": {
        "StringEquals": { "aws:ResourceTag/kubernetes.io/cluster/my-eks-dev": "owned" }
      }
    }
  ]
}
```

Attach it with the CLI, using an admin profile:

```bash
aws-vault exec <admin-profile> -- aws iam put-user-policy \
  --user-name terraform-user \
  --policy-name TunnelAccess \
  --policy-document file://tunnel.json
```

Delete `tunnel.json` afterward. The Terraform role keeps all AWS permissions. These extra permissions are read-only, plus the one session type the tunnel uses.

**Checks:**

```bash
AWS_REGION=us-east-1 aws-vault exec iblaggan-tfuser -- aws sts get-caller-identity   # Arn should be user/terraform-user
AWS_REGION=us-east-1 aws-vault exec iblaggan-tfuser -- aws eks describe-cluster --name my-eks-dev --query cluster.status  # should print ACTIVE once 02-eks exists
terraform version                                                                    # 1.10.0 or later
openvpn --version | head -1                                                          # needed for the client VPN (brew install openvpn)
```

</details>

<details>
<summary><strong>Run order</strong></summary>

The wrapper runs the layers in order, with checks and prompts.

| Step | Layer | Creates |
|---|---|---|
| 1 | `00-bootstrap` | State bucket (local state for now) |
| 2 | `01-vpc` | Networking and interface endpoints |
| 3 | `02-eks` | Cluster and one dev node |
| 4 | `02b-client-vpn` | Client VPN endpoint and SG rules for the API and nodes. Pauses here until you connect the VPN |
| 5 | `03-platform` | Add-ons, AWS Load Balancer Controller, ArgoCD, root Application (needs the VPN) |
| Optional | `00-audit` | CloudTrail, once the logging account is set up |

Build everything:

```bash
cd ~/Desktop/Desktop-mac/work/kubernetes/my-aws-eks-cluster
./eks.sh validate
./eks.sh up
```

When `up` reaches `03-platform`, it checks the API every 10 seconds for up to 10 minutes. If the VPN isn't connected, it prints the steps and waits. Connect the VPN in another terminal (see the next section) and `up` continues on its own.

To run one layer, add `--layer`:

```bash
./eks.sh --layer 02-eks plan
./eks.sh --layer 02-eks apply
```

Resume a partial run with `./eks.sh --from 03-platform up`.

Read each plan before you apply it. A clean first run of `00-bootstrap` adds about 14 resources, and a rerun on an existing bootstrap shows no changes.

</details>

<details>
<summary><strong>Platform layer: add-ons, load balancing and ArgoCD</strong></summary>

**Managed add-ons** (`modules/eks-addons`):

- `eks-pod-identity-agent`, which must come first.
- `coredns` and `kube-proxy`.
- `vpc-cni` with prefix delegation, using its own Pod Identity role.
- `aws-ebs-csi-driver`, using its own Pod Identity role with `AmazonEBSCSIDriverPolicy`.

**AWS Load Balancer Controller** (`modules/aws-lb-controller`):

- The official v2.13.3 IAM policy, in `iam-policy.json`, on a Pod Identity role.
- Helm chart `aws-load-balancer-controller` version `1.13.3`. The chart version and policy version must match, so check both on upgrade.
- `region` and `vpcId` are set explicitly, because pods can't reach the instance metadata service.

**ArgoCD** (`modules/argocd-bootstrap`):

- Helm chart `argo-cd` version `7.7.13`, in the `argocd` namespace, with a ClusterIP service.
- The root Application is created only when `gitops_repo_url` is set. See the GitOps section in the root README.

**Reaching the API.** The cluster endpoint is private only. `03-platform` uses the Helm provider, which needs the API. From your Mac, the client VPN (`02b-client-vpn`) provides that:

1. `02b-client-vpn` creates a Client VPN endpoint in two private subnets. It authenticates clients with mutual TLS, using certificates from ACM.
2. Clients get addresses in `10.250.0.0/22` and can reach the VPC, including the private API endpoint.
3. Two SG rules on the EKS cluster security groups allow VPN clients to reach the API on tcp/443 and worker nodes on tcp/10250 (`kubectl logs` and `exec`).
4. Terraform and `kubectl` use the real endpoint hostname, so TLS checks pass with no `/etc/hosts` edits.

The fallback SSM tunnel (`./eks.sh tunnel`) is still in the wrapper. It is not part of `up` or `down`. The "Tunnel permissions" note above applies only to it.

### Connect to the cluster from a terminal

Use these steps in a fresh terminal. Each command is a single line.

**1. Check whether the VPN is already connected.** If this prints a `10.250.x.x` address, skip to step 3.

```bash
ifconfig | grep 'inet 10.250'
```

**2. Start the VPN.** Enter your Mac password when `sudo` asks.

```bash
sudo /opt/homebrew/sbin/openvpn --config ~/.config/client-vpn/my-eks-dev/client1.ovpn --daemon --log ~/.config/client-vpn/my-eks-dev/openvpn.log --writepid ~/.config/client-vpn/my-eks-dev/openvpn.pid
```

Check that the tunnel came up. The first command should print a `10.250.x.x` address. If it doesn't, read the log.

```bash
ifconfig | grep 'inet 10.250'
```

```bash
tail -n 20 ~/.config/client-vpn/my-eks-dev/openvpn.log
```

**3. Point kubectl at the cluster.** Run this once, or after the cluster is recreated.

```bash
cd ~/Desktop/Desktop-mac/work/kubernetes/my-aws-eks-cluster
./eks.sh kubeconfig
export KUBECONFIG=~/.config/client-vpn/my-eks-dev/kubeconfig
```

**4. Check the cluster.** The kubeconfig gets its token through `aws-vault`, so run kubectl through it.

```bash
aws-vault exec iblaggan-tfuser -- kubectl get nodes
```

```bash
aws-vault exec iblaggan-tfuser -- kubectl get pods -A
```

**5. Check the platform.** Open the ArgoCD UI through a port-forward, which keeps running until you press Ctrl-C.

```bash
aws-vault exec iblaggan-tfuser -- kubectl -n argocd port-forward svc/argocd-server 8080:443
```

Then open **https://localhost:8080**. Accept the self-signed certificate warning. The username is `admin`. Get the initial password in another terminal:

```bash
aws-vault exec iblaggan-tfuser -- kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

Change the password after the first login. ArgoCD then deletes the initial-password secret.

**6. Disconnect when finished.**

```bash
sudo kill $(cat ~/.config/client-vpn/my-eks-dev/openvpn.pid)
```

**If the API doesn't answer:** the VPN is down, or the client config is stale. `./eks.sh up` and `./eks.sh down` both wait for the API and print this same advice. After a recreate, regenerate `client1.ovpn` with the new endpoint ID:

```bash
ENDPOINT=$(aws-vault exec iblaggan-tfuser -- aws ec2 describe-client-vpn-endpoints --query 'ClientVpnEndpoints[0].ClientVpnEndpointId' --output text) && aws-vault exec iblaggan-tfuser -- aws ec2 export-client-vpn-client-configuration --client-vpn-endpoint-id "$ENDPOINT" --output text > ~/.config/client-vpn/my-eks-dev/client1.ovpn
```

The export writes the config without the client certificate. Append the certificate and key from `~/.config/client-vpn/my-eks-dev/` as `<cert>` and `<key>` blocks to the same `client1.ovpn`, then connect again. The steps are in `modules/client-vpn/README.md`.

</details>

<details>
<summary><strong>Verify the test app</strong></summary>

With the VPN connected and the kubeconfig set up (see "Connect to the cluster from a terminal"), check each part:

```bash
aws-vault exec iblaggan-tfuser -- kubectl -n kube-system get deploy aws-load-balancer-controller
aws-vault exec iblaggan-tfuser -- kubectl -n argocd get applications
aws-vault exec iblaggan-tfuser -- kubectl -n nginx-test get ingress nginx-test
```

When the ingress shows an ADDRESS (the ALB DNS name), check it from your Mac. No tunnel is needed for this:

```bash
curl -s http://<ADDRESS>/
```

You should see "BLAGGAN EKS dev: nginx test is replying". The ALB can take a minute or two to pass its health check after the first sync.

Kubectl calls go through the VPN, so keep it connected while you use them.

</details>

<details>
<summary><strong>Tear down</strong></summary>

Tear down removes the platform, the VPN, the cluster and the VPC. It keeps `00-bootstrap` (the state bucket). The order matters:

1. **Connect the VPN first.** `03-platform` is removed through the EKS API, so the API must answer. Use the steps in "Connect to the cluster from a terminal".
2. **Run the wrapper teardown:**

```bash
cd ~/Desktop/Desktop-mac/work/kubernetes/my-aws-eks-cluster
./eks.sh down
```

   This destroys `03-platform`, then `02b-client-vpn`, then `02-eks`, then `01-vpc`. It asks before each destroy. Add `--auto-approve` to skip the prompts.

3. **Disconnect the VPN** after the `02b-client-vpn` destroy. The endpoint is gone by then, so the connection drops:

```bash
sudo kill $(cat ~/.config/client-vpn/my-eks-dev/openvpn.pid)
```

4. **`00-bootstrap` is kept.** The wrapper never destroys it, and its state bucket has `prevent_destroy`. To remove it, do so by hand after the other layers are gone.

Resources outside Terraform are not removed by `down`:

- **ACM certificates** for the VPN (imported with `aws acm import-certificate`). Delete them after the endpoint is gone:

```bash
aws-vault exec iblaggan-tfuser -- aws acm delete-certificate --certificate-arn <server_certificate_arn>
aws-vault exec iblaggan-tfuser -- aws acm delete-certificate --certificate-arn <ca_certificate_arn>
```

- **Local VPN files** in `~/.config/client-vpn/my-eks-dev/`, including the private keys. Delete them when you no longer need them: `rm -rf ~/.config/client-vpn/my-eks-dev`.

</details>

<details>
<summary><strong>Audit logging</strong></summary>

Audit logging has two parts:

- **CloudTrail trail** (`00-audit`): records AWS API calls and reads and writes of the state files.
- **Audit log bucket** (`modules/audit-log-bucket`): stores the logs in a separate logging account with Object Lock, so a compromised dev account can't erase its own history.

**Dev: not switched on yet.** `00-audit/terraform.tfvars` has `enable_audit_trail = false`. Setting it to `true` requires these values from the logging account, and the plan fails without them:

- `audit_bucket_name`: the bucket from `modules/audit-log-bucket`, run in the logging account.
- `audit_kms_key_arn`: the key from the same run.
- `is_organization_trail`: `true` only if dev is the AWS Organizations management account. Otherwise `false`, which records this account only.

Setup order:

1. Run `modules/audit-log-bucket` in the logging account with `enabled = true`, its `bucket_name`, and the management account ID.
2. Copy its `bucket_name` and `kms_key_arn` outputs into `00-audit/terraform.tfvars`.
3. Set `enable_audit_trail = true`, then run `./eks.sh --layer 00-audit plan` and `apply`.

**Prod:** not set up. It will get the same setup later, with its own logging account and trail.

</details>

<details>
<summary><strong>Troubleshooting</strong></summary>

| Symptom | Cause | Fix |
|---|---|---|
| `Roles may not be assumed by root accounts` | The Terraform profile uses root keys | Use `iblaggan-tfuser` with the Terraform user's keys |
| `not authorized to perform: sts:AssumeRole` | The role or the inline policy is missing | Redo the admin setup |
| `AccessDenied ... terraform-user ... explicit deny` on the `.tflock` or state file | The backend is writing as the Terraform user, not the role | Check the `assume_role` line in the layer's `backend.hcl`, then `init -reconfigure` |
| `InvalidClientTokenId` | The access key is deleted or stale | Create a new key and update the aws-vault profile |
| `Missing Region` | No region set | The wrapper sets it. Otherwise use `AWS_REGION=us-east-1` |
| `BucketAlreadyExists` | The state bucket name is taken | Change `product` in `00-bootstrap/terraform.tfvars` |
| `the EKS API ... is not reachable` / `EKS API still unreachable after 10 minutes` | The client VPN is not connected | Connect it (see "Connect to the cluster from a terminal"). Check with `ifconfig \| grep 'inet 10.250'` |
| `the server has asked for the client to provide credentials` | kubeconfig points at the wrong identity | Run `./eks.sh kubeconfig`. It must assume `TerraformExecutionRole` |
| `no running node found` | Node not up, or 02-eks not applied | Check `./eks.sh --layer 02-eks output`, then the node in the EC2 console |
| VPN connects but `curl /healthz` times out | Client config is stale (old endpoint ID), or the rules for the endpoint's security group are missing | Regenerate `client1.ovpn` for the current endpoint ID. Check `./eks.sh --layer 02b-client-vpn plan` shows no changes |
| `SSO session has expired` | The shell's default AWS profile expired | Run the command through `aws-vault exec iblaggan-tfuser -- ...` |
| Pods stay `Pending` on the single node | Not enough CPU or memory on one `t3.medium` | Add a second node in `02-eks/terraform.tfvars` and run `up --from 02-eks` |
| `formatting differs` in `validate` | A file isn't formatted | Run `./eks.sh fmt` once |
| `terraform: command not found` | Terraform isn't on the PATH | Install 1.10.0 or later |
| Warnings about undeclared `state_bucket` or `availability_zones` | Variables passed to layers that don't declare them | Harmless. Can be cleaned up by moving values into the layer's tfvars |

</details>
