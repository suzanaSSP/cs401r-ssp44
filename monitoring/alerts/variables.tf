variable "project" {
  description = "Project name, used in default resource tags"
  type        = string
  default     = "northstar"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region for CloudWatch alarms and SNS topics"
  type        = string
  default     = "us-east-1"
}

variable "endpoint_name" {
  description = "SageMaker endpoint name for churn predictions"
  type        = string
  default     = "northstar-churn-prod"
}

variable "bedrock_model_id" {
  description = "Bedrock model ID used by the offer generation / customer service agent"
  type        = string
  default     = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
}

variable "offer_tools_lambda_name" {
  description = "Lambda function name backing AgentCore offer and loyalty tools"
  type        = string
  default     = "northstar-tools"
}

variable "churn_alert_volume_threshold" {
  description = "Threshold for ChurnAlertVolume (high-risk predictions >= 0.5) before triggering P3 alert"
  type        = number
  default     = 500
}

variable "pagerduty_p1_webhook_url" {
  description = "HTTPS webhook endpoint for P1 on-call paging (override in terraform.tfvars)"
  type        = string
  default     = "https://events.pagerduty.com/integration/placeholder-p1/enqueue"
}

variable "pagerduty_p2_webhook_url" {
  description = "HTTPS webhook endpoint for P2 on-call paging (override in terraform.tfvars)"
  type        = string
  default     = "https://events.pagerduty.com/integration/placeholder-p2/enqueue"
}

variable "manager_alert_email" {
  description = "Engineering manager email for P1 escalations (override in terraform.tfvars)"
  type        = string
  default     = "oncall-manager@northstar.example.com"
}

variable "slack_webhook_url" {
  description = "HTTPS webhook endpoint for P3 Slack notifications (override in terraform.tfvars)"
  type        = string
  default     = "https://hooks.slack.com/services/placeholder/p3/alerts"
}

variable "ticket_intake_email" {
  description = "Ticketing system intake email for P3/P4 alerts (override in terraform.tfvars)"
  type        = string
  default     = "ml-ops-tickets@northstar.example.com"
}
