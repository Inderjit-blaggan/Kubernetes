# eks-cluster

EKS control plane with:

- KMS envelope encryption for Kubernetes secrets, with a rotating customer-managed key.
- Control-plane logs (api, audit, authenticator, controllerManager, scheduler) to a log group with set retention.
- API-only authentication with access entries. No `aws-auth` ConfigMap.
- Private endpoint on. Public endpoint off by default. Public CIDRs cannot include 0.0.0.0/0.
- At least one admin principal required, so the Terraform role keeps access.

Key inputs: `cluster_name`, `cluster_version` (default 1.36), `vpc_id`, `subnet_ids` (2 or more AZs), `admin_principal_arns`, `endpoint_public_access`, `public_access_cidrs`, `authentication_mode`, `log_retention_days`.

Outputs: `cluster_name`, `cluster_arn`, `cluster_version`, `cluster_endpoint`, `cluster_certificate_authority_data`, `cluster_security_group_id`, `cluster_oidc_issuer_url`, `cluster_iam_role_arn`, `secrets_kms_key_arn`.
