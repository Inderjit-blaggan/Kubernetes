# gitops

ArgoCD reads this folder (apps of apps).

- `apps/` holds one ArgoCD `Application` per workload. The root Application (created by Terraform in `03-platform`) syncs everything in here.
- `workloads/` holds the Kubernetes manifests each child Application points at.

Before ArgoCD can sync, replace `REPLACE_WITH_GITOPS_REPO_URL` in `apps/*.yaml` with the repo's HTTPS URL, then set `gitops_repo_url` in `accounts/461729033839/dev/us-east-1/03-platform/terraform.tfvars` to the same value.
