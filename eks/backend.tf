# State EKS зберігається в тому самому S3-бакеті, що й VPC, але під іншим ключем.
terraform {
  backend "s3" {
    bucket       = "mlops-tfstate-shadrunov"
    key          = "eks/terraform.tfstate"
    region       = "eu-north-1"
    profile      = "goit-terraform"
    encrypt      = true
    use_lockfile = true
  }
}
