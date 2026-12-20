locals {
  vpc_id          = data.terraform_remote_state.vpc.outputs.vpc_id
  private_subnets = data.terraform_remote_state.vpc.outputs.private_subnets
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  # Мережа — з VPC state (data.tf).
  # Production-like варіант: control plane ENI і worker nodes у private subnets,
  # вихід в інтернет — через NAT gateway; public subnets лишаються для load balancer-ів.
  vpc_id     = local.vpc_id
  subnet_ids = local.private_subnets

  # Публічний endpoint API-сервера, щоб kubectl працював з локального комп'ютера
  endpoint_public_access = true

  # IAM-користувач, який запускає terraform apply, отримує права адміністратора кластера
  # (через EKS access entries) — потрібно для kubectl get nodes
  enable_cluster_creator_admin_permissions = true

  # Модуль v21 не встановлює системні addon-и автоматично, тому вказуємо їх явно.
  # vpc-cni і pod-identity-agent — до створення вузлів (before_compute), інакше вузли не стануть Ready.
  addons = {
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    coredns    = {}
  }

  # Навчальне середовище: без власного KMS-ключа (у нього мінімальний період видалення 7 днів)
  # і без CloudWatch-логів control plane — менше витрат і ресурсів, що лишаються після destroy
  create_kms_key              = false
  encryption_config           = null
  attach_encryption_policy    = false
  enabled_log_types           = []
  create_cloudwatch_log_group = false

  eks_managed_node_groups = {
    # Пул для загальних навантажень: системні поди (coredns), API-сервіси, препроцесинг
    cpu-nodes = {
      name           = "cpu-nodes"
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.cpu_instance_types
      capacity_type  = "ON_DEMAND"

      min_size     = var.cpu_node_count.min
      max_size     = var.cpu_node_count.max
      desired_size = var.cpu_node_count.desired

      labels = {
        workload   = "cpu"
        node-group = "cpu-nodes"
      }
    }

    # Ізольований пул для ML-навантажень (GPU).
    # Taint не пускає сюди звичайні поди: на цих вузлах запускаються лише поди
    # з відповідним toleration і nodeSelector workload=gpu (див. README).
    gpu-nodes = {
      name           = "gpu-nodes"
      ami_type       = var.gpu_ami_type
      instance_types = var.gpu_instance_types
      capacity_type  = "ON_DEMAND"

      min_size     = var.gpu_node_count.min
      max_size     = var.gpu_node_count.max
      desired_size = var.gpu_node_count.desired

      labels = {
        workload   = "gpu"
        node-group = "gpu-nodes"
      }

      taints = {
        gpu = {
          key    = "nvidia.com/gpu"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }

  tags = var.tags
}
