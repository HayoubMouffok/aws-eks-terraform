# Tests sans compte AWS : fournisseur simulé, on vérifie les politiques générées.
mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/eks/test" }
  }
}

variables {
  cluster_name         = "eks-lab"
  namespace            = "boutique"
  service_account      = "api"
  account_id           = "123456789012"
  region               = "eu-north-1"
  parametres_ssm       = "/eks-lab/boutique/"
  permissions_boundary = "arn:aws:iam::123456789012:policy/limites-charges-eks"
}

run "aucun_joker_sur_les_actions" {
  command = apply
  assert {
    condition     = alltrue([for s in output.politique.Statement : !contains(flatten([s.Action]), "*") && !anytrue([for a in flatten([s.Action]) : endswith(a, ":*")])])
    error_message = "Une action en joker (* ou service:*) a été accordée."
  }
}

run "lecture_seule_sur_le_chemin_de_l_application" {
  command = apply
  assert {
    condition     = output.politique.Statement[0].Resource == "arn:aws:ssm:eu-north-1:123456789012:parameter/eks-lab/boutique/*"
    error_message = "L'accès SSM n'est pas limité au chemin de l'application."
  }
  assert {
    condition     = length(setsubtract(output.politique.Statement[0].Action, ["ssm:GetParameter", "ssm:GetParametersByPath"])) == 0
    error_message = "Le pod peut faire autre chose que lire ses paramètres."
  }
}

run "dechiffrement_uniquement_via_ssm" {
  command = apply
  assert {
    condition     = output.politique.Statement[1].Condition.StringEquals["kms:ViaService"] == "ssm.eu-north-1.amazonaws.com"
    error_message = "kms:Decrypt n'est pas limité aux appels passant par SSM."
  }
}

run "confiance_limitee_a_pod_identity_du_compte" {
  command = apply
  assert {
    condition     = output.confiance.Statement[0].Principal.Service == "pods.eks.amazonaws.com" && output.confiance.Statement[0].Condition.StringEquals["aws:SourceAccount"] == "123456789012"
    error_message = "Le rôle peut être endossé par autre chose que Pod Identity de ce compte."
  }
}

run "boundary_imposee" {
  command = apply
  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::123456789012:policy/limites-charges-eks"
    error_message = "Le rôle n'a pas de permissions boundary."
  }
}
