# State VPC зберігається в S3. Бакет створюється один раз вручну (див. README, крок 3).
# У backend-блоці не можна використовувати змінні, тому значення записані явно.
terraform {
  backend "s3" {
    bucket       = "mlops-tfstate-shadrunov"
    key          = "vpc/terraform.tfstate"
    region       = "eu-north-1"
    profile      = "goit-terraform"
    encrypt      = true
    use_lockfile = true # блокування state через lock-файл у S3 (без DynamoDB)
  }
}
