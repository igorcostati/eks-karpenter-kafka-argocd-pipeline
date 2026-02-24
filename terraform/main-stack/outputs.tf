output "internet_gateway_id" {
  value = aws_internet_gateway.this.id
}

output "nat_gateway_id" {
  value = aws_nat_gateway.this.id
}

output "public_subnets_arns" {
  value = aws_subnet.public[*].arn
}

output "private_subnets_ids" {
  value = aws_subnet.private[*].id
}

output "cloudfront_distribution_url" {
  description = "The domain name of the CloudFront distribution"
  value       = aws_cloudfront_distribution.s3_distribution.domain_name
}
