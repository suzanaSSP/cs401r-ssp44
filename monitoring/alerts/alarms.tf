# monitoring/alerts/alarms.tf

# --- P1: Wake on-call + page manager ---
resource "aws_cloudwatch_metric_alarm" "churn_5xx_p1" {
  alarm_name          = "northstar-churn-5xx-p1"
  alarm_description   = "[P1] SageMaker endpoint northstar-churn-prod returning 5XX errors (Availability SLO risk)"
  namespace           = "AWS/SageMaker"
  metric_name         = "Invocation5XXErrors"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    EndpointName = var.endpoint_name
    VariantName  = "champion"
  }

  alarm_actions = [aws_sns_topic.alerts["p1"].arn]
  ok_actions    = [aws_sns_topic.alerts["p1"].arn]
}

resource "aws_cloudwatch_metric_alarm" "offer_agent_bedrock_errors_p1" {
  alarm_name          = "northstar-offer-agent-bedrock-errors-p1"
  alarm_description   = "[P1] Bedrock LLM server errors impacting offer generation / customer service agent"
  namespace           = "AWS/Bedrock"
  metric_name         = "InvocationServerErrors"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 3
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ModelId = var.bedrock_model_id # e.g. "us.anthropic.claude-haiku-4-5-20251001-v1:0"
  }

  alarm_actions = [aws_sns_topic.alerts["p1"].arn]
  ok_actions    = [aws_sns_topic.alerts["p1"].arn]
}

# --- P2: Page on-call ---
resource "aws_cloudwatch_metric_alarm" "churn_latency_p95_p2" {
  alarm_name          = "northstar-churn-latency-p95-p2"
  alarm_description   = "[P2] Churn endpoint p95 ModelLatency > 20 ms (20,000 us) SLO breach"
  namespace           = "AWS/SageMaker"
  metric_name         = "ModelLatency"
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 3
  threshold           = 20000
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    EndpointName = var.endpoint_name
    VariantName  = "champion"
  }

  alarm_actions = [aws_sns_topic.alerts["p2"].arn]
}

resource "aws_cloudwatch_metric_alarm" "offer_tools_lambda_errors_p2" {
  alarm_name          = "northstar-offer-tools-lambda-errors-p2"
  alarm_description   = "[P2] Offer/loyalty tool Lambda (northstar-tools) execution errors"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 3
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = var.offer_tools_lambda_name # e.g. "northstar-tools"
  }

  alarm_actions = [aws_sns_topic.alerts["p2"].arn]
}

# --- P3: Slack + ticket (raw drift alarm has no direct actions; routed via suppression.tf) ---
resource "aws_cloudwatch_metric_alarm" "churn_drift_psi_raw" {
  alarm_name          = "northstar-churn-drift-psi-raw"
  alarm_description   = "Raw PSI > 0.2 on days_since_last_purchase (evaluated by composite suppression rule)"
  namespace           = "NorthStar/Monitoring"
  metric_name         = "FeatureDrift_PSI"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0.2
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    EndpointName = var.endpoint_name
    Feature      = "days_since_last_purchase"
  }
}

resource "aws_cloudwatch_metric_alarm" "churn_alert_volume_p3" {
  alarm_name          = "northstar-churn-alert-volume-p3"
  alarm_description   = "[P3] Unusual spike in high-risk churn predictions (score >= 0.5)"
  namespace           = "NorthStar/Monitoring"
  metric_name         = "ChurnAlertVolume"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 2
  threshold           = var.churn_alert_volume_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    EndpointName = var.endpoint_name
  }

  alarm_actions = [aws_sns_topic.alerts["p3"].arn]
}

# --- P4: Ticket only ---
resource "aws_cloudwatch_metric_alarm" "churn_underpowered_window_p4" {
  alarm_name          = "northstar-churn-underpowered-window-p4"
  alarm_description   = "[P4] Evidently capture window < 500 distinct records; drift results untrustworthy"
  namespace           = "NorthStar/Monitoring"
  metric_name         = "CapturedRecords"
  statistic           = "Minimum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 500
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    EndpointName = var.endpoint_name
  }

  alarm_actions = [aws_sns_topic.alerts["p4"].arn]
}