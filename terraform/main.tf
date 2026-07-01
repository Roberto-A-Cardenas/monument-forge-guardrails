data "aws_availability_zones" "available" {
  state = "available"
}

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# --- Minimal VPC for the RDS instance --------------------------------------
# This sandbox account has no default VPC, so we create the smallest possible
# network to satisfy Multi-AZ RDS's requirement for subnets in 2+ AZs. No NAT
# gateway or internet gateway is created, so this adds no ongoing cost.
resource "aws_vpc" "demo" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "monument-forge-guardrails-demo"
  }
}

resource "aws_subnet" "demo" {
  count             = 2
  vpc_id            = aws_vpc.demo.id
  cidr_block        = cidrsubnet(aws_vpc.demo.cidr_block, 8, count.index)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name = "monument-forge-guardrails-demo-${count.index}"
  }
}

# Locks down the VPC's default security group, which AWS creates automatically
# and otherwise ships with no explicit rules recorded in Terraform (CKV2_AWS_12).
resource "aws_default_security_group" "demo" {
  vpc_id = aws_vpc.demo.id
  # No ingress/egress blocks: denies all traffic on the default SG.
}

# --- S3 bucket -----------------------------------------------------------
resource "aws_s3_bucket" "demo" {
  bucket = "monument-forge-guardrails-demo-${random_id.bucket_suffix.hex}"

  tags = {
    Name    = "monument-forge-guardrails-demo"
    Purpose = "public-cost-security-gate-demo"
  }
}

resource "aws_s3_bucket_ownership_controls" "demo" {
  bucket = aws_s3_bucket.demo.id

  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

resource "aws_s3_bucket_acl" "demo" {
  bucket = aws_s3_bucket.demo.id
  acl    = "public-read"

  depends_on = [aws_s3_bucket_ownership_controls.demo]
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket = aws_s3_bucket.demo.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_server_side_encryption_configuration" "demo" {
  bucket = aws_s3_bucket.demo.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "demo" {
  bucket = aws_s3_bucket.demo.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# --- Networking for RDS ----------------------------------------------------

resource "aws_db_subnet_group" "demo" {
  name       = "monument-forge-demo-db-subnet-group"
  subnet_ids = aws_subnet.demo[*].id

  tags = {
    Name = "monument-forge-guardrails-demo"
  }
}

resource "aws_security_group" "rds" {
  name        = "monument-forge-demo-rds-sg"
  description = "Allows PostgreSQL access from within the demo VPC for the Monument Forge Guardrails demo RDS instance"
  vpc_id      = aws_vpc.demo.id

  ingress {
    description = "PostgreSQL access from within the VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.demo.cidr_block]
  }

  egress {
    description = "Allow outbound traffic within the VPC only"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [aws_vpc.demo.cidr_block]
  }

  tags = {
    Name = "monument-forge-guardrails-demo"
  }
}

resource "aws_db_parameter_group" "demo" {
  name   = "monument-forge-demo-pg16"
  family = "postgres16"

  parameter {
    name  = "log_statement"
    value = "all"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1"
  }

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  tags = {
    Name = "monument-forge-guardrails-demo"
  }
}

# --- RDS instance ------------------------------------------------------
# See var.db_instance_class / var.multi_az.
resource "aws_db_instance" "demo" {
  identifier     = "monument-forge-demo-rds"
  engine         = "postgres"
  engine_version = "16.4"
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name                      = "monumentforgedemo"
  username                     = "demoadmin"
  manage_master_user_password  = true
  iam_database_authentication_enabled = true

  multi_az                = var.multi_az
  publicly_accessible     = false
  db_subnet_group_name    = aws_db_subnet_group.demo.name
  vpc_security_group_ids  = [aws_security_group.rds.id]
  parameter_group_name    = aws_db_parameter_group.demo.name

  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  backup_retention_period     = 7
  auto_minor_version_upgrade  = true
  copy_tags_to_snapshot       = true
  deletion_protection         = false
  skip_final_snapshot         = true

  tags = {
    Name = "monument-forge-guardrails-demo"
  }
}
