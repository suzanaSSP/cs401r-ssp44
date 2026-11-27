# monitoring/alerts/suppression.tf

# Signal alarm representing an active scheduled retraining / maintenance window
resource "aws_cloudwatch_metric_alarm" "retraining_window_active" {
  alarm_name          = "northstar-retraining-window-active"
  alarm_description   = "Active during scheduled northstar-pipeline retraining window (suppresses P3 drift storms)"
  namespace           = "NorthStar/Monitoring"
  metric_name         = "RetrainingInProgress"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}

# Composite alarm: fires P3 only when drift occurs AND no retraining window / P1 outage is suppressing it
resource "aws_cloudwatch_composite_alarm" "churn_drift_p3_suppressed" {
  alarm_name        = "northstar-churn-drift-psi-p3"
  alarm_description = "[P3] PSI > 0.2 on days_since_last_purchase (suppressed during retraining or P1 outage)"

  alarm_rule = "ALARM(\"${aws_cloudwatch_metric_alarm.churn_drift_psi_raw.alarm_name}\") AND NOT ALARM(\"${aws_cloudwatch_metric_alarm.retraining_window_active.alarm_name}\")"

  actions_suppressor {
    alarm            = aws_cloudwatch_metric_alarm.churn_5xx_p1.arn
    extension_period = 300 # keep suppressed 5 min after P1 clears
    wait_period      = 60  # wait 60s for suppressor to evaluate first
  }

  alarm_actions = [aws_sns_topic.alerts["p3"].arn]
  ok_actions    = [aws_sns_topic.alerts["p3"].arn]
}