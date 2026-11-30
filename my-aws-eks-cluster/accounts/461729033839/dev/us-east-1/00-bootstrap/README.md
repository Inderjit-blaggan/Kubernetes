# 00-bootstrap (dev, us-east-1)

Creates the dev state bucket using `modules/state-bootstrap`. Run this layer first, once, with local state.

    cd accounts/461729033839/dev/us-east-1/00-bootstrap
    terraform init
    terraform plan  -var-file=../../../account.tfvars -var-file=../region.tfvars -var-file=terraform.tfvars
    terraform apply -var-file=../../../account.tfvars -var-file=../region.tfvars -var-file=terraform.tfvars

After apply succeeds, the state bucket exists. Migrate this layer's own state into it:

1. Add a `backend "s3"` block with the same settings as `../01-vpc/backend.hcl`, but with `key = "accounts/461729033839/dev/us-east-1/00-bootstrap/terraform.tfstate"`.
2. Run `terraform init -migrate-state`, confirm it copied the state, then delete the local `terraform.tfstate` and its backup.

Then every other layer can run `terraform init -backend-config=backend.hcl`.
