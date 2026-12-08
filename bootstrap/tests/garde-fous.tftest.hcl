# Tests sans compte AWS : fournisseur simulé, on vérifie les garde-fous IAM générés.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::123456789012:policy/limites-ci-terraform" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/gha-terraform-test" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-north-1:123456789012:key/test" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::tfstate-test" }
  }
}

variables {
  alert_email = "alerte@example.com"
}

run "role_apply_plafonne_par_une_boundary" {
  command = apply
  assert {
    condition     = aws_iam_role.apply.permissions_boundary == aws_iam_policy.limites_ci.arn
    error_message = "Le rôle de déploiement n'a pas de permissions boundary."
  }
}

run "pas_d_identifiants_permanents" {
  command = apply
  assert {
    condition     = contains(local.politique_boundary_ci.Statement[1].Action, "iam:CreateAccessKey") && local.politique_boundary_ci.Statement[1].Effect == "Deny"
    error_message = "La CI pourrait créer des clés d'accès permanentes."
  }
}

run "roles_crees_uniquement_avec_la_boundary_des_charges" {
  command = apply
  assert {
    condition     = local.politique_boundary_ci.Statement[3].Condition.StringNotEquals["iam:PermissionsBoundary"] == "arn:aws:iam::123456789012:policy/limites-charges-eks"
    error_message = "La CI pourrait créer un rôle sans plafond (escalade de privilèges)."
  }
}

run "la_ci_ne_peut_pas_modifier_ses_propres_droits" {
  command = apply
  assert {
    condition     = local.politique_boundary_ci.Statement[5].Resource == "arn:aws:iam::123456789012:role/gha-terraform-*" && contains(local.politique_boundary_ci.Statement[5].Action, "iam:AttachRolePolicy")
    error_message = "La CI pourrait s'attribuer de nouveaux droits."
  }
}

run "charges_sans_gestion_iam_ni_acces_au_state" {
  command = apply
  assert {
    condition     = contains(local.politique_boundary_charges.Statement[1].Action, "iam:PassRole") && contains(local.politique_boundary_charges.Statement[3].Action, "s3:*")
    error_message = "Un rôle du cluster pourrait gérer IAM ou lire le state Terraform."
  }
}
