# Basic example: deploys the module's own sample shell runtime (src/bootstrap and
# src/handler.sh) as a Zip-packaged function on provided.al2023 / arm64.

terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "lambda" {
  source = "../../"

  namespace = "myorg"
  name      = "basic"

  source_dir = "${path.module}/../../src"
}

output "function_name" {
  value = module.lambda.function_name
}

output "function_arn" {
  value = module.lambda.function_arn
}

output "log_group_name" {
  value = module.lambda.log_group_name
}
