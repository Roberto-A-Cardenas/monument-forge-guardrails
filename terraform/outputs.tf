output "s3_bucket_name" {
  description = "Name of the demo S3 bucket"
  value       = aws_s3_bucket.demo.bucket
}

output "rds_endpoint" {
  description = "Connection endpoint for the demo RDS instance"
  value       = aws_db_instance.demo.endpoint
}

output "rds_instance_class" {
  description = "Instance class of the demo RDS instance"
  value       = aws_db_instance.demo.instance_class
}
