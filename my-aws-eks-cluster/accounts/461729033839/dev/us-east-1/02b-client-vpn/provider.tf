provider "aws" {
  region = var.aws_region

  assume_role {
    role_arn = "arn:aws:iam::${var.aws_account_id}:role/${var.terraform_role_name}"
  }

  default_tags {
    tags = {
      Environment = var.environment
      ManagedBy   = "Terraform"
      Project     = "my-aws-eks-cluster"
      Layer       = "02b-client-vpn"
    }
  }
}
