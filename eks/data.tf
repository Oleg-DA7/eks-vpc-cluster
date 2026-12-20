# Читаємо output-и VPC-конфігурації з її state-файлу в S3.
# Так eks/ отримує vpc_id і ID підмереж, не створюючи VPC сам і без кореневого main.tf.
data "terraform_remote_state" "vpc" {
  backend = "s3"

  config = {
    bucket  = "mlops-tfstate-shadrunov"
    key     = "vpc/terraform.tfstate"
    region  = "eu-north-1"
    profile = "goit-terraform"
  }
}
