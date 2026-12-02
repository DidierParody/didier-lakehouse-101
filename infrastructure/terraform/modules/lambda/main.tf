locals {
  dist = "${path.root}/../../dist/lambdas" # built by scripts/package.sh
}

# Google Drive (catalogos + selected lotes) -> landing/
resource "aws_lambda_function" "ingest_drive" {
  function_name    = "${var.name_prefix}-ingest-drive-lambda"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "handler.handler"
  filename         = "${local.dist}/ingest_drive.zip"
  source_code_hash = filebase64sha256("${local.dist}/ingest_drive.zip")
  timeout          = 300
  memory_size      = 512

  environment {
    variables = {
      BUCKET            = var.data_bucket
      GCP_SECRET_ID     = var.gcp_secret.name
      STATE_TABLE       = var.state_table.name
      CATALOG_FOLDER_ID = var.drive_folders.catalogos
      LOTES_FOLDER_ID   = var.drive_folders.lotes
      LOTES             = "lote_01" # comma-separated; add lote_02,lote_03 later
    }
  }

  tags = var.tags
}

# landing/**.xlsx -> CSV next to it
resource "aws_lambda_function" "xlsx_to_csv" {
  function_name    = "${var.name_prefix}-xlsx-to-csv-lambda"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "handler.handler"
  filename         = "${local.dist}/xlsx_to_csv.zip"
  source_code_hash = filebase64sha256("${local.dist}/xlsx_to_csv.zip")
  timeout          = 120
  memory_size      = 512

  tags = var.tags
}

resource "aws_lambda_permission" "s3_invoke_xlsx_to_csv" {
  statement_id  = "AllowDataBucket"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.xlsx_to_csv.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.data_bucket}"
}

# Suffix filter: the CSVs it writes don't trigger it again
resource "aws_s3_bucket_notification" "data" {
  bucket = var.data_bucket

  lambda_function {
    lambda_function_arn = aws_lambda_function.xlsx_to_csv.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "landing/"
    filter_suffix       = ".xlsx"
  }

  depends_on = [aws_lambda_permission.s3_invoke_xlsx_to_csv]
}
