# Request first, then enable validation after publishing the ACM CNAME.
resource "aws_acm_certificate" "api" {
  count             = var.domain_name == null ? 0 : 1
  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_acm_certificate_validation" "api" {
  count           = var.enable_acm_validation ? 1 : 0
  certificate_arn = one(aws_acm_certificate.api[*].arn)
  validation_record_fqdns = flatten([
    for certificate in aws_acm_certificate.api : [
      for record in certificate.domain_validation_options : record.resource_record_name
    ]
  ])

  lifecycle {
    precondition {
      condition     = var.domain_name != null
      error_message = "Set domain_name before enabling ACM certificate validation."
    }
  }
}
