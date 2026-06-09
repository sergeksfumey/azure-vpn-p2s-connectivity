variable "resource_group_name" { type = string; default = "rg-vpn-p2s-prod" }
variable "location" { type = string; default = "westeurope" }
variable "tenant_id" { description = "Azure AD tenant ID"; type = string }
variable "flow_log_storage_account_name" { type = string }
variable "ops_email" { type = string }
variable "jumpbox_admin_username" { type = string }
variable "jumpbox_admin_password" { type = string; sensitive = true }
