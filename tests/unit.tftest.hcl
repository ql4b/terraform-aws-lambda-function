# Unit tests for terraform-aws-lambda-function.
# These run with `command = plan` against mocked providers: no real resources
# are created and no AWS credentials are needed.

mock_provider "aws" {}
mock_provider "archive" {}
mock_provider "null" {}

variables {
  namespace  = "test"
  name       = "fn"
  source_dir = "src"
}

# --- Defaults ---

run "defaults" {
  command = plan

  assert {
    condition     = aws_lambda_function.this.function_name == "test-fn"
    error_message = "Function name should come from the label (namespace-name)."
  }

  assert {
    condition     = aws_lambda_function.this.package_type == "Zip"
    error_message = "package_type should default to Zip."
  }

  assert {
    condition     = aws_lambda_function.this.runtime == "provided.al2023" && aws_lambda_function.this.handler == "bootstrap"
    error_message = "Runtime and handler should default to provided.al2023 / bootstrap."
  }

  assert {
    condition     = one(aws_lambda_function.this.architectures) == "arm64"
    error_message = "Architecture should default to arm64."
  }

  assert {
    condition     = aws_lambda_function.this.memory_size == 128 && aws_lambda_function.this.timeout == 3
    error_message = "Memory and timeout should default to 128 MB and 3 s."
  }

  assert {
    condition     = aws_cloudwatch_log_group.lambda_logs.retention_in_days == 14
    error_message = "Log retention should default to 14 days."
  }

  assert {
    condition     = aws_cloudwatch_log_group.lambda_logs.name == "/aws/lambda/test-fn"
    error_message = "Log group name should be /aws/lambda/<function name>."
  }

  assert {
    condition     = length(data.archive_file.lambda_zip) == 1
    error_message = "A zip should be built from source_dir by default."
  }

  assert {
    condition     = length(null_resource.bootstrap_template) == 0 && length(null_resource.handler_template) == 0 && length(null_resource.makefile_template) == 0
    error_message = "Template resources should not be created by default."
  }
}

# --- IAM ---

run "execution_role" {
  command = plan

  assert {
    condition     = aws_iam_role.lambda_execution.name == "test-fn-execution"
    error_message = "Execution role should be named <function name>-execution."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.lambda_basic_execution.policy_arn == "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    error_message = "Only the AWS basic execution policy should be attached."
  }
}

# --- Packaging ---

run "prebuilt_zip_skips_archive" {
  command = plan

  variables {
    source_dir = null
    filename   = "function.zip"
  }

  assert {
    condition     = length(data.archive_file.lambda_zip) == 0
    error_message = "No archive should be built when filename is set."
  }

  assert {
    condition     = aws_lambda_function.this.filename == "function.zip"
    error_message = "The prebuilt zip should be used as the function package."
  }
}

run "image_package" {
  command = plan

  variables {
    source_dir   = null
    package_type = "Image"
    image_uri    = "123456789012.dkr.ecr.us-east-1.amazonaws.com/app:latest"
    image_config = {
      command = ["app.handler"]
    }
  }

  assert {
    condition     = length(data.archive_file.lambda_zip) == 0
    error_message = "No archive should be built for Image package type."
  }

  assert {
    condition     = aws_lambda_function.this.image_uri == "123456789012.dkr.ecr.us-east-1.amazonaws.com/app:latest"
    error_message = "image_uri should be passed through."
  }

  assert {
    condition     = aws_lambda_function.this.handler == null && aws_lambda_function.this.runtime == null
    error_message = "handler and runtime must be unset for Image package type."
  }

  assert {
    condition     = length(aws_lambda_function.this.image_config) == 1
    error_message = "image_config block should be rendered when provided."
  }
}

# --- Optional settings ---

run "template_resources_enabled" {
  command = plan

  variables {
    create_templates = true
  }

  assert {
    condition     = length(null_resource.bootstrap_template) == 1 && length(null_resource.handler_template) == 1 && length(null_resource.makefile_template) == 1
    error_message = "create_templates should create all three template resources."
  }
}

run "environment_variables_rendered" {
  command = plan

  variables {
    environment_variables = { FOO = "bar" }
  }

  assert {
    condition     = length(aws_lambda_function.this.environment) == 1
    error_message = "An environment block should be rendered when variables are given."
  }
}

run "no_environment_block_by_default" {
  command = plan

  assert {
    condition     = length(aws_lambda_function.this.environment) == 0
    error_message = "No environment block should be rendered when variables are empty."
  }
}

run "layers_and_concurrency" {
  command = plan

  variables {
    layers                         = ["arn:aws:lambda:us-east-1:123456789012:layer:jq:1"]
    reserved_concurrent_executions = 5
  }

  assert {
    condition     = length(aws_lambda_function.this.layers) == 1
    error_message = "Layers should be passed through."
  }

  assert {
    condition     = aws_lambda_function.this.reserved_concurrent_executions == 5
    error_message = "reserved_concurrent_executions should be passed through."
  }
}

# --- Outputs ---

run "ssm_parameters" {
  command = plan

  assert {
    condition     = aws_ssm_parameter.function_name.name == "/test-fn/function_name"
    error_message = "SSM parameter names should be prefixed with /<function name>/."
  }
}

# --- Input validation ---

run "rejects_bad_architecture" {
  command = plan

  variables {
    architecture = "mips"
  }

  expect_failures = [var.architecture]
}

run "rejects_bad_memory" {
  command = plan

  variables {
    memory_size = 64
  }

  expect_failures = [var.memory_size]
}

run "rejects_bad_timeout" {
  command = plan

  variables {
    timeout = 901
  }

  expect_failures = [var.timeout]
}

run "rejects_bad_log_retention" {
  command = plan

  variables {
    log_retention_days = 10
  }

  expect_failures = [var.log_retention_days]
}

run "rejects_bad_package_type" {
  command = plan

  variables {
    package_type = "Docker"
  }

  expect_failures = [var.package_type]
}

run "rejects_negative_concurrency" {
  command = plan

  variables {
    reserved_concurrent_executions = -2
  }

  expect_failures = [var.reserved_concurrent_executions]
}
