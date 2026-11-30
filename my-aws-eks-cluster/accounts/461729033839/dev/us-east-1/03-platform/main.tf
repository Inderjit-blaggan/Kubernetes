# Read the VPC outputs (vpc_id) from the 01-vpc layer state
data "terraform_remote_state" "vpc" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "accounts/${var.aws_account_id}/${var.environment}/${var.aws_region}/01-vpc/terraform.tfstate"
    region = var.aws_region
  }
}

# AWS managed addons: pod identity agent, CoreDNS, kube-proxy, VPC CNI, EBS CSI
module "eks_addons" {
  source = "../../../../../modules/eks-addons"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version
  addon_versions  = var.addon_versions
  tags            = {}
}

# AWS Load Balancer Controller: turns Ingress objects into ALBs
module "aws_lb_controller" {
  source = "../../../../../modules/aws-lb-controller"

  cluster_name = var.cluster_name
  aws_region   = var.aws_region
  vpc_id       = data.terraform_remote_state.vpc.outputs.vpc_id

  depends_on = [module.eks_addons]
}

# ArgoCD GitOps: installs ArgoCD, then the root Application once the repo URL is set
module "argocd" {
  source = "../../../../../modules/argocd-bootstrap"

  argocd_version         = var.argocd_version
  gitops_repo_url        = var.gitops_repo_url
  gitops_target_revision = var.gitops_target_revision

  depends_on = [module.eks_addons]
}
