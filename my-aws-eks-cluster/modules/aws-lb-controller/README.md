# aws-lb-controller

Installs the AWS Load Balancer Controller. Ingress objects with `ingressClassName: alb` become ALBs.

- IAM: the official v2.13.3 policy in `iam-policy.json`, attached to a Pod Identity role (via `modules/iam-pod-identity`).
- Helm: chart `aws-load-balancer-controller` version `1.13.3`, from `https://aws.github.io/eks-charts`.
- `region` and `vpcId` are set explicitly because pods can't reach the instance metadata service (hop limit 1).
- Upgrading: download the new `iam_policy.json` from the controller's release tag, diff it, and update the chart version together.
