terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # The state bucket comes from sandbox-bootstrap (`sandboxctl apply bucket`) and is named per
  # account, so pass it at init:
  #   terraform init -backend-config="bucket=sandbox-tfstate-<account-id>"
  backend "s3" {
    key          = "infra-pipelines/live/aws/sandbox/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      environment = "sandbox"
      managed_by  = "Terraform"
      project     = "infra-pipelines"
    }
  }
}
