# =============================================================================
# Module: azure-firewall
# Description: Azure Firewall with policy for hub-to-workload traffic inspection
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

resource "azurerm_public_ip" "firewall" {
  name                = "pip-firewall-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

resource "azurerm_firewall_policy" "main" {
  name                = "afwp-hub-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_firewall_policy_rule_collection_group" "main" {
  name               = "rcg-hub"
  firewall_policy_id = azurerm_firewall_policy.main.id
  priority           = 100

  # Application rules -- outbound internet from workload VMs
  application_rule_collection {
    name     = "arc-workload-outbound"
    priority = 100
    action   = "Allow"

    rule {
      name = "Allow-Windows-Update"
      protocols { type = "Https"; port = 443 }
      source_addresses  = ["10.1.0.0/16"]
      destination_fqdns = ["*.update.microsoft.com", "*.windowsupdate.com", "*.microsoft.com"]
    }

    rule {
      name = "Allow-Azure-Services"
      protocols { type = "Https"; port = 443 }
      source_addresses  = ["10.1.0.0/16"]
      destination_fqdns = ["*.azure.com", "*.azure.net", "*.microsoftonline.com"]
    }

    rule {
      name = "Allow-RHEL-Updates"
      protocols { type = "Https"; port = 443 }
      source_addresses  = ["10.1.0.0/16"]
      destination_fqdns = ["*.redhat.com", "*.fedoraproject.org"]
    }
  }

  # Network rules -- VPN client to workload access
  network_rule_collection {
    name     = "nrc-vpn-to-workloads"
    priority = 200
    action   = "Allow"

    rule {
      name                  = "Allow-Jumpbox-To-Workloads-RDP"
      protocols             = ["TCP"]
      source_addresses      = ["10.0.3.0/28"]
      destination_addresses = ["10.1.0.0/16"]
      destination_ports     = ["3389"]
    }

    rule {
      name                  = "Allow-Jumpbox-To-Workloads-SSH"
      protocols             = ["TCP"]
      source_addresses      = ["10.0.3.0/28"]
      destination_addresses = ["10.1.0.0/16"]
      destination_ports     = ["22"]
    }
  }
}

resource "azurerm_firewall" "main" {
  name                = "afw-hub-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.main.id
  zones               = ["1", "2", "3"]

  ip_configuration {
    name                 = "pip-config"
    subnet_id            = var.firewall_subnet_id
    public_ip_address_id = azurerm_public_ip.firewall.id
  }

  tags = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  name                       = "diag-firewall"
  target_resource_id         = azurerm_firewall.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "AzureFirewallApplicationRule" }
  enabled_log { category = "AzureFirewallNetworkRule" }
  enabled_log { category = "AzureFirewallDnsProxy" }
}

output "firewall_id" { value = azurerm_firewall.main.id }
output "firewall_private_ip" { value = azurerm_firewall.main.ip_configuration[0].private_ip_address }
