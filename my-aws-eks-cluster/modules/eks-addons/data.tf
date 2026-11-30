data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

# Resolve the default (recommended) version for each addon on this Kubernetes version.
# Pin an exact version per addon via var.addon_versions to override.
data "aws_eks_addon_version" "this" {
  for_each           = toset(local.addon_names)
  addon_name         = each.key
  kubernetes_version = var.cluster_version
  most_recent        = false
}

locals {
  addon_names = ["eks-pod-identity-agent", "coredns", "kube-proxy", "vpc-cni", "aws-ebs-csi-driver"]

  # Explicit override from tfvars wins; otherwise the AWS default for this Kubernetes version
  version = {
    for name in local.addon_names :
    name => lookup(var.addon_versions, name, data.aws_eks_addon_version.this[name].version)
  }
}
