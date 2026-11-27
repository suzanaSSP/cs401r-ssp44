# monitoring/alerts/sns.tf
locals {
  tiers = {
    p1 = "P1: Wake on-call + page manager"
    p2 = "P2: Page on-call"
    p3 = "P3: Slack + ticket"
    p4 = "P4: Ticket only"
  }
}

resource "aws_sns_topic" "alerts" {
  for_each = local.tiers
  name     = "northstar-alerts-${each.key}"
  tags     = { Severity = upper(each.key), Description = each.value }
}

# P1: On-call paging endpoint + Engineering Manager notification
resource "aws_sns_topic_subscription" "p1_oncall" {
  topic_arn = aws_sns_topic.alerts["p1"].arn
  protocol  = "https" # e.g. PagerDuty / Opsgenie Events API URL
  endpoint  = var.pagerduty_p1_webhook_url
}

resource "aws_sns_topic_subscription" "p1_manager" {
  topic_arn = aws_sns_topic.alerts["p1"].arn
  protocol  = "email" # or "sms" for direct manager paging
  endpoint  = var.manager_alert_email
}

# P2: On-call only
resource "aws_sns_topic_subscription" "p2_oncall" {
  topic_arn = aws_sns_topic.alerts["p2"].arn
  protocol  = "https"
  endpoint  = var.pagerduty_p2_webhook_url
}

# P3: Slack + Ticket
resource "aws_sns_topic_subscription" "p3_slack" {
  topic_arn = aws_sns_topic.alerts["p3"].arn
  protocol  = "https" # Slack / AWS Chatbot webhook
  endpoint  = var.slack_webhook_url
}

resource "aws_sns_topic_subscription" "p3_ticket" {
  topic_arn = aws_sns_topic.alerts["p3"].arn
  protocol  = "email" # Jira/ServiceNow intake email
  endpoint  = var.ticket_intake_email
}

# P4: Ticket only
resource "aws_sns_topic_subscription" "p4_ticket" {
  topic_arn = aws_sns_topic.alerts["p4"].arn
  protocol  = "email"
  endpoint  = var.ticket_intake_email
}