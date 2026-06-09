# =============================================================================
# Module: jumpbox
# Description: Jumpbox VMs -- intermediate administrative access control point
# NOTE: Jumpbox is transitional -- plan Azure Bastion migration
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

resource "azurerm_network_interface" "jumpbox" {
  name                = "nic-jumpbox-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.jumpbox_subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.jumpbox_private_ip
    # No public IP -- accessible only from VPN client pool
  }

  tags = var.tags
}

resource "azurerm_windows_virtual_machine" "jumpbox" {
  name                = "vm-jumpbox-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  size                = var.vm_size
  admin_username      = var.admin_username
  admin_password      = var.admin_password

  network_interface_ids = [azurerm_network_interface.jumpbox.id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-g2"
    version   = "latest"
  }

  identity {
    type = "SystemAssigned"
  }

  # No public IP -- no open management ports
  # Administrative access only via P2S VPN
  tags = var.tags
}

# Azure Monitor Agent
resource "azurerm_virtual_machine_extension" "ama_jumpbox" {
  name                       = "AzureMonitorWindowsAgent"
  virtual_machine_id         = azurerm_windows_virtual_machine.jumpbox.id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorWindowsAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
}

output "jumpbox_vm_id" { value = azurerm_windows_virtual_machine.jumpbox.id }
output "jumpbox_private_ip" { value = azurerm_network_interface.jumpbox.private_ip_address }
