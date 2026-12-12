output "bucket_name" {
  value = aws_s3_bucket.state.id
}

output "bucket_url" {
  value = "s3://${aws_s3_bucket.state.id}"
}

output "table_name" {
  value = aws_dynamodb_table.locks.name
}
