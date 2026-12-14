# The sandbox stack this repo plans on every pull request (and, from milestone 7, applies on merge).
# It uses the module library by Git source, pinned to release tags.

locals {
  tags = {
    environment = "sandbox"
    managed_by  = "Terraform"
    stack       = "infra-pipelines/live/aws/sandbox"
  }
}

module "network" {
  #checkov:skip=CKV_TF_1:Pinned to a release tag of our own module library, so upgrades read as versions in review.
  source = "git::https://github.com/finchtechnology/terraform-modules-aws-azure.git//modules/aws/network?ref=aws-network-v0.1.0"

  name = "finch-live"
  tags = local.tags
}

module "artifacts" {
  #checkov:skip=CKV_TF_1:Pinned to a release tag of our own module library, so upgrades read as versions in review.
  source = "git::https://github.com/finchtechnology/terraform-modules-aws-azure.git//modules/aws/secure-bucket?ref=aws-secure-bucket-v0.1.0"

  # Bucket names are global, so a random suffix keeps this one unique; account IDs never go in
  # resource names.
  bucket_name = "finch-live-artifacts-${random_id.artifacts.hex}"

  # The sandbox is deleted after 4 hours; never set this in a long-lived account.
  force_destroy = true

  tags = local.tags
}

resource "random_id" "artifacts" {
  byte_length = 4
}
