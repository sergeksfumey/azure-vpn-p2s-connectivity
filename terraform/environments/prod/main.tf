# =============================================================================
# Environment: Production
# Description: Azure VPN Gateway P2S Connectivity Platform
# =============================================================================

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm"; version = "~> 3.80" }
  }
  backend "azurerm" {
    resource_group_name  = "rg-tfstate-prod"
    storage_account_name = "stgtfstateprod001"
    container_name       = "tfstate"
    key                  = "vpn-p2s/prod.tfstate"
  }
}

provider "azurerm" { features {} }

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_storage_account" "flow_logs" {
  name                     = var.flow_log_storage_account_name
  resource_group_name      = azurerm_resource_group.main.name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = local.tags
}

resource "azurerm_monitor_action_group" "main" {
  name                = "ag-vpn-ops-prod"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "vpnops"

  email_receiver {
    name          = "ops-team"
    email_address = var.ops_email
  }
}

module "monitoring" {
  source              = "../../modules/monitoring"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  environment         = "prod"
  vpn_gateway_id      = module.vpn_gateway.vpn_gateway_id
  action_group_id     = azurerm_monitor_action_group.main.id
  tags                = local.tags
}

module "azure_firewall" {
  source                     = "../../modules/azure-firewall"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  environment                = "prod"
  firewall_subnet_id         = module.hub_network.firewall_subnet_id
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

module "hub_network" {
  source                       = "../../modules/hub-network"
  resource_group_name          = azurerm_resource_group.main.name
  location                     = var.location
  environment                  = "prod"
  firewall_private_ip          = module.azure_firewall.firewall_private_ip
  flow_log_storage_account_id  = azurerm_storage_account.flow_logs.id
  log_analytics_workspace_id   = module.monitoring.workspace_id
  log_analytics_workspace_guid = module.monitoring.workspace_guid
  tags                         = local.tags

  depends_on = [module.azure_firewall]
}

module "vpn_gateway" {
  source                     = "../../modules/vpn-gateway"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  environment                = "prod"
  tenant_id                  = var.tenant_id
  gateway_subnet_id          = module.hub_network.gateway_subnet_id
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

module "jumpbox" {
  source              = "../../modules/jumpbox"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  environment         = "prod"
  jumpbox_subnet_id   = module.hub_network.jumpbox_subnet_id
  admin_username      = var.jumpbox_admin_username
  admin_password      = var.jumpbox_admin_password
  tags                = local.tags
}

locals {
  tags = {
    environment = "prod"
    project     = "vpn-p2s-connectivity"
    managed_by  = "terraform"
    owner       = "infrastructure-team"
  }
}
