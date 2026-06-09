variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "environment" { type = string }
variable "gateway_subnet_id" { type = string }
variable "tenant_id" { type = string; description = "Azure AD tenant ID for AAD authentication" }
variable "gateway_sku" { type = string; default = "VpnGw2" }
variable "p2s_client_address_pool" { type = string; default = "172.16.0.0/24" }
variable "active_active" { type = bool; default = false }
variable "log_analytics_workspace_id" { type = string }
variable "tags" { type = map(string); default = {} }
