terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  # State is local (infra/terraform.tfstate, gitignored) until you choose
  # otherwise. To keep it in S3 instead, create a bucket and uncomment:
  # backend "s3" {
  #   bucket       = "fwkion-terraform-state"
  #   key          = "woof/terraform.tfstate"
  #   region       = "eu-west-2"
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = var.name_prefix, ManagedBy = "terraform" }
  }
}

# CloudFront only accepts certificates from us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
  default_tags {
    tags = { Project = var.name_prefix, ManagedBy = "terraform" }
  }
}

data "aws_caller_identity" "current" {}
