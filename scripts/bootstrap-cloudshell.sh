#!/usr/bin/env bash
# À lancer dans AWS CloudShell (région eu-north-1) :
#   git clone https://github.com/HayoubMouffok/aws-eks-terraform.git
#   cd aws-eks-terraform && bash scripts/bootstrap-cloudshell.sh ton.email@exemple.com
set -euo pipefail

EMAIL="${1:?Usage: bash scripts/bootstrap-cloudshell.sh <email-alertes-budget>}"
TF_VERSION="1.13.4"

if ! command -v terraform >/dev/null; then
  mkdir -p "$HOME/bin"
  curl -fsSLo /tmp/tf.zip "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip"
  unzip -o -q /tmp/tf.zip -d "$HOME/bin"
  export PATH="$HOME/bin:$PATH"
fi

cd "$(dirname "$0")/../bootstrap"
terraform init -input=false
terraform apply -input=false -var "alert_email=${EMAIL}"

echo
echo "=== À copier dans GitHub > Settings > Secrets and variables > Actions > Variables ==="
echo "TF_STATE_BUCKET     = $(terraform output -raw state_bucket)"
echo "AWS_PLAN_ROLE_ARN   = $(terraform output -raw plan_role_arn)"
echo "AWS_APPLY_ROLE_ARN  = $(terraform output -raw apply_role_arn)"
echo "ADMIN_PRINCIPAL_ARN = $(aws sts get-caller-identity --query Arn --output text)  (optionnel : ton accès console au cluster)"
