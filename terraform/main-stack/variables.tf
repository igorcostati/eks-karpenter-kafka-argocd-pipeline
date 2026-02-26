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

variable "vpc" {
  type = object({
    name                     = string
    cidr_block               = string
    internet_gateway_name    = string
    public_route_table_name  = string
    private_route_table_name = string
    nat_gateway_name         = string
    public_subnets = list(object({
      name                    = string
      cidr_block              = string
      availability_zone       = string
      map_public_ip_on_launch = bool
    }))
    private_subnets = list(object({
      name                    = string
      cidr_block              = string
      availability_zone       = string
      map_public_ip_on_launch = bool
    }))
  })
  default = {
    name                     = "company-project-system-vpc"
    cidr_block               = "10.0.0.0/24"
    internet_gateway_name    = "company-project-system-igw"
    nat_gateway_name         = "company-project-system-nat-ngw"
    public_route_table_name  = "company-project-system-public-rt"
    private_route_table_name = "company-project-system-private-rt"
    public_subnets = [{
      name                    = "public-subnet-1"
      cidr_block              = "10.0.0.0/26"
      availability_zone       = "us-east-1a"
      map_public_ip_on_launch = true
      },
      {
        name                    = "public-subnet-2"
        cidr_block              = "10.0.0.64/26"
        availability_zone       = "us-east-1b"
        map_public_ip_on_launch = true
    }]
    private_subnets = [{
      name                    = "private-subnet-1"
      cidr_block              = "10.0.0.128/26"
      availability_zone       = "us-east-1a"
      map_public_ip_on_launch = false
      },
      {
        name                    = "private-subnet-2"
        cidr_block              = "10.0.0.192/26"
        availability_zone       = "us-east-1b"
        map_public_ip_on_launch = false
    }]
  }
}

variable "eks_cluster" {
  type = object({
    name                              = string
    version                           = string
    enabled_cluster_log_types         = list(string)
    access_config_authentication_mode = string
    iam_role_name                     = string
  })
  default = {
    name    = "company-project-system-eks-cluster"
    version = "1.35"
    enabled_cluster_log_types = [
      "api",
      "audit",
      "authenticator",
      "controllerManager",
      "scheduler"
    ]
    access_config_authentication_mode = "API_AND_CONFIG_MAP"
    iam_role_name                     = "company-project-system-eks-cluster-role"
  }
}


variable "eks_node_group" {
  type = object({
    name           = string
    version        = string
    capacity_type  = string
    instance_types = list(string)
    scaling_config = object({
      desired_size = number
      max_size     = number
      min_size     = number
    })
    iam_role_name = string
  })
  default = {
    name           = "company-project-system-eks-node-group"
    version        = "1.31"
    capacity_type  = "ON_DEMAND"
    instance_types = ["t3.medium"]
    scaling_config = {
      desired_size = 1
      max_size     = 1
      min_size     = 1
    }
    iam_role_name = "company-project-system-eks-node-group-role"
  }
}

variable "ecr_repository" {
  type = list(object({
    name                 = string
    image_tag_mutability = string
  }))
  default = [
    {
      name                 = "company-project-system/frontend"
      image_tag_mutability = "MUTABLE"
    },
    {
      name                 = "company-project-system/backend"
      image_tag_mutability = "MUTABLE"
    },
    {
      name                 = "company-project-system/producer"
      image_tag_mutability = "MUTABLE"
    },
    {
      name                 = "company-project-system/consumer"
      image_tag_mutability = "MUTABLE"
    }
  ]
}

variable "karpenter_controller" {
  type = object({
    iam_role_name   = string
    iam_policy_name = string
  })
  default = {
    iam_role_name   = "company-project-system-karpenter-controller-role"
    iam_policy_name = "company-project-system-karpenter-controller-policy"
  }
}

variable "enable_karpenter" {
  type        = bool
  description = "Enable Karpenter installation and CRDs after the EKS cluster is created."
  default     = false
}

variable "github_pipeline" {
  type = object({
    iam_role_name          = string
    iam_policy_name        = string
    assume_role_string_like = list(string)
  })
  default = {
    iam_role_name   = "company-project-system-github-pipeline-role"
    iam_policy_name = "company-project-system-github-pipeline-policy"
    assume_role_string_like = [
      "repo:igorcostati/company-project-system:ref:refs/heads/main",
      "repo:igorcostati/company-project-system:environment:prod"
    ]
  }
}