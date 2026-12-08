variable "region" {
  description = "Région AWS"
  type        = string
  default     = "eu-north-1"
}

variable "name" {
  description = "Nom du cluster et préfixe des ressources"
  type        = string
  default     = "eks-lab"
}

variable "vpc_cidr" {
  description = "Plage d'adresses du VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "kubernetes_version" {
  description = "Version Kubernetes (null = version par défaut d'EKS, toujours en support standard)"
  type        = string
  default     = null
}

variable "node_instance_types" {
  description = "Types d'instances des nœuds (Spot : plusieurs types pour la disponibilité)"
  type        = list(string)
  default     = ["t3.medium", "m5.large"]
}

variable "node_desired_size" {
  description = "Nombre de nœuds"
  type        = number
  default     = 2
}

variable "admin_principal_arn" {
  description = "ARN IAM (utilisateur ou rôle) qui reçoit l'accès admin au cluster en plus de la CI. Vide = aucun."
  type        = string
  default     = ""
}

variable "utiliser_boundary" {
  description = "Imposer la permissions boundary « limites-charges-eks » (créée par bootstrap/) à tous les rôles"
  type        = bool
  default     = true
}
