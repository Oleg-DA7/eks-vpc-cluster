variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "aws_profile" {
  description = "Профіль AWS CLI з ключами доступу"
  type        = string
  default     = "goit-terraform"
}

variable "vpc_name" {
  description = "Назва VPC"
  type        = string
  default     = "mlops-vpc"
}

variable "vpc_cidr" {
  description = "CIDR-блок VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Кількість availability zones (EKS потребує щонайменше 2)"
  type        = number
  default     = 3

  validation {
    condition     = var.az_count >= 2
    error_message = "Для EKS потрібно щонайменше 2 availability zones."
  }
}

variable "cluster_name" {
  description = "Назва майбутнього EKS-кластера (для тегів підмереж)"
  type        = string
  default     = "mlops-eks"
}

variable "tags" {
  description = "Теги для всіх ресурсів"
  type        = map(string)
  default = {
    Project   = "mlops-homework"
    Lesson    = "eks-vpc-cluster"
    ManagedBy = "terraform"
  }
}
