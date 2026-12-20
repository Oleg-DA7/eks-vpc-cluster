# Доступні AZ у регіоні (без opt-in зон)
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = var.vpc_name
  cidr = var.vpc_cidr
  azs  = local.azs

  # 10.0.0.0/16 ділимо на підмережі:
  #   private: /20 на AZ (10.0.0.0/20, 10.0.16.0/20, 10.0.32.0/20) — worker nodes і поди
  #   public:  /24 на AZ (10.0.48.0/24, 10.0.49.0/24, 10.0.50.0/24) — NAT gateway і load balancer-и
  private_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 4, i)]
  public_subnets  = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 48)]

  # Один NAT gateway на всю VPC: дешевше для навчального середовища.
  # У production — one_nat_gateway_per_az = true (відмовостійкість при падінні AZ).
  enable_nat_gateway     = true
  single_nat_gateway     = true
  one_nat_gateway_per_az = false

  enable_dns_hostnames = true
  enable_dns_support   = true

  # Теги, за якими Kubernetes знаходить підмережі для load balancer-ів
  public_subnet_tags = {
    "kubernetes.io/role/elb"                    = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  tags = var.tags
}
