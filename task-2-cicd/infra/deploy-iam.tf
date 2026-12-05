variable "deployment_cluster_arn" {
  description = "Exact EKS cluster ARN. Leave null until delivery is commissioned."
  type        = string
  default     = null
  validation {
    condition     = var.deployment_cluster_arn == null ? true : can(regex("^arn:aws:eks:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+$", var.deployment_cluster_arn))
    error_message = "Supply an exact EKS cluster ARN."
  }
}

data "aws_iam_policy_document" "deployment_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.existing_github_oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repository}:environment:production"]
    }
  }
}

resource "aws_iam_role" "delivery" {
  for_each           = var.deployment_cluster_arn == null ? toset([]) : toset(["endpoint", "application"])
  name               = "github-task-api-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.deployment_trust.json
}

resource "aws_iam_role_policy" "delivery" {
  for_each = aws_iam_role.delivery
  role     = each.value.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = each.key == "endpoint" ? ["eks:DescribeCluster", "eks:DescribeUpdate", "eks:UpdateClusterConfig"] : ["eks:DescribeCluster"]
      Resource = var.deployment_cluster_arn
    }]
  })
}

output "delivery_role_arns" {
  value = { for name, role in aws_iam_role.delivery : name => role.arn }
}
