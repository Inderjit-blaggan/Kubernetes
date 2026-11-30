terraform {
  # Values come from backend.hcl:  terraform init -backend-config=backend.hcl
  backend "s3" {}
}
