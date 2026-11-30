# Read VPC and EKS outputs from the 01-vpc and 02-eks layer states
data "terraform_remote_state" "vpc" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "accounts/${var.aws_account_id}/${var.environment}/${var.aws_region}/01-vpc/terraform.tfstate"
    region = var.aws_region
  }
}

data "terraform_remote_state" "eks" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "accounts/${var.aws_account_id}/${var.environment}/${var.aws_region}/02-eks/terraform.tfstate"
    region = var.aws_region
  }
}

# The EKS-managed cluster security group. Worker nodes use it, not the additional SG from 02-eks.
data "aws_eks_cluster" "this" {
  name = var.cluster_name
}

locals {
  vpn_subnet_ids = slice(data.terraform_remote_state.vpc.outputs.private_subnet_ids, 0, var.vpn_subnet_count)
}

module "client_vpn" {
  source = "../../../../../modules/client-vpn"

  name                              = var.cluster_name
  vpc_id                            = data.terraform_remote_state.vpc.outputs.vpc_id
  vpc_cidr                          = var.vpc_cidr
  subnet_ids                        = local.vpn_subnet_ids
  client_cidr_block                 = var.client_cidr_block
  server_certificate_arn            = var.server_certificate_arn
  client_root_certificate_chain_arn = var.client_root_certificate_chain_arn
  log_retention_days                = var.log_retention_days
}

# VPN clients reach the EKS API (tcp/443) on the control plane ENIs.
# Traffic from VPN clients carries the endpoint's security group, so the rule references that group.
resource "aws_vpc_security_group_ingress_rule" "api_from_vpn" {
  security_group_id            = data.terraform_remote_state.eks.outputs.cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = module.client_vpn.security_group_id
  description                  = "Client VPN endpoint SG to EKS API"
}

# VPN clients reach worker nodes on the kubelet port (tcp/10250) for kubectl logs and exec
resource "aws_vpc_security_group_ingress_rule" "nodes_kubelet_from_vpn" {
  security_group_id            = data.aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 10250
  to_port                      = 10250
  referenced_security_group_id = module.client_vpn.security_group_id
  description                  = "Client VPN endpoint SG to worker node kubelet"
}
