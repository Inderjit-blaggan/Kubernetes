# S3 backend settings for accounts/461729033839/dev/us-east-1/02b-client-vpn
# Use:  terraform init -backend-config=backend.hcl
bucket       = "terraform-bootstrap-state-461729033839-blaggan-dev-us-east-1"
key          = "accounts/461729033839/dev/us-east-1/02b-client-vpn/terraform.tfstate"
region       = "us-east-1"
encrypt      = true
use_lockfile = true
# The state bucket only accepts writes from the Terraform role, so the backend assumes it.
assume_role = { role_arn = "arn:aws:iam::461729033839:role/TerraformExecutionRole" }
