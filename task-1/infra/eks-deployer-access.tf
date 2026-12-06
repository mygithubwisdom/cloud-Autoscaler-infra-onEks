variable "application_deployer_role_arn" {
  description = "Dedicated GitHub application delivery role ARN."
  type        = string
  default     = null
}

resource "aws_eks_access_entry" "application_deployer" {
  count             = var.application_deployer_role_arn == null ? 0 : 1
  cluster_name      = aws_eks_cluster.main.name
  principal_arn     = var.application_deployer_role_arn
  kubernetes_groups = ["task-api-deployers"]
  type              = "STANDARD"
}
