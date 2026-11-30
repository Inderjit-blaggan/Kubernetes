# Plan: correct Terraform deployment flow, wrapper, README, and recreate 02b + 03

Status: PROPOSED, awaiting approval. No files edited, no AWS changes made.

## 1. Objective / Ask

* **Core Problem Statement:** The wrapper (`eks.sh`) and README still describe the old flow, with an SSM tunnel step that is not a layer, and they don't know about the new `02b-client-vpn` layer. Fix the flow to match how the platform is actually deployed, add VPN and kubectl instructions to the README, then destroy `03-platform` and `02b-client-vpn` and recreate them using the corrected wrapper.
* **Target Environment:** macOS, zsh, aws-vault profile `iblaggan-tfuser`, account `461729033839`, dev, us-east-1. Cluster `my-eks-dev`.
* **Prerequisites & Access:**
  - The VPN must be connected before `03-platform` is destroyed or applied. Helm releases need the API.
  - ACM certificates and `~/.config/client-vpn/my-eks-dev/` files stay. Only the endpoint and its rules are recreated.
  - `00-bootstrap` is never touched. `01-vpc` and `02-eks` are not changed.

**Target flow**

| # | Layer | Purpose | Notes |
|---|---|---|---|
| 1 | `00-bootstrap` | State bucket, Terraform role | Unchanged |
| 2 | `01-vpc` | VPC, subnets | Unchanged |
| 3 | `02-eks` | EKS cluster, node group | Unchanged. Endpoint stays private |
| 4 | `02b-client-vpn` | Client VPN and SG rules. Replaces the SSM tunnel step | Wrapper pauses until the API answers |
| 5 | `03-platform` | Add-ons, LB controller, ArgoCD | Needs the API through the VPN |

**Decisions I'm proposing (approve or change in section 6)**
- The SSM tunnel is removed from the `up`/`down` flow. `./eks.sh tunnel` stays as a documented fallback command.
- `02b` is in the `up` order, after `02-eks` and before `03-platform`. It is in the `down` order before `02-eks`.

## 2. Execution Plan (Sequential)

### 1. Discovery & Validation (read-only, before edits)
- Re-read `eks.sh` lines 17–20 (layer arrays), 156–225 (tunnel functions), 226–320 (layer actions and `up`/`down`), and 376–421 (dispatch). Confirm nothing else depends on `node_id`, `eks_host`, or `cmd_tunnel`.
- Confirm `02b` state: `./eks.sh --layer 02b-client-vpn plan` should show no changes before the edit.
- Confirm `03-platform` state: plan should show no changes, and the 17 resources should exist.
- Confirm the VPN is connected. Check `ifconfig | grep 'inet 10.250'`, then `curl -sk https://<endpoint>/healthz`.

### 2. Implementation / Staging (after approval)

**A. Wrapper (`eks.sh`)**
1. Layer arrays:
   - `UP_LAYERS=(00-bootstrap 01-vpc 02-eks 02b-client-vpn 03-platform)`
   - `DOWN_LAYERS=(03-platform 02b-client-vpn 02-eks 01-vpc)`
   - `ALL_LAYERS` already has `02b-client-vpn`.
2. Replace `wait_for_tunnel` with `wait_for_api`. It reads the endpoint with `aws eks describe-cluster`, checks `https://<endpoint>/healthz` with curl, and polls every 10 seconds for up to 10 minutes. If the API doesn't answer, it prints: "Connect the client VPN (see README: Connect to the cluster) and the wrapper will continue." It drops the `/etc/hosts` check.
3. `plan_layer`, `apply_layer`, and `destroy_layer` call `wait_for_api` for `03-platform`. `destroy_layer` for `02b-client-vpn` and `02-eks` doesn't need the API.
4. `up`: after `02b` apply, pause with the VPN prompt. The wrapper continues once the API answers.
5. `down`: runs `03-platform` (needs API), then `02b`, then `02-eks`, then `01-vpc`. Keep the confirmation prompts.
6. Keep `./eks.sh tunnel` as a fallback. It is not part of `up`/`down`. Remove the `/etc/hosts` handling from the main path only if the fallback is also dropped. (Decision in section 6.)
7. New command `./eks.sh kubeconfig`: writes `~/.config/client-vpn/my-eks-dev/kubeconfig` with `--role-arn TerraformExecutionRole`, using `aws-vault exec iblaggan-tfuser`. Replaces the manual step.
8. Update `usage()` (lines 36–70) to list `02b-client-vpn`, `kubeconfig`, and the fallback `tunnel`.
9. `./eks.sh fmt`: the check currently fails on `accounts/461729033839/account.tfvars`, which was already unformatted. Fix it with `terraform fmt` (see decision 3).

**B. README**
1. Root `README.md`:
   - Update the flow table (lines ~100–110) to the 5-step flow.
   - Replace the tunnel mention at lines 8, 60, 76, 87, 93, 105, 150 with the VPN.
2. `accounts/461729033839/dev/README.md`:
   - Replace the "Reaching the API" section (lines 213–245) with the VPN flow.
   - Add a section **"Connect to the cluster from a terminal"** with these steps:
     1. Check the VPN: `ifconfig | grep 'inet 10.250'`.
     2. Start the VPN with the `sudo openvpn --daemon` command.
     3. Set `KUBECONFIG`: `export KUBECONFIG=~/.config/client-vpn/my-eks-dev/kubeconfig`.
     4. Check the cluster: `aws-vault exec iblaggan-tfuser -- kubectl get nodes`, then `kubectl get pods -A`.
     5. Check ArgoCD: `aws-vault exec iblaggan-tfuser -- kubectl -n argocd port-forward svc/argocd-server 8080:443`, then open `https://localhost:8080`.
     6. Get the ArgoCD password: `aws-vault exec iblaggan-tfuser -- kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`.
     7. Disconnect: `sudo kill $(cat ~/.config/client-vpn/my-eks-dev/openvpn.pid)`.
   - Add a "Recreate the VPN and platform" section with the commands in step 3 below.
3. Layer table and "Reaching the API" text: remove the tunnel instructions, leaving the VPN as the normal path.

**C. Recreate (destructive, after A and B are reviewed)**
1. Connect the VPN. The old endpoint is still running, so this only confirms the API is reachable before the destroy.
2. `./eks.sh --layer 03-platform plan`, then `./eks.sh --layer 03-platform destroy`. This removes 17 resources: ArgoCD, the LB controller, the add-ons, and their IAM roles and Pod Identity associations.
3. Disconnect the VPN. Destroying `02b` doesn't need the API.
4. `./eks.sh --layer 02b-client-vpn plan`, then `./eks.sh --layer 02b-client-vpn destroy`. The endpoint takes several minutes to delete. This also removes the CIDR and `(test)` endpoint-SG rules.
5. Recreate with the corrected flow: `./eks.sh --from 02b-client-vpn up`.
   - The wrapper applies `02b`. It then pauses for the VPN.
   - Regenerate `client1.ovpn` with the new endpoint ID (the old one is gone).
   - Connect, and the wrapper continues to `03-platform`.
6. Verify (section 4).

### 3. Rollback / Contingency
- **Destroy of 03 fails midway (Helm finalizers, CRDs):** re-run `./eks.sh --layer 03-platform destroy`. If a Helm release is stuck, delete it with `kubectl` through the VPN, then re-run destroy. Do not touch `02-eks`.
- **VPN drops during 03 destroy:** reconnect and re-run. Terraform state records progress.
- **Recreate fails at `02b`:** re-run `./eks.sh --layer 02b-client-vpn apply`. The plan is saved as `02b-client-vpn.tfplan`, which is gitignored.
- **New endpoint not reachable:** check the endpoint-SG rules in `02b` (they reference the new endpoint SG, so they're recreated by the apply).
- **Wrapper change breaks `up`:** revert `eks.sh` from git. The repo is not under git on this checkout, so keep a backup copy before editing (for example `eks.sh.bak`).

## 3. Tool & MCP Matrix

| Stage | Tool / MCP Server | Scope (Read / Write / Admin) | Justification |
| :--- | :--- | :--- | :--- |
| Discovery | Shell (`grep`, `sed`, `ifconfig`, `curl`) | Read-only | Confirm wrapper, state, and VPN |
| Implementation | Edit / Write | Write (repo only) | Wrapper, README, and tfvars |
| Implementation | `terraform fmt` | Write (repo only) | Fix formatting on `account.tfvars` if approved |
| Execution | `./eks.sh ... plan` | Read (plan only) | Show changes before every destroy and apply |
| Execution | `./eks.sh --layer 03-platform destroy` | Write / Destroy | Remove the platform (17 resources) |
| Execution | `./eks.sh --layer 02b-client-vpn destroy` | Write / Destroy | Remove the VPN endpoint and rules |
| Execution | `./eks.sh --from 02b-client-vpn up` | Write / Apply | Recreate VPN and platform |
| Verification | `kubectl`, `curl`, `aws ec2 describe-client-vpn-*` | Read-only | Confirm the flow end to end |

## 4. Verification & Exit Criteria

* **Validation Commands:**
  - `./eks.sh fmt` and `./eks.sh validate` exit 0 for all layers.
  - `bash -n eks.sh` exits 0 (syntax check).
  - `./eks.sh --layer 02b-client-vpn plan | tail -n 20` shows the expected creates (no destroys).
  - After recreate: `aws ec2 describe-client-vpn-endpoints --query 'ClientVpnEndpoints[].Status.Code'` returns `available`.
  - With VPN connected: `curl -sk https://<endpoint>/healthz` returns `ok`.
  - `kubectl get nodes` lists the node `Ready`.
  - `./eks.sh --layer 03-platform plan | tail -n 20` shows no changes after recreate.
* **Definition of Done (DoD):**
  1. `eks.sh` `up` order is 00 → 01 → 02 → 02b → 03, and `down` order is 03 → 02b → 02 → 01.
  2. `eks.sh` has no `/etc/hosts` handling in the `up`/`down` path.
  3. README has a "Connect to the cluster from a terminal" section, with aws-vault commands, that matches the working steps.
  4. The old `03-platform` and `02b` resources were destroyed, then recreated from the corrected flow.
  5. ArgoCD, the LB controller, and the managed add-ons are `Running` again, and `kubectl get nodes` works through the VPN.
  6. The `plans/terraform-flow.md` log is updated with every step.

## 5. Estimated Token Budget & Footprint

* **Estimated Planning Input / Output:**
  - Input: ~25,000 tokens (planner, worker, prior context).
  - Output: ~4,000 tokens (this plan).
* **Estimated Execution Footprint:**
  - Multi-turn agent loop: discovery, edits, plan, destroy 03, destroy 02b, recreate, verify.
  - Expected tool output volume: Medium. Heavy only if `terraform plan` is printed unfiltered.
  - Total Estimated Task Overhead: ~70,000 tokens.
* **Token Optimization Advice:**
  - Pipe plan output through `tail -n 40` or `grep -E 'Plan:|will be'`.
  - Edit `eks.sh` by line range. Don't dump the whole file.
  - Don't print the `.ovpn` or key files.

## 6. Decisions needed before /work

1. **Tunnel:** remove the SSM tunnel from `up`/`down` and keep `./eks.sh tunnel` as a fallback (recommended), or remove the tunnel command entirely?
2. **Old rules:** after recreate, keep only the endpoint-SG rules (recommended) and drop the CIDR-based rules, or keep both?
3. **Formatting:** run `terraform fmt` on `accounts/461729033839/account.tfvars` so `./eks.sh validate` passes? This is a whitespace-only change to a file I did not write.
4. **Destroy and recreate:** confirm you want `03-platform` (17 resources) and `02b-client-vpn` destroyed and recreated. The ArgoCD state has no repo connected, so there's no GitOps data to lose.
5. **Kubeconfig command:** add `./eks.sh kubeconfig` (recommended), or keep the manual `aws eks update-kubeconfig` step in the README?

Approve to proceed with /work, or tell me what to change.

## Execution Log

1. Edits: eks.sh (layer order, wait_for_api, kubeconfig command, usage), root and dev READMEs. Backup at eks.sh.bak. `terraform fmt` on account.tfvars. `aws-vault exec iblaggan-tfuser -- ./eks.sh validate` passes.
2. Pre-destroy plans for 02b and 03: no changes.
3. Destroyed 03-platform through the VPN: 17 destroyed.
4. Destroyed 02b-client-vpn: 11 destroyed.
5. Recreated 02b-client-vpn: 11 added. New endpoint cvpn-endpoint-0dc23ad9723ca1614.
6. Removed CIDR rules and test rules from 02b; kept endpoint-SG rules: 2 added, 4 destroyed.
7. Rebuilt client1.ovpn for the new endpoint. Old daemon left running on the old config; restarted with pkill and a fresh daemon.
8. `./eks.sh --from 03-platform --auto-approve up`: 17 added. API reachable through the VPN.
9. Verify: 1 node Ready. No non-running pods. ArgoCD deployments and aws-load-balancer-controller 1/1. Terraform plan for 03-platform: no changes.

## Verification

| DoD item | Result | Evidence |
| :--- | :--- | :--- |
| 1. `up` order 00→01→02→02b→03, `down` 03→02b→02→01 | PASS | `eks.sh:21-22` `UP_LAYERS=(00-bootstrap 01-vpc 02-eks 02b-client-vpn 03-platform)`, `DOWN_LAYERS=(03-platform 02b-client-vpn 02-eks 01-vpc)` |
| 2. No `/etc/hosts` handling in `up`/`down` path | PASS | grep of `plan_layer`, `apply_layer`, `destroy_layer`, `cmd_up`, `cmd_down`, `wait_for_api` for `hosts`/`tunnel` returns nothing |
| 3. README "Connect to the cluster" section matches working steps | GAP | Section present (`dev/README.md:223`) and uses `aws-vault exec iblaggan-tfuser -- kubectl`. Not yet run: `./eks.sh kubeconfig` (kubeconfig came from a manual `update-kubeconfig`), and the ArgoCD port-forward and password steps after recreate |
| 4. Old 03 and 02b destroyed, then recreated from corrected flow | PASS | `destroy03.out`: "Destroy complete! Resources: 17 destroyed."; `destroy02b.out`: "11 destroyed."; `recreate02b-apply.out`: "11 added"; `up03.out`: "Apply complete! Resources: 17 added" |
| 5. ArgoCD, LB controller, add-ons Running; `kubectl get nodes` through VPN | PASS | Live check with VPN up (`10.250` address present): node `ip-10-100-95-54` Ready; 16 pods Running, 0 non-running; ArgoCD 6 deployments and `aws-load-balancer-controller` 1/1 (checked after apply) |
| 6. Plan log updated with every step | PASS | `plans/terraform-flow.md` has `## Execution Log` with steps 1–9 |

**Side effects:** `eks.sh.bak` (backup) is left in the repo root and is not in the plan. Terraform saved plan files (`*.tfplan`) are gitignored. No unexpected AWS resources were found beyond the planned ones.

**DONE WITH GAPS:** (3) `./eks.sh kubeconfig` not exercised; ArgoCD port-forward steps not re-run after recreate; stray `eks.sh.bak` to delete or keep on purpose.
