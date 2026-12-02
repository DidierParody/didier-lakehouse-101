locals {
  # One empty "folder/" object per prefix, keyed "<bucket role>/<prefix>"
  folders = merge([
    for b, prefixes in var.bucket_folders : { for p in prefixes : "${b}/${p}" => { bucket = b, key = p } }
  ]...)

  # Storage class transitions per data bucket layer
  layer_transitions = {
    landing = { days = 30, storage_class = "GLACIER" }
    bronze  = { days = 90, storage_class = "STANDARD_IA" }
    silver  = { days = 60, storage_class = "STANDARD_IA" }
    gold    = { days = 90, storage_class = "STANDARD_IA" }
  }
}

resource "aws_s3_bucket" "bucket" {
  for_each = var.bucket_names

  bucket = each.value
  tags   = var.tags
}

# Pin "private" in code so it can't drift from the AWS default
resource "aws_s3_bucket_public_access_block" "bucket" {
  for_each = aws_s3_bucket.bucket

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "bucket" {
  for_each = aws_s3_bucket.bucket

  bucket = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_object" "folder" {
  for_each = local.folders

  bucket  = aws_s3_bucket.bucket[each.value.bucket].id
  key     = each.value.key
  content = ""
  tags    = var.tags
}

resource "aws_s3_bucket_lifecycle_configuration" "bucket" {
  for_each = aws_s3_bucket.bucket

  bucket     = each.value.id
  depends_on = [aws_s3_bucket_versioning.bucket] # noncurrent rules need versioning on first

  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # Athena writes a result file per query and never cleans up
  dynamic "rule" {
    for_each = each.key == "data" ? ["athena-results/"] : []

    content {
      id     = "expire-athena-results"
      status = "Enabled"

      filter {
        prefix = rule.value
      }

      expiration {
        days = 7
      }
    }
  }

  dynamic "rule" {
    for_each = each.key == "data" ? local.layer_transitions : {}

    content {
      id     = rule.key
      status = "Enabled"

      filter {
        prefix = "${rule.key}/"
      }

      transition {
        days          = rule.value.days
        storage_class = rule.value.storage_class
      }
    }
  }
}
