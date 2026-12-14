# The Azure sandbox stack. CI checks it on every pull request that touches it; plans and applies
# run locally, because the sandbox's GitHub identity can't be granted roles. It uses the module
# library by Git source, pinned to release tags.

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

locals {
  tags = {
    environment = "sandbox"
    managed_by  = "Terraform"
    project     = "infra-pipelines"
  }
}

module "network" {
  #checkov:skip=CKV_TF_1:Pinned to a release tag of our own module library, so upgrades read as versions in review.
  source = "git::https://github.com/finchtechnology/terraform-modules-aws-azure.git//modules/azure/network?ref=azure-network-v0.1.0"

  name                = "finch-live"
  resource_group_name = var.resource_group_name

  # The data subnet can reach the storage account below through its service endpoint.
  subnets = {
    app  = { address_prefix = "10.1.0.0/24" }
    data = { address_prefix = "10.1.1.0/24", service_endpoints = ["Microsoft.Storage"] }
  }

  tags = local.tags
}

module "storage" {
  #checkov:skip=CKV_TF_1:Pinned to a release tag of our own module library, so upgrades read as versions in review.
  source = "git::https://github.com/finchtechnology/terraform-modules-aws-azure.git//modules/azure/secure-storage?ref=azure-secure-storage-v0.1.0"

  # Unique and stable for the sandbox's resource group.
  storage_account_name = "finchlive${substr(sha1(data.azurerm_resource_group.this.id), 0, 12)}"
  resource_group_name  = var.resource_group_name
  containers           = ["artifacts"]
  allowed_subnet_ids   = [module.network.subnet_ids["data"]]

  tags = local.tags
}
