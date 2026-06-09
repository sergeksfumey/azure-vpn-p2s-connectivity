# =============================================================================
# Module: vpn-gateway
# Description: Azure VPN Gateway P2S with Azure AD authentication (OpenVPN)
# NOTE: VPN Gateway deployment takes 25-45 minutes -- account for this in
#       pipeline timeout configuration.
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

resource "azurerm_public_ip" "vpn_gw" {
  name                = "pip-vpn-gateway-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

# Second public IP for active-active configuration (future evolution)
resource "azurerm_public_ip" "vpn_gw_aa" {
  count               = var.active_active ? 1 : 0
  name                = "pip-vpn-gateway-aa-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

resource "azurerm_virtual_network_gateway" "vpn" {
  name                = "vpn-gateway-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location

  type     = "Vpn"
  vpn_type = "RouteBased"

  # VpnGw2: 500 concurrent P2S connections, 1 Gbps aggregate
  # SKU upgrade requires gateway recreation -- validate before deployment
  sku        = var.gateway_sku
  generation = "Generation2"

  active_active = var.active_active
  enable_bgp    = false

  ip_configuration {
    name                          = "ipconfig1"
    public_ip_address_id          = azurerm_public_ip.vpn_gw.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = var.gateway_subnet_id
  }

  dynamic "ip_configuration" {
    for_each = var.active_active ? [1] : []
    content {
      name                          = "ipconfig2"
      public_ip_address_id          = azurerm_public_ip.vpn_gw_aa[0].id
      private_ip_address_allocation = "Dynamic"
      subnet_id                     = var.gateway_subnet_id
    }
  }

  vpn_client_configuration {
    # P2S client address pool -- must not overlap any VNet or on-premises CIDR
    address_space = [var.p2s_client_address_pool]

    # OpenVPN is the ONLY protocol supporting Azure AD authentication
    # IKEv2 and SSTP support certificate-based auth only
    vpn_client_protocols = ["OpenVPN"]
    vpn_auth_types       = ["AAD"]

    # Azure AD authentication configuration
    # aad_audience: Azure VPN enterprise application ID (constant)
    aad_tenant   = "https://login.microsoftonline.com/${var.tenant_id}/"
    aad_audience = "41b23e61-6c1e-4545-b367-cd054e0ed4b4"
    aad_issuer   = "https://sts.windows.net/${var.tenant_id}/"
  }

  tags = var.tags

  # VPN Gateway takes 25-45 minutes to deploy
  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }
}

resource "azurerm_monitor_diagnostic_setting" "vpn_gw" {
  name                       = "diag-vpn-gateway"
  target_resource_id         = azurerm_virtual_network_gateway.vpn.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "GatewayDiagnosticLog" }
  enabled_log { category = "TunnelDiagnosticLog" }
  enabled_log { category = "RouteDiagnosticLog" }
  enabled_log { category = "IKEDiagnosticLog" }
  enabled_log { category = "P2SDiagnosticLog" }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

output "vpn_gateway_id" {
  value = azurerm_virtual_network_gateway.vpn.id
}

output "vpn_gateway_public_ip" {
  value = azurerm_public_ip.vpn_gw.ip_address
}

output "p2s_client_address_pool" {
  value = var.p2s_client_address_pool
}
