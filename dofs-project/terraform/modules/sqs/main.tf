resource "aws_sqs_queue" "order_dlq" {
  name = "${var.project_name}-dlq-${var.environment}"
}

resource "aws_sqs_queue" "order_queue" {
  name                       = "${var.project_name}-queue-${var.environment}"
  visibility_timeout_seconds = var.visibility_timeout_seconds

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.order_dlq.arn
    maxReceiveCount     = var.max_receive_count
  })
}

resource "aws_dynamodb_table" "failed_orders" {
  name         = var.failed_orders_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }
}

resource "aws_iam_role" "dlq_lambda_role" {
  name = "${var.project_name}-dlq-lambda-role-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action    = "sts:AssumeRole",
      Effect    = "Allow",
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "dlq_lambda_policy" {
  name = "${var.project_name}-dlq-lambda-policy-${var.environment}"
  role = aws_iam_role.dlq_lambda_role.id
  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ],
        Effect   = "Allow",
        Resource = "*"
      },
      {
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ],
        Effect   = "Allow",
        Resource = aws_sqs_queue.order_dlq.arn
      },
      {
        Action = "dynamodb:PutItem",
        Effect = "Allow",
        Resource = aws_dynamodb_table.failed_orders.arn
      }
    ]
  })
}

resource "aws_lambda_function" "dlq_processor" {
  function_name = "${var.project_name}-dlq-processor-${var.environment}"
  handler       = "dlq_processor.lambda_handler"
  runtime       = "python3.9"
  role          = aws_iam_role.dlq_lambda_role.arn
  timeout       = 60

  filename         = "${path.module}/dlq_processor.zip"
  source_code_hash = filebase64sha256("${path.module}/dlq_processor.zip")

  environment {
    variables = {
      FAILED_ORDERS_TABLE_NAME = var.failed_orders_table_name
      ENVIRONMENT              = var.environment
    }
  }
}

resource "aws_lambda_event_source_mapping" "dlq_event_source" {
  event_source_arn = aws_sqs_queue.order_dlq.arn
  function_name    = aws_lambda_function.dlq_processor.arn
  batch_size       = 10
  enabled          = true
}

resource "aws_sns_topic" "dlq_alerts" {
  name = "${var.project_name}-dlq-alerts-${var.environment}"
}

resource "aws_sns_topic_subscription" "email_alert" {
  topic_arn = aws_sns_topic.dlq_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "dlq_alarm" {
  alarm_name          = "${var.project_name}-dlq-alarm-${var.environment}"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = var.dlq_alarm_threshold
  alarm_description   = "Alarm when DLQ queue length exceeds threshold"
  dimensions = {
    QueueName = aws_sqs_queue.order_dlq.name
  }

  alarm_actions = [aws_sns_topic.dlq_alerts.arn]
}
