# my-aws-eks-cluster

Terraform and GitOps for production-grade Amazon EKS clusters across AWS accounts and environments.

## Key points

- **One command builds dev:** `./eks.sh up` runs bootstrap, VPC, EKS, client VPN and platform in order. Run `./eks.sh validate` first.
- **The platform layer needs the client VPN:** the private EKS API is reached through an AWS Client VPN (`02b-client-vpn`). Connect it when `up` pauses before `03-platform`. The steps are in the dev README, under "Connect to the cluster from a terminal".
- **Terraform never creates its own role or user:** an administrator creates `TerraformExecutionRole` and the Terraform user once. See the dev README.
- **Apps are deployed by ArgoCD:** Terraform installs ArgoCD and one root Application. Everything else is in `gitops/`.
- **Dev only for now:** staging and prod folders are removed until their account IDs are confirmed.

<details>
<summary><strong>Layout</strong></summary>

```text
my-aws-eks-cluster/
├── eks.sh                          Wrapper: validate, init, plan, apply, up, down, destroy, kubeconfig, tunnel
├── modules/                        Reusable modules, with no account or environment values
│   ├── state-bootstrap/            State bucket per account and region
│   ├── vpc/                        VPC, subnets, NAT, flow logs, endpoints
│   ├── eks-cluster/                Control plane, KMS secrets encryption, access entries
│   ├── eks-node-groups/            Managed node groups, IMDSv2, encrypted gp3
│   ├── client-vpn/                 AWS Client VPN endpoint (mutual TLS), subnet associations, VPC route
│   ├── eks-addons/                 Managed addons: Pod Identity agent, CoreDNS, kube-proxy, VPC CNI, EBS CSI
│   ├── iam-pod-identity/           IAM role plus Pod Identity association, for one service account
│   ├── aws-lb-controller/          AWS Load Balancer Controller (IAM policy, Pod Identity, Helm)
│   ├── argocd-bootstrap/           ArgoCD (Helm) and the root Application (apps of apps)
│   ├── audit-log-bucket/           Audit log bucket in the logging account (Object Lock)
│   └── audit-trail/                Organization CloudTrail (optional)
├── accounts/
│   └── <account_id>/
│       ├── account.tfvars          Account ID, environment, Terraform role and user, state bucket
│       └── dev/us-east-1/
│           ├── region.tfvars       Region and availability zones
│           ├── 00-bootstrap/       State bucket (local state for now)
│           ├── 01-vpc/             Networking
│           ├── 02-eks/             Control plane and one dev node
│           ├── 03-platform/        Add-ons, AWS Load Balancer Controller, ArgoCD
│           └── 00-audit/           Optional CloudTrail (off until the logging account is set up)
├── gitops/                         ArgoCD apps of apps: apps/ and workloads/
├── docs/                           Design notes
└── .github/workflows/              Format and validate on every pull request
```

Each layer has its own state key, `accounts/<id>/<env>/<region>/<layer>/terraform.tfstate`, in the account's state bucket. Layers read earlier layers through `terraform_remote_state`.

</details>

<details>
<summary><strong>The wrapper: eks.sh</strong></summary>

The wrapper reads the account, environment and region, checks that they match the tfvars files, then runs Terraform through aws-vault. Defaults are the dev account, so the flags are optional.

| Flag | Default | Purpose |
|---|---|---|
| `--account-id` | `461729033839` | AWS account ID. Must match `account.tfvars`. |
| `--envtype` | `dev` | Environment folder. Must match `account.tfvars`. |
| `--region` | `us-east-1` | Region folder. Must match `region.tfvars`. |
| `--profile` | `iblaggan-tfuser` | aws-vault profile for Terraform. |
| `--tunnel-profile` | `iblaggan-tfuser` | aws-vault profile for EKS lookups and the fallback SSM tunnel. |
| `--layer` | all | One layer: `00-bootstrap`, `01-vpc`, `02-eks`, `02b-client-vpn`, `03-platform`, `00-audit`. |
| `--from` | `00-bootstrap` | Start `up` at this layer, to resume. |
| `--auto-approve` | off | Skip the apply and destroy prompts. |

| Command | What it does |
|---|---|
| `validate` | Checks formatting, then runs `init -backend=false` and `validate` for every layer and module. No AWS calls. |
| `fmt` | Formats the whole repo. |
| `init` | Initialises the layers. |
| `plan` | Plans the layers and saves `<layer>.tfplan`. |
| `apply` | Applies the saved plans, asking before each one. |
| `output` | Shows outputs. |
| `up` | Trigger: init, plan and apply `00-bootstrap`, `01-vpc`, `02-eks`, `02b-client-vpn` and `03-platform` in order. Pauses before `03-platform` until the VPN is connected and the API answers. |
| `down` | Trigger: destroys `03-platform`, `02b-client-vpn`, `02-eks` and `01-vpc`. Needs the VPN connected, because `03-platform` is removed through the API. Never destroys `00-bootstrap`. |
| `destroy` | Destroys one layer. Needs `--layer`. |
| `kubeconfig` | Writes `~/.config/client-vpn/<cluster>/kubeconfig`, which assumes `TerraformExecutionRole`. Does not touch `~/.kube/config`. |
| `tunnel` | Fallback only: opens the SSM tunnel to the private EKS API. Not used by `up` or `down`. |

Examples:

```bash
./eks.sh validate
./eks.sh up
./eks.sh --from 02b-client-vpn up
./eks.sh --layer 02-eks plan
./eks.sh --layer 02-eks apply
./eks.sh --layer 02-eks destroy
./eks.sh kubeconfig
./eks.sh down
```

Other accounts or environments work the same way once their folders and tfvars exist, for example `./eks.sh --account-id <id> --envtype staging up`. The wrapper refuses to run if the folder doesn't exist or the tfvars don't match the flags.

Requirements: Terraform 1.10.0 or later, aws-vault, the AWS CLI, and OpenVPN (`brew install openvpn`) for the client VPN. The fallback `tunnel` also needs the Session Manager plugin and `sudo`.

</details>

<details>
<summary><strong>What each layer creates</strong></summary>

| Layer | Creates | Depends on |
|---|---|---|
| `00-bootstrap` | State bucket with versioning, public access block, TLS-only policy, and a `prevent_destroy` lifecycle | Terraform role |
| `01-vpc` | VPC `10.100.0.0/16`, three public and three private subnets, one NAT (dev), flow logs, S3 endpoint, seven interface endpoints | `00-bootstrap` |
| `02-eks` | EKS control plane (1.36), KMS secrets key, control-plane logs, access entries, one `t3.medium` node | `01-vpc` |
| `02b-client-vpn` | AWS Client VPN endpoint (mutual TLS), two subnet associations, VPC route, and SG rules that let VPN clients reach the EKS API and nodes | `01-vpc`, `02-eks`, and ACM certificates |
| `03-platform` | Managed add-ons (Pod Identity agent, CoreDNS, kube-proxy, VPC CNI, EBS CSI), AWS Load Balancer Controller, ArgoCD, and the root Application | `02-eks` and the client VPN |
| `00-audit` | Organization CloudTrail (optional, run with `--layer 00-audit`) | `00-bootstrap` and the logging account |

</details>

<details>
<summary><strong>GitOps: apps of apps</strong></summary>

Terraform installs ArgoCD and one root Application, `gitops-root`. That Application watches `gitops/apps/` in this repo. Every YAML file in that folder is a child Application, and each child points at a folder under `gitops/workloads/`.

```text
gitops/
├── apps/
│   ├── nginx-test.yaml        Child Application for the test app
│   └── storage.yaml           Child Application for the gp3 StorageClass
└── workloads/
    ├── nginx-test/            Namespace, ConfigMap, Deployment, Service, Ingress (ALB)
    └── storage/               gp3 StorageClass on the EBS CSI driver
```

To add an app, add a child Application under `gitops/apps/` and its manifests under `gitops/workloads/`, then push. ArgoCD syncs it with prune and self-heal on. Terraform doesn't need to change.

The root Application is created only when `gitops_repo_url` is set in `03-platform/terraform.tfvars`. The child Applications need the same URL in `REPLACE_WITH_GITOPS_REPO_URL`. Private repos need a read-only credential in ArgoCD before they sync.

</details>

<details>
<summary><strong>Security defaults</strong></summary>

- The public API endpoint is off. The private endpoint is on, and a public CIDR of `0.0.0.0/0` fails validation.
- Authentication is `API` only. Access comes from access entries, not the `aws-auth` ConfigMap.
- Terraform fails to plan if no admin principal is set, which prevents locking the cluster after creation.
- Secrets are encrypted with a customer-managed KMS key with rotation on.
- Nodes require IMDSv2 with hop limit 1. Pods get AWS credentials through Pod Identity, not the node role.
- VPC flow logs, interface endpoints and an S3 gateway endpoint are on by default. The default security group is locked down.
- State buckets block public access, require TLS, keep versions and lock with S3 native locking. Only the Terraform role can write state.
- The ALB for the nginx test is internet-facing, as a dev test. Make it internal or restrict it before anything shared depends on it.

</details>

<details>
<summary><strong>Prerequisites</strong></summary>

1. An administrator creates `TerraformExecutionRole` and the inline policy on the Terraform user. The dev README has the steps.
2. aws-vault holds the Terraform user's keys, under the profile `iblaggan-tfuser`.
3. Terraform, the VPN steps and EKS lookups all run as `iblaggan-tfuser`.
4. Terraform 1.10.0 or later is installed, and `aws`, `openvpn`, and `curl` are on the PATH.

</details>

<details>
<summary><strong>Validation (no AWS access needed)</strong></summary>

```bash
./eks.sh validate
```

This runs `terraform fmt -check` for the whole repo, then `init -backend=false` and `validate` for every layer and module. CI runs the same checks on each pull request. If the format check fails, run `./eks.sh fmt` once and commit the result.

</details>

<details>
<summary><strong>Known gaps</strong></summary>

- Atlantis for plan and apply, with approval gates, is planned.
- Staging and prod are not set up. They will be added when their account IDs are confirmed. Prod also needs its own logging account for the audit trail.
- The `00-bootstrap` state is still local. It should be migrated into its own bucket.
- The access-log bucket in `state-bootstrap` is to be removed in two steps, because it has `prevent_destroy`.
- `TerraformExecutionRole` has `AdministratorAccess` for now. Narrow it once the layers work.

</details>
