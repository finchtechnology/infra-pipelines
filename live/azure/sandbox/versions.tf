terraform {
  required_version = ">= 1.17"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  # Local state: the Azure sandbox lasts 4 hours and has no state storage from the bootstrap, so
  # state stays on the machine that runs the plan and apply, and is cleared for each new sandbox.
}

provider "azurerm" {
  features {}

  # The sandbox identity can't register resource providers.
  resource_provider_registrations = "none"

  # Storage account keys are off, so Terraform signs in to storage with Entra ID.
  storage_use_azuread = true
}
