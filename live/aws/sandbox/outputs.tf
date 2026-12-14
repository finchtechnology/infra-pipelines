output "vpc_id" {
  description = "ID of the sandbox VPC."
  value       = module.network.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.network.private_subnet_ids
}

output "artifacts_bucket" {
  description = "Name of the artifacts bucket."
  value       = module.artifacts.bucket_id
}

output "public_subnet_ids" {
  description = "Public subnet IDs."
  value       = module.network.public_subnet_ids
}

output "flow_log_group_name" {
  description = "CloudWatch Logs group that receives the VPC flow logs."
  value       = module.network.flow_log_group_name
}

output "artifacts_bucket_arn" {
  description = "ARN of the artifacts bucket, for policies that grant access to it."
  value       = module.artifacts.bucket_arn
}
