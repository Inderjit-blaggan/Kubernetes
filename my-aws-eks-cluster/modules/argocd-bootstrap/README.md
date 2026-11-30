# argocd-bootstrap

Installs ArgoCD with Helm, and optionally creates the root Application for apps of apps.

## Key points

- **Installs ArgoCD** from the `argo-cd` chart, version `7.7.13`, into the `argocd` namespace.
- **Service is ClusterIP.** Reach the UI with a port-forward through the tunnel. No public endpoint.
- **Root Application only when a repo is set.** With `gitops_repo_url` empty, only ArgoCD is installed.

<details>
<summary><strong>What it creates</strong></summary>

- `helm_release.argocd`: the ArgoCD chart, with `create_namespace = true`, the server on ClusterIP, and `global.securityContext.runAsNonRoot = true`.
- `helm_release.root_app` (only when `gitops_repo_url` is not empty): a local chart in `charts/root-app`. It renders one ArgoCD `Application`, named `root`, that syncs `path` from `repoURL` at `targetRevision`. Automated sync with prune and self-heal is on.

The root chart is a local Helm chart rather than a `kubernetes_manifest`. A `kubernetes_manifest` needs the Application CRD to exist at plan time, and on a first run it doesn't yet.

</details>

<details>
<summary><strong>Inputs</strong></summary>

| Variable | Default | Purpose |
|---|---|---|
| `argocd_version` | `7.7.13` | ArgoCD chart version |
| `namespace` | `argocd` | Namespace for ArgoCD and the root Application |
| `gitops_repo_url` | `""` | HTTPS URL of the GitOps repo. Empty means no root Application. |
| `gitops_target_revision` | `main` | Branch or tag to sync |
| `gitops_path` | `gitops/apps` | Folder of child Application manifests |

</details>

<details>
<summary><strong>Outputs</strong></summary>

- `namespace`: where ArgoCD was installed.
- `helm_release_name`: the release name of the ArgoCD chart.

</details>

<details>
<summary><strong>Private repos</strong></summary>

ArgoCD can't read a private repo without a credential. Add a read-only deploy key or a GitHub App credential as an ArgoCD repository secret. Create it by hand, with the key kept out of chat and out of git. Until then, the root and child Applications show "repository not accessible". Terraform still succeeds.

</details>

<details>
<summary><strong>Reaching the UI</strong></summary>

```bash
kubectl -n argocd port-forward svc/argocd-server 8080:443
```

Run this while the tunnel is open. Then open `https://localhost:8080`. The initial admin password is in the `argocd-initial-admin-secret` secret.

</details>
