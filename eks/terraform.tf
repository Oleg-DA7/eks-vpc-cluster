terraform {
  # >= 1.10: потрібен для нативного блокування state в S3 (use_lockfile)
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59, < 7.0" # мінімальна версія, якої вимагає модуль EKS v21
    }
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile

  default_tags {
    tags = var.tags
  }
}
