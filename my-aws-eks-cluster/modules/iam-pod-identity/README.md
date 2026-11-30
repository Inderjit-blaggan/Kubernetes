# iam-pod-identity

Creates an IAM role that pods can assume through EKS Pod Identity, and binds it to one Kubernetes service account.

## Key points

- **Pod Identity, not IRSA.** No OIDC provider and no trust-policy edits per cluster.
- **One role per service account.** Attach only the policies that workload needs.
- **Used by** `aws-lb-controller` today, and it can be reused for any new workload.

<details>
<summary><strong>What it creates</strong></summary>

- `aws_iam_role`: trusted by `pods.eks.amazonaws.com`, allowing `sts:AssumeRole` and `sts:TagSession`.
- `aws_iam_role_policy_attachment`: one per ARN in `policy_arns`.
- `aws_eks_pod_identity_association`: links the role to `namespace` and `service_account` in the cluster.

The Pod Identity agent addon must already be running in the cluster before pods get credentials. `eks-addons` installs it.

</details>

<details>
<summary><strong>Inputs</strong></summary>

| Variable | Required | Purpose |
|---|---|---|
| `cluster_name` | yes | EKS cluster name |
| `role_name` | yes | IAM role to create |
| `namespace` | yes | Kubernetes namespace of the service account |
| `service_account` | yes | Service account name |
| `policy_arns` | no | Managed or customer policy ARNs to attach (default `[]`) |
| `tags` | no | Tags for the role (default `{}`) |

</details>

<details>
<summary><strong>Example</strong></summary>

```hcl
module "app_identity" {
  source          = "../../modules/iam-pod-identity"
  cluster_name    = "my-eks-dev"
  role_name       = "my-eks-dev-app"
  namespace       = "app"
  service_account = "app"
  policy_arns     = [aws_iam_policy.app.arn]
}
```

</details>
