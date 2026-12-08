# Rôle IAM d'une application Kubernetes via EKS Pod Identity :
# le pod obtient des identifiants temporaires, limités à ce dont il a besoin, sans clé stockée.

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

variable "cluster_name" {
  type = string
}
variable "namespace" {
  type = string
}
variable "service_account" {
  type = string
}
variable "account_id" {
  type = string
}
variable "region" {
  type = string
}
variable "parametres_ssm" {
  description = "Chemin des paramètres SSM lisibles par l'application (lecture seule)"
  type        = string
}
variable "permissions_boundary" {
  description = "Plafond de droits imposé au rôle (null pour aucun)"
  type        = string
  default     = null
}

locals {
  nom = "${var.cluster_name}-${var.namespace}-${var.service_account}"

  # Seul le service Pod Identity d'EKS, pour ce compte, peut endosser le rôle.
  confiance = {
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = { StringEquals = { "aws:SourceAccount" = var.account_id } }
    }]
  }

  # Lecture des seuls paramètres de l'application ; déchiffrement uniquement à travers SSM.
  droits = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "LireParametresApplication"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParametersByPath"]
        Resource = "arn:aws:ssm:${var.region}:${var.account_id}:parameter${var.parametres_ssm}*"
      },
      {
        Sid      = "DechiffrerViaSSM"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "*"
        Condition = {
          StringEquals = { "kms:ViaService" = "ssm.${var.region}.amazonaws.com" }
        }
      },
    ]
  }
}

resource "aws_iam_role" "this" {
  name                 = local.nom
  path                 = "/eks/"
  assume_role_policy   = jsonencode(local.confiance)
  permissions_boundary = var.permissions_boundary
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "this" {
  name   = "moindre-privilege"
  role   = aws_iam_role.this.id
  policy = jsonencode(local.droits)
}

resource "aws_eks_pod_identity_association" "this" {
  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = var.service_account
  role_arn        = aws_iam_role.this.arn
}

output "role_arn" {
  value = aws_iam_role.this.arn
}
output "politique" {
  value = local.droits
}
output "confiance" {
  value = local.confiance
}
