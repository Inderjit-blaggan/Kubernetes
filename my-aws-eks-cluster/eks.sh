#!/usr/bin/env bash
# eks.sh: build and tear down the EKS stack, from bootstrap to platform.
#
# Expected layout:
#   accounts/<account_id>/account.tfvars
#   accounts/<account_id>/<envtype>/<region>/region.tfvars
#   accounts/<account_id>/<envtype>/<region>/<layer>/
#
# Credentials come from aws-vault. Everything runs as the Terraform user, iblaggan-tfuser.
# Each layer's provider assumes TerraformExecutionRole for AWS resources.
# 03-platform talks to the private EKS API, so the client VPN (02b-client-vpn) must be connected
# before 03-platform is planned, applied or destroyed. The wrapper waits for the API to answer.
# See the dev README, "Connect to the cluster from a terminal".

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Layer order. 00-audit is optional and runs only when named with --layer.
ALL_LAYERS=(00-bootstrap 01-vpc 02-eks 02b-client-vpn 03-platform 00-audit)
UP_LAYERS=(00-bootstrap 01-vpc 02-eks 02b-client-vpn 03-platform)
DOWN_LAYERS=(03-platform 02b-client-vpn 02-eks 01-vpc)

# Defaults are the dev account. Override with flags.
ACCOUNT_ID="461729033839"
ENVTYPE="dev"
REGION="us-east-1"
PROFILE="iblaggan-tfuser"          # runs Terraform
TUNNEL_PROFILE="iblaggan-tfuser"    # runs EKS lookups and the fallback SSM tunnel
LAYER=""
FROM=""
AUTO_APPROVE="false"
COMMAND=""

TUNNEL_HOST=""
TUNNEL_ADDED="false"

usage() {
  cat <<'USAGE'
Usage: ./eks.sh [options] <command>

Commands:
  validate   fmt check, then init (no backend) and validate every layer and module. No AWS calls.
  fmt        terraform fmt -recursive over the repo
  init       init the layers (default: all up layers, or --layer)
  plan       plan the layers and save <layer>.tfplan
  apply      apply the saved plan for each layer (run plan first)
  output     show outputs for the layers
  up         trigger: init, plan and apply 00-bootstrap, 01-vpc, 02-eks, 02b-client-vpn, 03-platform in order.
             Pauses before 03-platform until the client VPN is connected and the API answers.
  down       trigger: destroy 03-platform, 02b-client-vpn, 02-eks, 01-vpc. 00-bootstrap is never destroyed.
             Needs the VPN connected, because 03-platform is removed through the API.
  destroy    destroy one layer (requires --layer)
  kubeconfig write a kubeconfig for the cluster that assumes TerraformExecutionRole
  tunnel     fallback only: open the SSM tunnel to the private EKS API (not used by up/down)

Options:
  --account-id ID        AWS account ID (default 461729033839)
  --envtype ENV          dev, staging or prod (default dev)
  --region REGION        AWS region (default us-east-1)
  --profile NAME         aws-vault profile for Terraform (default iblaggan-tfuser)
  --tunnel-profile NAME  aws-vault profile for EKS lookups and the fallback tunnel (default iblaggan-tfuser)
  --layer LAYER          one layer: 00-bootstrap, 01-vpc, 02-eks, 02b-client-vpn, 03-platform, 00-audit
  --from LAYER           start `up` at this layer, to resume a partial run
  --auto-approve         skip apply and destroy prompts
  -h, --help             show this help

Examples:
  ./eks.sh validate
  ./eks.sh up
  ./eks.sh --from 03-platform up
  ./eks.sh --layer 02-eks plan
  ./eks.sh --layer 00-audit apply
  ./eks.sh --layer 02-eks destroy
  ./eks.sh down
USAGE
}

die() { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 is not installed"; }

confirm() {
  local answer
  printf '%s [yes/no] ' "$1"
  read -r answer
  [ "$answer" = "yes" ]
}

# tfvar <file> <key>: reads a simple key = "value" line
tfvar() {
  sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$1" | sed -n '1p'
}

account_dir() { echo "$ROOT/accounts/$ACCOUNT_ID"; }
env_dir() { echo "$ROOT/accounts/$ACCOUNT_ID/$ENVTYPE/$REGION"; }
layer_dir() { echo "$(env_dir)/$1"; }

valid_layer() {
  local l
  for l in "${ALL_LAYERS[@]}"; do
    if [ "$l" = "$1" ]; then return 0; fi
  done
  die "unknown layer '$1'. Use one of: ${ALL_LAYERS[*]}"
}

check_inputs() {
  local account_tfvars="$(account_dir)/account.tfvars"
  local region_tfvars="$(env_dir)/region.tfvars"
  local file_account file_env file_region

  [ -f "$account_tfvars" ] || die "no account file at accounts/$ACCOUNT_ID/account.tfvars"
  [ -d "$(env_dir)" ] || die "no folder accounts/$ACCOUNT_ID/$ENVTYPE/$REGION"
  [ -f "$region_tfvars" ] || die "no region file at $region_tfvars"

  file_account="$(tfvar "$account_tfvars" aws_account_id)"
  file_env="$(tfvar "$account_tfvars" environment)"
  file_region="$(tfvar "$region_tfvars" aws_region)"

  [ "$file_account" = "$ACCOUNT_ID" ] || die "account.tfvars has aws_account_id=$file_account, but --account-id is $ACCOUNT_ID"
  [ "$file_env" = "$ENVTYPE" ] || die "account.tfvars has environment=$file_env, but --envtype is $ENVTYPE"
  [ "$file_region" = "$REGION" ] || die "region.tfvars has aws_region=$file_region, but --region is $REGION"
}

check_terraform() {
  need terraform
  local v major minor
  v="$(terraform version | sed -n '1s/^Terraform v//p')"
  major="${v%%.*}"
  minor="${v#*.}"
  minor="${minor%%.*}"
  if [ "$major" -lt 1 ] || { [ "$major" -eq 1 ] && [ "$minor" -lt 10 ]; }; then
    die "Terraform $v is too old. 1.10.0 or later is needed for S3 native locking."
  fi
}

check_aws() {
  need aws-vault
  check_terraform
}

# tf <layer> <terraform args...>: runs Terraform in a layer with AWS credentials
tf() {
  local layer="$1"
  shift
  ( cd "$(layer_dir "$layer")" && AWS_REGION="$REGION" aws-vault exec "$PROFILE" -- terraform "$@" )
}

# VAR_ARGS: the -var-file flags for a layer (account, region, layer)
VAR_ARGS=()
set_var_args() {
  local layer="$1"
  VAR_ARGS=("-var-file=$(account_dir)/account.tfvars" "-var-file=$(env_dir)/region.tfvars")
  if [ -f "$(layer_dir "$layer")/terraform.tfvars" ]; then
    VAR_ARGS+=("-var-file=$(layer_dir "$layer")/terraform.tfvars")
  fi
}

# ---- EKS API access (03-platform needs the Helm provider to reach the private endpoint) ----

cluster_name() { tfvar "$(layer_dir 02-eks)/terraform.tfvars" cluster_name; }

eks_host() {
  AWS_REGION="$REGION" aws-vault exec "$TUNNEL_PROFILE" -- aws eks describe-cluster \
    --name "$(cluster_name)" --query 'cluster.endpoint' --output text | sed 's#https://##'
}

node_id() {
  AWS_REGION="$REGION" aws-vault exec "$TUNNEL_PROFILE" -- aws ec2 describe-instances \
    --filters "Name=tag:kubernetes.io/cluster/$(cluster_name),Values=owned" "Name=instance-state-name,Values=running" \
    --query 'Reservations[0].Instances[0].InstanceId' --output text
}

hosts_has() { grep -qF "$1" /etc/hosts; }

# api_ready <host>: true when the private API answers /healthz (any network path, VPN or tunnel)
api_ready() {
  local code
  code="$(curl -sk --max-time 5 -o /dev/null -w '%{http_code}' "https://$1/healthz" || true)"
  [ "$code" = "200" ]
}

# wait_for_api: polls the EKS API for up to 10 minutes. Tell the user to connect the VPN if it is down.
wait_for_api() {
  local host attempt=0
  host="$(eks_host)"
  until api_ready "$host"; do
    if [ "$attempt" -eq 0 ]; then
      echo "The EKS API at $host is not reachable from this Mac."
      echo "Connect the client VPN (dev README: 'Connect to the cluster from a terminal')."
      echo "This command continues as soon as the API answers."
    fi
    attempt=$((attempt + 1))
    [ "$attempt" -le 60 ] || die "EKS API still unreachable after 10 minutes. Check the client VPN."
    sleep 10
  done
  info "EKS API reachable"
}

remove_hosts_entry() {
  if [ "$TUNNEL_ADDED" = "true" ]; then
    echo "Removing the /etc/hosts entry for $TUNNEL_HOST (needs sudo)"
    sudo sed -i '' "/^127\.0\.0\.1[[:space:]]*$TUNNEL_HOST\$/d" /etc/hosts || true
    TUNNEL_ADDED="false"
  fi
}

cmd_tunnel() {
  need aws
  need aws-vault
  need session-manager-plugin
  local node
  TUNNEL_HOST="$(eks_host)"
  node="$(node_id)"
  if [ -z "$node" ] || [ "$node" = "None" ]; then
    die "no running node found for cluster $(cluster_name). Apply 02-eks first."
  fi
  if ! hosts_has "$TUNNEL_HOST"; then
    echo "Adding 127.0.0.1 $TUNNEL_HOST to /etc/hosts (needs sudo)"
    echo "127.0.0.1 $TUNNEL_HOST" | sudo tee -a /etc/hosts >/dev/null
    TUNNEL_ADDED="true"
  fi
  trap remove_hosts_entry EXIT INT TERM
  echo "Forwarding https://$TUNNEL_HOST on local port 443 through node $node. Press Ctrl-C to stop."
  AWS_REGION="$REGION" aws-vault exec "$TUNNEL_PROFILE" -- \
    sudo -E env PATH="$PATH" aws ssm start-session --target "$node" \
    --document-name AWS-StartPortForwardingSessionToRemoteHost \
    --parameters "{\"host\":[\"$TUNNEL_HOST\"],\"portNumber\":[\"443\"],\"localPortNumber\":[\"443\"]}"
}

# ---- Layer actions ----

init_layer() {
  local layer="$1"
  info "init $layer"
  if [ -f "$(layer_dir "$layer")/backend.hcl" ]; then
    tf "$layer" init -input=false -reconfigure -backend-config=backend.hcl
  else
    tf "$layer" init -input=false
  fi
}

plan_layer() {
  local layer="$1"
  set_var_args "$layer"
  if [ "$layer" = "03-platform" ]; then wait_for_api; fi
  info "plan $layer"
  tf "$layer" plan -input=false -out="$layer.tfplan" "${VAR_ARGS[@]}"
}

apply_layer() {
  local layer="$1" plan
  plan="$(layer_dir "$layer")/$layer.tfplan"
  [ -f "$plan" ] || die "no saved plan for $layer. Run: ./eks.sh --layer $layer plan"
  if [ "$layer" = "03-platform" ]; then wait_for_api; fi
  if [ "$AUTO_APPROVE" != "true" ]; then
    confirm "Apply the $layer plan?" || die "stopped before applying $layer"
  fi
  info "apply $layer"
  tf "$layer" apply -input=false "$layer.tfplan"
  rm -f "$plan"
}

destroy_layer() {
  local layer="$1"
  local extra=()
  if [ "$layer" = "00-bootstrap" ]; then
    die "00-bootstrap holds the state bucket and is never destroyed by this script"
  fi
  set_var_args "$layer"
  # The API is needed only if the layer has resources in state (Helm releases need the API)
  if [ "$layer" = "03-platform" ] && [ -n "$(tf "$layer" state list 2>/dev/null)" ]; then
    wait_for_api
  fi
  if [ "$AUTO_APPROVE" = "true" ]; then extra=(-auto-approve); fi
  info "destroy $layer"
  tf "$layer" destroy -input=false ${extra[@]+"${extra[@]}"} "${VAR_ARGS[@]}"
}

show_outputs() {
  info "outputs $1"
  tf "$1" output
}

# run_each <function>: runs it for --layer, or for every layer in the up order
run_each() {
  local fn="$1" l
  if [ -n "$LAYER" ]; then
    "$fn" "$LAYER"
  else
    for l in "${UP_LAYERS[@]}"; do
      "$fn" "$l"
    done
  fi
}

# ---- Triggers ----

cmd_up() {
  local layer started="false"
  if [ -z "$FROM" ]; then started="true"; fi
  for layer in "${UP_LAYERS[@]}"; do
    if [ "$started" = "false" ]; then
      if [ "$layer" = "$FROM" ]; then started="true"; else continue; fi
    fi
    info "=== $layer"
    init_layer "$layer"
    plan_layer "$layer"
    apply_layer "$layer"
  done
  info "up finished: 00-bootstrap to 03-platform"
}

cmd_down() {
  local layer
  for layer in "${DOWN_LAYERS[@]}"; do
    info "=== $layer"
    init_layer "$layer"
    destroy_layer "$layer"
  done
  info "down finished. 00-bootstrap is kept."
}

# kubeconfig: writes a kubeconfig that assumes TerraformExecutionRole, in its own file.
# Does not touch ~/.kube/config. Needs no VPN, because it only calls the EKS control-plane API.
cmd_kubeconfig() {
  need aws
  need aws-vault
  local cluster role out
  cluster="$(cluster_name)"
  role="$(tfvar "$(account_dir)/account.tfvars" terraform_role_name)"
  out="$HOME/.config/client-vpn/$cluster/kubeconfig"
  mkdir -p "$(dirname "$out")"
  AWS_REGION="$REGION" aws-vault exec "$PROFILE" -- aws eks update-kubeconfig \
    --name "$cluster" --region "$REGION" \
    --role-arn "arn:aws:iam::$ACCOUNT_ID:role/$role" --kubeconfig "$out" >/dev/null
  info "kubeconfig written: $out"
  echo "Use it with:  export KUBECONFIG=$out"
  echo "Then run kubectl through aws-vault:  aws-vault exec $PROFILE -- kubectl get nodes"
}

# ---- Checks without AWS ----

cmd_fmt() {
  need terraform
  terraform fmt -recursive "$ROOT"
}

cmd_validate() {
  need terraform
  local layer dir
  info "fmt check"
  ( cd "$ROOT" && terraform fmt -check -recursive ) || die "formatting differs. Run: ./eks.sh fmt"
  for layer in "${ALL_LAYERS[@]}"; do
    info "validate layer $layer"
    ( cd "$(layer_dir "$layer")" && terraform init -backend=false -input=false -no-color >/dev/null && terraform validate -no-color )
  done
  for dir in "$ROOT"/modules/*/; do
    info "validate module $(basename "$dir")"
    ( cd "$dir" && terraform init -backend=false -input=false -no-color >/dev/null && terraform validate -no-color )
  done
  info "validation passed"
}

# ---- Argument parsing ----

while [ $# -gt 0 ]; do
  case "$1" in
    --account-id) ACCOUNT_ID="$2"; shift 2 ;;
    --envtype) ENVTYPE="$2"; shift 2 ;;
    --region) REGION="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --tunnel-profile) TUNNEL_PROFILE="$2"; shift 2 ;;
    --layer) LAYER="$2"; shift 2 ;;
    --from) FROM="$2"; shift 2 ;;
    --auto-approve) AUTO_APPROVE="true"; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *)
      [ -z "$COMMAND" ] || die "only one command at a time (got '$COMMAND' and '$1')"
      COMMAND="$1"
      shift
      ;;
  esac
done

[ -n "$COMMAND" ] || { usage; exit 1; }

if [ -n "$LAYER" ]; then valid_layer "$LAYER"; fi
if [ -n "$FROM" ]; then
  valid_layer "$FROM"
  case " ${UP_LAYERS[*]} " in
    *" $FROM "*) ;;
    *) die "--from must be one of: ${UP_LAYERS[*]}" ;;
  esac
fi

# ---- Dispatch ----

case "$COMMAND" in
  fmt)
    cmd_fmt
    ;;
  validate)
    cmd_validate
    ;;
  init)
    check_inputs; check_aws
    run_each init_layer
    ;;
  plan)
    check_inputs; check_aws
    run_each init_layer
    run_each plan_layer
    ;;
  apply)
    check_inputs; check_aws
    run_each apply_layer
    ;;
  output)
    check_inputs; check_aws
    run_each show_outputs
    ;;
  up)
    check_inputs; check_aws
    cmd_up
    ;;
  down)
    check_inputs; check_aws
    cmd_down
    ;;
  destroy)
    [ -n "$LAYER" ] || die "destroy needs --layer, so one layer is never removed by accident"
    [ "$LAYER" != "00-bootstrap" ] || die "00-bootstrap holds the state bucket and is never destroyed by this script"
    check_inputs; check_aws
    init_layer "$LAYER"
    destroy_layer "$LAYER"
    ;;
  kubeconfig)
    check_inputs; check_aws
    cmd_kubeconfig
    ;;
  tunnel)
    check_inputs
    cmd_tunnel
    ;;
  *)
    die "unknown command '$COMMAND'. Run ./eks.sh --help"
    ;;
esac
