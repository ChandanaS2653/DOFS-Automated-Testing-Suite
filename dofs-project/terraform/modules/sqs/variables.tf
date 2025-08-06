variable "project_name" {
  description = "Name of the project"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "visibility_timeout_seconds" {
  description = "SQS visibility timeout"
  type        = number
  default     = 300
}

variable "max_receive_count" {
  description = "Maximum number of receives before moving to DLQ"
  type        = number
  default     = 3
}

variable "failed_orders_table_name" {
  description = "DynamoDB failed orders table name"
  type        = string
}

variable "alert_email" {
  description = "Email address for DLQ alarms"
  type        = string
}

variable "dlq_alarm_threshold" {
  description = "Threshold for triggering DLQ alarms"
  type        = number
}
