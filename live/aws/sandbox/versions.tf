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

  # The state bucket comes from sandbox-bootstrap (`sandboxctl apply bucket`). Its name has a random
  # suffix and is kept in the SSM parameter /sandbox/tfstate-bucket (and the TF_STATE_BUCKET repo
  # variable for CI), so pass it at init:
  #   terraform init -backend-config="bucket=$(aws ssm get-parameter --name /sandbox/tfstate-bucket \
  #     --query Parameter.Value --output text)"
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
