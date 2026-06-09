variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "environment" { type = string }
variable "vpn_gateway_id" { type = string }
variable "action_group_id" { type = string }
variable "tags" { type = map(string); default = {} }
