terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  # The state bucket is created before this stack, with a random suffix in its name (never the
  # account ID). CI reads its name from the TF_STATE_BUCKET repo variable; pass it at init:
  #   terraform init -backend-config="bucket=<state bucket name>"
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
