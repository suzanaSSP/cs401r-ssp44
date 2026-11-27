output "sns_topic_arns" {
  description = "SNS topic ARNs mapped by severity tier (p1–p4)"
  value       = { for tier, topic in aws_sns_topic.alerts : tier => topic.arn }
}

output "metric_alarm_names" {
  description = "Names of all CloudWatch metric alarms for the churn model and offer-generation agent"
  value = [
    aws_cloudwatch_metric_alarm.churn_5xx_p1.alarm_name,
    aws_cloudwatch_metric_alarm.offer_agent_bedrock_errors_p1.alarm_name,
    aws_cloudwatch_metric_alarm.churn_latency_p95_p2.alarm_name,
    aws_cloudwatch_metric_alarm.offer_tools_lambda_errors_p2.alarm_name,
    aws_cloudwatch_metric_alarm.churn_drift_psi_raw.alarm_name,
    aws_cloudwatch_metric_alarm.churn_alert_volume_p3.alarm_name,
    aws_cloudwatch_metric_alarm.churn_underpowered_window_p4.alarm_name,
    aws_cloudwatch_metric_alarm.retraining_window_active.alarm_name,
  ]
}

output "composite_alarm_name" {
  description = "Composite alarm name that suppresses P3 drift alerts during retraining or P1 outages"
  value       = aws_cloudwatch_composite_alarm.churn_drift_p3_suppressed.alarm_name
}

