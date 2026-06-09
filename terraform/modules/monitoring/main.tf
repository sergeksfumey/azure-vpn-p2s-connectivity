# =============================================================================
# Module: monitoring
# Description: Log Analytics Workspace + alert rules for VPN connectivity
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-vpn-hub-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 90
  tags                = var.tags
}

# Alert: VPN Gateway health degradation
resource "azurerm_monitor_metric_alert" "vpn_gateway_health" {
  name                = "alert-vpn-gateway-health-${var.environment}"
  resource_group_name = var.resource_group_name
  scopes              = [var.vpn_gateway_id]
  description         = "VPN Gateway average bandwidth dropped below threshold"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Network/virtualNetworkGateways"
    metric_name      = "AverageBandwidth"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 1000000  # 1 Mbps -- indicates degraded gateway
  }

  action {
    action_group_id = var.action_group_id
  }
}

# Alert: P2S connection count approaching SKU limit
resource "azurerm_monitor_metric_alert" "p2s_connections" {
  name                = "alert-p2s-connection-count-${var.environment}"
  resource_group_name = var.resource_group_name
  scopes              = [var.vpn_gateway_id]
  description         = "P2S connection count approaching VpnGw2 limit of 500"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Network/virtualNetworkGateways"
    metric_name      = "P2SConnectionCount"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 400  # Alert at 80% of VpnGw2 500-connection limit
  }

  action {
    action_group_id = var.action_group_id
  }
}

output "workspace_id" { value = azurerm_log_analytics_workspace.main.id }
output "workspace_guid" { value = azurerm_log_analytics_workspace.main.workspace_id }
