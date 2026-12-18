# Plan-only tests for the encryption rule. They use a mocked provider, so they need no AWS
# credentials and make no AWS calls. Run with: terraform init -backend=false && terraform test

mock_provider "aws" {}

variables {
  organization = "pbs"
  environment  = "dev"
  product      = "encryption-test"
  owner        = "test"
  repo         = "https://github.com/pbs/terraform-aws-s3-module.git"
}

# Defaults must keep the pre-existing behaviour: AES256 and SSE-C blocked. kms_master_key_id
# and bucket_key_enabled are Optional+Computed in the provider, so an omitted value is unknown
# at plan time and cannot be asserted null here; the module passes null for both by default.
run "defaults_keep_aes256" {
  command = plan

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "default sse_algorithm must be AES256"
  }

  assert {
    condition     = toset(one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).blocked_encryption_types) == toset(["SSE-C"])
    error_message = "default blocked_encryption_types must be [\"SSE-C\"]"
  }
}

run "kms_with_key_and_bucket_key" {
  command = plan

  variables {
    sse_algorithm      = "aws:kms"
    kms_master_key_id  = "arn:aws:kms:us-east-1:111111111111:alias/aws/s3"
    bucket_key_enabled = false
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "sse_algorithm must be passed through"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:us-east-1:111111111111:alias/aws/s3"
    error_message = "kms_master_key_id must be passed through"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).bucket_key_enabled == false
    error_message = "bucket_key_enabled = false must be passed through, not dropped"
  }
}

run "kms_without_key_uses_default_key" {
  command = plan

  variables {
    sse_algorithm = "aws:kms"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "aws:kms without a key must be accepted"
  }
}

run "dsse_accepted" {
  command = plan

  variables {
    sse_algorithm     = "aws:kms:dsse"
    kms_master_key_id = "alias/example"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms:dsse"
    error_message = "aws:kms:dsse must be accepted"
  }
}

run "bucket_key_true_passed_through" {
  command = plan

  variables {
    bucket_key_enabled = true
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.encryption.rule).bucket_key_enabled == true
    error_message = "bucket_key_enabled = true must be passed through"
  }
}

run "rejects_unknown_algorithm" {
  command = plan

  variables {
    sse_algorithm = "AES128"
  }

  expect_failures = [var.sse_algorithm]
}

run "rejects_kms_key_with_aes256" {
  command = plan

  variables {
    sse_algorithm     = "AES256"
    kms_master_key_id = "alias/example"
  }

  expect_failures = [var.kms_master_key_id]
}
