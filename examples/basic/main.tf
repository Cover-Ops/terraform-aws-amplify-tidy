# A daily Amplify tidy report for apps in Mumbai. Report only.
locals {
  project     = "acme"
  environment = "production"
  owner       = "platform@acme.example"
}

provider "aws" {
  region = "ap-south-1"

  default_tags {
    tags = {
      Project     = local.project
      Environment = local.environment
      Owner       = local.owner
      CostCentre  = "engineering"
      ManagedBy   = "terraform"
    }
  }
}

module "amplify_tidy" {
  source = "../.."
  # After publishing: source = "github.com/Cover-Ops/terraform-aws-amplify-tidy?ref=v0.1.1"

  project                 = local.project
  environment             = local.environment
  owner                   = local.owner
  report_emails           = [local.owner]
  disable_stale_autobuild = false
}
