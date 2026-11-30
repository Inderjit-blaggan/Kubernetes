# eks-addons

AWS managed EKS add-ons, with each version resolved for the cluster version.

## Key points

- **Five add-ons:** the Pod Identity agent, CoreDNS, kube-proxy, VPC CNI and the EBS CSI driver.
- **Pod Identity for AWS access.** VPC CNI and EBS CSI each get their own role. The node role has no EBS permissions.
- **Versions follow the cluster.** Set `addon_versions` only to pin a specific version.

<details>
<summary><strong>What it creates</strong></summary>

- `eks-pod-identity-agent`: installed first. Pod Identity associations depend on it.
- `coredns` and `kube-proxy`: the AWS defaults for the cluster version.
- `vpc-cni`: prefix delegation on (`enable_prefix_delegation`), with a `vpc-cni` Pod Identity role (`AmazonEKS_CNI_Policy`) bound to `kube-system/aws-node`. `WARM_PREFIX_TARGET` is 1.
- `aws-ebs-csi-driver`: an `ebs-csi` Pod Identity role (`AmazonEBSCSIDriverPolicy`) bound to `kube-system/ebs-csi-controller-sa`.

Each addon sets `resolve_conflicts_on_create` and `resolve_conflicts_on_update` to `OVERWRITE`. AWS-managed settings win over manual edits.

Versions come from `data.aws_eks_addon_version` for `cluster_version`, unless `addon_versions` overrides them.

</details>

<details>
<summary><strong>Inputs</strong></summary>

| Variable | Default | Purpose |
|---|---|---|
| `cluster_name` | required | EKS cluster name |
| `cluster_version` | `1.36` | Sets the default addon versions |
| `addon_versions` | `{}` | Optional exact version pins, keyed by addon name |
| `enable_prefix_delegation` | `true` | More pods per node on VPC CNI |
| `tags` | `{}` | Tags for addons and IAM roles |

</details>

<details>
<summary><strong>Outputs</strong></summary>

- `addon_names`
- `addon_versions`
- `vpc_cni_role_arn`
- `ebs_csi_role_arn`

</details>

<details>
<summary><strong>Notes</strong></summary>

The VPC CNI and EBS CSI Pod Identity associations are defined in this module. The AWS Load Balancer Controller uses the separate `iam-pod-identity` module, so its association follows the same pattern as the rest of the code. Move the two addon associations to `iam-pod-identity` when the platform is next refactored.

</details>
