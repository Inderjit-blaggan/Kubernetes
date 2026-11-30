# eks-node-groups

Managed node groups, one per entry in `node_groups`.

- AMI type defaults to `AL2023_x86_64_STANDARD`.
- Launch templates require IMDSv2 with hop limit 1. Pods use Pod Identity, not the node role, for AWS access.
- Encrypted gp3 root volumes.
- `desired_size` is ignored after creation so Cluster Autoscaler can manage it.
- A precondition enforces `min_size <= desired_size <= max_size`.

Key inputs: `cluster_name`, `cluster_version` (must match the control plane), `subnet_ids`, `node_groups` (map of instance types, sizes, disk, labels, taints), `ami_type`.

Outputs: `node_role_arn`, `node_group_names`.
