terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.15"
    }
  }
}

# Official controller policy (v2.13.3), kept as a file so it can be diffed on upgrades
resource "aws_iam_policy" "this" {
  name        = "${var.cluster_name}-aws-lb-controller"
  description = "Permissions for the AWS Load Balancer Controller"
  policy      = file("${path.module}/iam-policy.json")
  tags        = var.tags
}

# Pod Identity role for the controller service account
module "pod_identity" {
  source = "../iam-pod-identity"

  cluster_name    = var.cluster_name
  role_name       = "${var.cluster_name}-aws-lb-controller"
  namespace       = var.namespace
  service_account = var.service_account
  policy_arns     = [aws_iam_policy.this.arn]
  tags            = var.tags
}

resource "helm_release" "this" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = var.chart_version
  namespace  = var.namespace

  set {
    name  = "clusterName"
    value = var.cluster_name
  }

  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "vpcId"
    value = var.vpc_id
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = var.service_account
  }

  set {
    name  = "replicaCount"
    value = tostring(var.replica_count)
  }

  depends_on = [module.pod_identity]
}
