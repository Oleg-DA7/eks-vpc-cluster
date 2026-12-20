variable "region" {
  description = "AWS region (має збігатися з регіоном VPC)"
  type        = string
  default     = "eu-north-1"
}

variable "aws_profile" {
  description = "Профіль AWS CLI з ключами доступу"
  type        = string
  default     = "goit-terraform"
}

variable "cluster_name" {
  description = "Назва EKS-кластера"
  type        = string
  default     = "mlops-eks"
}

variable "kubernetes_version" {
  description = "Версія Kubernetes. Обирайте версію зі standard support: на extended support control plane коштує $0.60/год замість $0.10/год"
  type        = string
  default     = "1.36"
}

# ---------- cpu-nodes: загальні сервіси (API, системні поди, препроцесинг) ----------
variable "cpu_instance_types" {
  description = "Типи інстансів для cpu-nodes"
  type        = list(string)
  default     = ["t3.small"]
}

variable "cpu_node_count" {
  description = "Кількість вузлів cpu-nodes: min / max / desired"
  type        = object({ min = number, max = number, desired = number })
  default     = { min = 1, max = 3, desired = 2 }
}

# ---------- gpu-nodes: ізольований пул для ML-навантажень (training / inference) ----------
# За замовчуванням — імітація GPU на t3.small (див. README, розділ «GPU node group»).
# Для реального GPU: gpu_instance_types = ["g4dn.xlarge"], gpu_ami_type = "AL2023_x86_64_NVIDIA"
variable "gpu_instance_types" {
  description = "Типи інстансів для gpu-nodes"
  type        = list(string)
  default     = ["t3.small"]
}

variable "gpu_ami_type" {
  description = "Тип AMI для gpu-nodes: AL2023_x86_64_STANDARD (імітація) або AL2023_x86_64_NVIDIA (реальний GPU)"
  type        = string
  default     = "AL2023_x86_64_STANDARD"
}

variable "gpu_node_count" {
  description = "Кількість вузлів gpu-nodes: min / max / desired"
  type        = object({ min = number, max = number, desired = number })
  default     = { min = 1, max = 2, desired = 1 }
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
