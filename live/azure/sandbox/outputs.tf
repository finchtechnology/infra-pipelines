output "vnet_id" {
  description = "ID of the sandbox virtual network."
  value       = module.network.vnet_id
}

output "subnet_ids" {
  description = "Subnet IDs, keyed by name."
  value       = module.network.subnet_ids
}

output "storage_account_name" {
  description = "Name of the storage account."
  value       = module.storage.storage_account_name
}
