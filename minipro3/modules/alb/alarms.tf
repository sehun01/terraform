# 알림 받을 SNS 주제를 지정한 경우에만 경보를 생성합니다.
locals {
  alarms = {
    HealthyHostCount          = { stat = "Maximum", threshold = 1, comparison = "LessThanThreshold" }
    HTTPCode_Target_5XX_Count = { stat = "Sum", threshold = 1, comparison = "GreaterThanOrEqualToThreshold" }
    HTTPCode_ELB_5XX_Count    = { stat = "Sum", threshold = 1, comparison = "GreaterThanOrEqualToThreshold" }
  }
}

resource "aws_cloudwatch_metric_alarm" "web" {
  for_each            = var.alarm_topic_arn == null ? {} : local.alarms
  alarm_name          = "${var.project}-${each.key}"
  namespace           = "AWS/ApplicationELB"
  metric_name         = each.key
  statistic           = each.value.stat
  threshold           = each.value.threshold
  comparison_operator = each.value.comparison
  period              = 60
  evaluation_periods  = 2
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alarm_topic_arn]
  ok_actions          = [var.alarm_topic_arn]
  dimensions = merge(
    { LoadBalancer = aws_lb.this.arn_suffix },
    each.key == "HealthyHostCount" ? { TargetGroup = aws_lb_target_group.this.arn_suffix } : {}
  )
}
