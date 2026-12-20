resource "aws_ecr_repository" "main" {
  name                 = var.ecr_name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true # Dedicated homework repository only.

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = var.ecr_name
  }
}

# No public grants: IAM controls normal access. An optional named principal
# can receive pull-only access. Deny non-TLS requests to this repository.
resource "aws_ecr_repository_policy" "main" {
  repository = aws_ecr_repository.main.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["ecr:*"]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
      ], var.pull_principal == "" ? [] : [
      {
        Sid       = "AllowNamedPrincipalPull"
        Effect    = "Allow"
        Principal = { AWS = var.pull_principal }
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer"
        ]
      }
    ])
  })
}
