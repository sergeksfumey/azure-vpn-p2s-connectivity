variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "environment" { type = string }
variable "hub_address_space" { type = string; default = "10.0.0.0/16" }
variable "workloads_address_space" { type = string; default = "10.1.0.0/16" }
variable "p2s_client_address_pool" { type = string; default = "172.16.0.0/24" }
variable "firewall_private_ip" { type = string; description = "Azure Firewall private IP for UDR next hop" }
variable "flow_log_storage_account_id" { type = string }
variable "log_analytics_workspace_id" { type = string }
variable "log_analytics_workspace_guid" { type = string }
variable "tags" { type = map(string); default = {} }
