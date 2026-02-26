variable "tags" {
  type = map(string)
  default = {
    Environment = "dev"
    Project     = "company-project-system"
  }
}

variable "assume_role" {
  type = object({
    region   = string
    role_arn = string
  })
  default = {
    region   = "us-east-1"
    role_arn = "arn:aws:iam::211125353609:role/devops-iac-aws-eks-karpenter-kafka-argocd-pipeline-role"
  }
}

variable "remote_backend" {
  type = object({
    s3_bucket_name              = string
    dynamodb_table_name         = string
    dynamodb_table_billing_mode = string
    dynamodb_table_hash_key     = string
    hash_key_atribute_name      = string
    hash_key_atribute_type      = string


  })
  default = {
    s3_bucket_name              = "company-project-system-remote-backend"
    dynamodb_table_name         = "company-project-system-remote-backend"
    dynamodb_table_billing_mode = "PAY_PER_REQUEST"
    dynamodb_table_hash_key     = "LockID"
    hash_key_atribute_name      = "LockID"
    hash_key_atribute_type      = "S"
  }

}