resource "aws_budgets_budget" "monthly" {
  name         = "${var.name_prefix}-monthly-budget"
  budget_type  = "COST"
  limit_amount = "20"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
  metrics      = ["UnblendedCost"] # required by filter_expression

  # Only costs tagged with this project AND environment,
  # so the dev and prod budgets (same AWS account) don't count each other's spend.
  filter_expression {
    and {
      tags {
        key    = "Project"
        values = [var.project]
      }
    }
    and {
      tags {
        key    = "Environment"
        values = [var.environment]
      }
    }
  }

  # One ACTUAL alert per threshold (USD)
  dynamic "notification" {
    for_each = [10, 20]

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "ABSOLUTE_VALUE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }

  tags = var.tags
}
