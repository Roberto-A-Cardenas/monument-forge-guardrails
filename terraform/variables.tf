variable "aws_region" {
  description = "AWS region to deploy the demo resources into"
  type        = string
  default     = "us-east-1"
}

variable "aws_profile" {
  description = "AWS CLI/SDK profile to use for authentication"
  type        = string
  default     = "default"
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "multi_az" {
  description = "Whether the RDS instance is Multi-AZ."
  type        = bool
  default     = false
}
