data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
  # Plafond de droits de tous les rôles créés ici (cluster, nœuds, pods) : voir bootstrap/garde-fous-iam.tf
  boundary = var.utiliser_boundary ? "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/limites-charges-eks" : null
}

# --- Réseau ---
# Choix de coût : pas de NAT Gateway (~35 $/mois). Les nœuds sont dans des sous-réseaux
# publics avec IP publique, mais leur groupe de sécurité n'accepte aucun trafic entrant
# depuis Internet. Les sous-réseaux privés restent prêts pour une version "production".

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = var.name
  cidr = var.vpc_cidr
  azs  = local.azs

  public_subnets  = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 10)]

  enable_nat_gateway      = false
  map_public_ip_on_launch = true
  enable_dns_hostnames    = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}

# --- Cluster EKS ---

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  endpoint_public_access = true

  # Identités des pods via EKS Pod Identity (pas d'IRSA, donc pas de fournisseur OIDC à créer).
  enable_irsa                   = false
  iam_role_permissions_boundary = local.boundary

  # Le rôle qui crée le cluster (la CI) en est administrateur ; accès via les "access entries" EKS.
  enable_cluster_creator_admin_permissions = true
  authentication_mode                      = "API"

  access_entries = var.admin_principal_arn == "" ? {} : {
    admin = {
      principal_arn = var.admin_principal_arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  # Journaux du plan de contrôle : audit et authentification (rétention courte = coût faible).
  enabled_log_types                      = ["audit", "authenticator"]
  cloudwatch_log_group_retention_in_days = 3

  addons = {
    coredns                = {}
    kube-proxy             = {}
    eks-pod-identity-agent = { before_compute = true }
    vpc-cni                = { before_compute = true }
  }

  eks_managed_node_groups = {
    spot = {
      ami_type       = "AL2023_x86_64_STANDARD"
      capacity_type  = "SPOT"
      instance_types = var.node_instance_types

      iam_role_permissions_boundary = local.boundary

      min_size     = 1
      max_size     = 3
      desired_size = var.node_desired_size

      # IMDSv2 obligatoire et un seul saut : les pods ne peuvent pas voler les identifiants du nœud.
      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 1
      }
    }
  }
}

# --- Identité IAM d'une application (moindre privilège) ---
# Le pod "api" du namespace "boutique" lit sa configuration dans SSM Parameter Store (gratuit),
# avec un rôle qui ne peut rien faire d'autre.

resource "aws_ssm_parameter" "message" {
  name  = "/${var.name}/boutique/message"
  type  = "SecureString"
  value = "Configuration lue via EKS Pod Identity"
}

module "iam_api" {
  source = "./modules/pod-iam"

  cluster_name         = module.eks.cluster_name
  namespace            = "boutique"
  service_account      = "api"
  account_id           = data.aws_caller_identity.current.account_id
  region               = var.region
  parametres_ssm       = "/${var.name}/boutique/"
  permissions_boundary = local.boundary
}
