# --- Garde-fous IAM : moindre privilège et blocage de l'escalade de privilèges ---
#
# Le rôle "apply" garde des droits larges (le module EKS crée des rôles, des groupes de sécurité,
# des clés KMS...), mais une "permissions boundary" lui retire ce qui permettrait d'en sortir :
#   - créer des utilisateurs ou des clés d'accès permanentes ;
#   - créer un rôle sans la boundary des charges de travail (sinon : rôle administrateur, puis AssumeRole) ;
#   - modifier ses propres droits, ceux du rôle "plan" ou les boundaries elles-mêmes ;
#   - toucher à l'organisation, au compte, à la facturation ou couper CloudTrail.
# Les droits effectifs sont l'intersection de la politique attachée et de la boundary.

locals {
  prefixe_roles_ci        = "gha-terraform-"
  arn_boundary_ci         = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/limites-ci-terraform"
  arn_boundary_charges    = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/limites-charges-eks"
  arn_roles_ci            = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${local.prefixe_roles_ci}*"
  actions_identifiants    = ["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile", "iam:UpdateLoginProfile"]
  actions_compte          = ["organizations:*", "account:*", "aws-portal:*", "billing:*", "cloudtrail:StopLogging", "cloudtrail:DeleteTrail"]
  actions_modif_politique = ["iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion", "iam:SetDefaultPolicyVersion"]

  politique_boundary_ci = {
    Version = "2012-10-17"
    Statement = [
      { Sid = "Autoriser", Effect = "Allow", Action = "*", Resource = "*" },
      { Sid = "PasIdentifiantsPermanents", Effect = "Deny", Action = local.actions_identifiants, Resource = "*" },
      { Sid = "PasCompteNiFacturation", Effect = "Deny", Action = local.actions_compte, Resource = "*" },
      {
        Sid      = "RolesCreesAvecBoundary"
        Effect   = "Deny"
        Action   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
        Resource = "*"
        Condition = {
          StringNotEquals = { "iam:PermissionsBoundary" = local.arn_boundary_charges }
        }
      },
      { Sid = "BoundaryNonRetirable", Effect = "Deny", Action = ["iam:DeleteRolePermissionsBoundary"], Resource = "*" },
      {
        Sid    = "RolesCIIntouchables"
        Effect = "Deny"
        Action = [
          "iam:UpdateAssumeRolePolicy", "iam:AttachRolePolicy", "iam:DetachRolePolicy",
          "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:DeleteRole", "iam:UpdateRole",
        ]
        Resource = local.arn_roles_ci
      },
      {
        Sid      = "BoundariesIntouchables"
        Effect   = "Deny"
        Action   = local.actions_modif_politique
        Resource = [local.arn_boundary_ci, local.arn_boundary_charges]
      },
    ]
  }

  # Plafond des rôles créés par Terraform (cluster, nœuds, pods) : aucune gestion IAM,
  # et aucun accès au state Terraform ni à sa clé de chiffrement.
  politique_boundary_charges = {
    Version = "2012-10-17"
    Statement = [
      { Sid = "Autoriser", Effect = "Allow", Action = "*", Resource = "*" },
      {
        Sid    = "PasDeGestionIAM"
        Effect = "Deny"
        Action = [
          "iam:CreateUser", "iam:CreateAccessKey", "iam:CreateRole", "iam:DeleteRole",
          "iam:AttachRolePolicy", "iam:PutRolePolicy", "iam:UpdateAssumeRolePolicy",
          "iam:PassRole", "iam:CreatePolicy", "iam:CreatePolicyVersion",
        ]
        Resource = "*"
      },
      { Sid = "PasCompte", Effect = "Deny", Action = local.actions_compte, Resource = "*" },
      {
        Sid      = "PasAccesAuState"
        Effect   = "Deny"
        Action   = ["s3:*", "kms:*"]
        Resource = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*", aws_kms_key.state.arn]
      },
    ]
  }
}

resource "aws_iam_policy" "limites_ci" {
  name        = "limites-ci-terraform"
  description = "Permissions boundary du rôle de déploiement : pas d'escalade de privilèges"
  policy      = jsonencode(local.politique_boundary_ci)
}

resource "aws_iam_policy" "limites_charges" {
  name        = "limites-charges-eks"
  description = "Permissions boundary obligatoire des rôles créés par Terraform (cluster, nœuds, pods)"
  policy      = jsonencode(local.politique_boundary_charges)
}
