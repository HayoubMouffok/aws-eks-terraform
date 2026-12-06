variable "region" {
  description = "Région AWS"
  type        = string
  default     = "eu-north-1"
}

variable "github_owner" {
  description = "Propriétaire du dépôt GitHub autorisé à se connecter à AWS"
  type        = string
  default     = "HayoubMouffok"
}

variable "github_repo" {
  description = "Nom du dépôt GitHub"
  type        = string
  default     = "aws-eks-terraform"
}

variable "budget_usd" {
  description = "Budget mensuel en dollars avant alerte"
  type        = string
  default     = "20"
}

variable "alert_email" {
  description = "Adresse qui reçoit les alertes de budget"
  type        = string
}
