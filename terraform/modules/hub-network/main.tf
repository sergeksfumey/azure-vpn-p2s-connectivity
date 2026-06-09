# =============================================================================
# Module: hub-network
# Description: Hub VNet with subnets, UDRs, VNet peering, NSGs
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

# Hub VNet
resource "azurerm_virtual_network" "hub" {
  name                = "vnet-hub-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.hub_address_space]
  tags                = var.tags
}

# GatewaySubnet -- minimum /27 required for VPN Gateway
resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.0.1.0/27"]
}

# AzureFirewallSubnet -- minimum /26 required
resource "azurerm_subnet" "firewall" {
  name                 = "AzureFirewallSubnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.0.2.0/26"]
}

# JumpboxSubnet
resource "azurerm_subnet" "jumpbox" {
  name                 = "JumpboxSubnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.0.3.0/28"]
}

# NSG -- Jumpbox subnet
# Allow inbound RDP/SSH from P2S client pool only
resource "azurerm_network_security_group" "jumpbox" {
  name                = "nsg-jumpbox-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location

  security_rule {
    name                       = "Allow-RDP-From-P2S"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = var.p2s_client_address_pool
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-SSH-From-P2S"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.p2s_client_address_pool
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Deny-All-Inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "jumpbox" {
  subnet_id                 = azurerm_subnet.jumpbox.id
  network_security_group_id = azurerm_network_security_group.jumpbox.id
}

# Workloads VNet (spoke)
resource "azurerm_virtual_network" "workloads" {
  name                = "vnet-workloads-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.workloads_address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "workloads" {
  name                 = "snet-workloads"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.workloads.name
  address_prefixes     = ["10.1.0.0/24"]
}

# NSG -- workload subnet
# Allow inbound RDP/SSH from Jumpbox subnet only
resource "azurerm_network_security_group" "workloads" {
  name                = "nsg-workloads-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location

  security_rule {
    name                       = "Allow-RDP-From-Jumpbox"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = "10.0.3.0/28"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-SSH-From-Jumpbox"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "10.0.3.0/28"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Deny-All-Inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "workloads" {
  subnet_id                 = azurerm_subnet.workloads.id
  network_security_group_id = azurerm_network_security_group.workloads.id
}

# VNet Peerings -- hub <-> workloads
resource "azurerm_virtual_network_peering" "hub_to_workloads" {
  name                      = "peer-hub-to-workloads"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.workloads.id
  allow_gateway_transit     = true
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "workloads_to_hub" {
  name                      = "peer-workloads-to-hub"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.workloads.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  use_remote_gateways       = true
  allow_forwarded_traffic   = true
}

# UDR -- force workload traffic through Azure Firewall
resource "azurerm_route_table" "workloads" {
  name                          = "rt-workloads-to-firewall"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  disable_bgp_route_propagation = true

  route {
    name                   = "default-to-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.firewall_private_ip
  }

  tags = var.tags
}

resource "azurerm_subnet_route_table_association" "workloads" {
  subnet_id      = azurerm_subnet.workloads.id
  route_table_id = azurerm_route_table.workloads.id
}

# NSG flow logs
resource "azurerm_network_watcher_flow_log" "jumpbox" {
  network_watcher_name = "NetworkWatcher_${var.location}"
  resource_group_name  = "NetworkWatcherRG"
  name                 = "flowlog-jumpbox-nsg"

  network_security_group_id = azurerm_network_security_group.jumpbox.id
  storage_account_id        = var.flow_log_storage_account_id
  enabled                   = true
  version                   = 2

  retention_policy {
    enabled = true
    days    = 30
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = var.log_analytics_workspace_guid
    workspace_region      = var.location
    workspace_resource_id = var.log_analytics_workspace_id
    interval_in_minutes   = 10
  }
}

output "hub_vnet_id" { value = azurerm_virtual_network.hub.id }
output "gateway_subnet_id" { value = azurerm_subnet.gateway.id }
output "firewall_subnet_id" { value = azurerm_subnet.firewall.id }
output "jumpbox_subnet_id" { value = azurerm_subnet.jumpbox.id }
output "workloads_subnet_id" { value = azurerm_subnet.workloads.id }
output "workloads_vnet_id" { value = azurerm_virtual_network.workloads.id }
