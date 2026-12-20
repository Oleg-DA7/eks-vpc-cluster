output "cluster_name" {
  description = "Назва EKS-кластера"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Endpoint Kubernetes API"
  value       = module.eks.cluster_endpoint
}

output "cluster_version" {
  description = "Версія Kubernetes"
  value       = module.eks.cluster_version
}

output "cluster_security_group_id" {
  description = "Security group control plane"
  value       = module.eks.cluster_security_group_id
}

output "node_security_group_id" {
  description = "Спільна security group worker nodes"
  value       = module.eks.node_security_group_id
}

output "node_groups" {
  description = "Node group-и: статус, мітки, taint-и"
  value = {
    for name, ng in module.eks.eks_managed_node_groups : name => {
      status = ng.node_group_status
      labels = ng.node_group_labels
      taints = ng.node_group_taints
    }
  }
}

output "vpc_id" {
  description = "VPC, отримана з remote state"
  value       = local.vpc_id
}

output "configure_kubectl" {
  description = "Команда для підключення kubectl до кластера"
  value       = "aws eks --region ${var.region} update-kubeconfig --name ${module.eks.cluster_name} --profile ${var.aws_profile}"
}
