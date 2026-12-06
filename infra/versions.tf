terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bucket passé à l'init : -backend-config="bucket=..."
  # use_lockfile : verrou natif S3 (Terraform >= 1.10), plus besoin de DynamoDB.
  backend "s3" {
    key          = "eks/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project   = "aws-eks-terraform"
      ManagedBy = "terraform"
    }
  }
}
