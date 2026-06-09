variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "environment" { type = string }
variable "jumpbox_subnet_id" { type = string }
variable "jumpbox_private_ip" { type = string; default = "10.0.3.4" }
variable "vm_size" { type = string; default = "Standard_B2s" }
variable "admin_username" { type = string }
variable "admin_password" { type = string; sensitive = true }
variable "tags" { type = map(string); default = {} }
