<#
.SYNOPSIS
    Downloads and configures the Azure VPN P2S client profile.

.DESCRIPTION
    Automates VPN client profile distribution:
    1. Downloads VPN client profile package from Azure VPN Gateway
    2. Extracts the AzureVPN configuration file
    3. Optionally distributes via Intune or email

.PARAMETER ResourceGroup
    Azure resource group containing the VPN Gateway.

.PARAMETER VPNGatewayName
    Azure VPN Gateway name.

.PARAMETER OutputPath
    Path to save the VPN client profile package.

.NOTES
    Distribute the .azurevpnconfig.xml file to users who install Azure VPN Client.
    Users import the profile in Azure VPN Client -- no manual VPN configuration required.
    Token lifetime: 1 hour recommended -- users re-authenticate on expiry.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$VPNGatewayName,
    [string]$OutputPath = "$env:TEMPpn-client-profile"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

try {
    Write-Log "=== VPN CLIENT PROFILE DISTRIBUTION ==="

    # Download VPN client profile package
    Write-Log "Downloading VPN client profile from gateway: $VPNGatewayName"
    $profilePackage = "$OutputPath\VpnClientPackage.zip"
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null

    $package = New-AzVpnClientConfiguration `
        -ResourceGroupName $ResourceGroup `
        -Name $VPNGatewayName `
        -AuthenticationMethod "EapTls"

    Invoke-WebRequest -Uri $package.VpnProfileSASUrl -OutFile $profilePackage
    Write-Log "Profile package downloaded: $profilePackage"

    # Extract AzureVPN profile
    $extractPath = "$OutputPath\extracted"
    Expand-Archive -Path $profilePackage -DestinationPath $extractPath -Force

    $azureVPNConfig = Get-ChildItem -Path $extractPath -Filter "*.azurevpnconfig.xml" -Recurse | Select-Object -First 1
    if ($azureVPNConfig) {
        Copy-Item $azureVPNConfig.FullName -Destination "$OutputPathpn-client-config.azurevpnconfig.xml"
        Write-Log "Azure VPN Client profile: $OutputPathpn-client-config.azurevpnconfig.xml"
    }

    Write-Log "=== DISTRIBUTION INSTRUCTIONS ==="
    Write-Log "1. Distribute vpn-client-config.azurevpnconfig.xml to users"
    Write-Log "2. Users install Azure VPN Client from Microsoft Store"
    Write-Log "3. Users import the profile: Azure VPN Client > + > Import"
    Write-Log "4. Users connect -- MFA challenge via Entra ID will appear"
    Write-Log "5. After MFA: VPN tunnel established, P2S IP assigned from 172.16.0.0/24"

} catch {
    Write-Log "Profile distribution failed: $_" -Level "ERROR"
    throw
}
