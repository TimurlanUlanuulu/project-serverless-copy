variable "aws_profile" {
  description = "AWS CLI profile to use"
  type        = string
  default     = "default"
}

variable "aws_region" {
  description = "AWS region where sll resources will be created"
  type    = string
  default = "us-east-1"
}

variable "project" {
  description = "Name used as prefix for naming AWS resources and organizing infra"
  type    = string
  default = "memoapp"
}

variable "env" {
  description = "Deployment env identifier used for resource isolation/separation"
  type    = string
  default = "dev"
}
