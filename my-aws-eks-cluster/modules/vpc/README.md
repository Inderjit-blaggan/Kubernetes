# vpc

VPC for EKS: public and private subnets across AZs, internet and NAT gateways, flow logs, a locked default security group, an S3 gateway endpoint, and optional interface endpoints.

Key inputs: `environment`, `aws_region`, `vpc_name`, `cidr_block`, `availability_zones` (2 or more), `public_subnet_cidrs` and `private_subnet_cidrs` (one per AZ), `single_nat_gateway` (false for one NAT per AZ, the prod setting), `enable_interface_endpoints`, `flow_log_retention_days`, and `cluster_name` (subnet discovery tags).

Outputs: `vpc_id`, `vpc_cidr`, `public_subnet_ids`, `private_subnet_ids`, `private_route_table_ids`, `flow_log_group_name`.
