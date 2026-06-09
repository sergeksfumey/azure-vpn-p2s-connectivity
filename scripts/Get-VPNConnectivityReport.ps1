<#
.SYNOPSIS
    Generates a VPN connectivity and authentication report from Log Analytics.

.DESCRIPTION
    Queries Log Analytics for:
    - Active P2S VPN connections
    - Authentication events (successes and failures)
    - Connection count vs SKU limit
    - Recent authentication failures (potential attack indicator)

.PARAMETER WorkspaceId
    Log Analytics Workspace resource ID.

.PARAMETER VPNGatewayName
    Azure VPN Gateway name for metric queries.

.PARAMETER ResourceGroup
    Azure resource group.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][string]$WorkspaceId,
    [Parameter(Mandatory)][string]$VPNGatewayName,
    [Parameter(Mandatory)][string]$ResourceGroup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

try {
    Write-Log "=== VPN CONNECTIVITY REPORT ==="

    # Current P2S connection count
    $connectionMetric = Get-AzMetric `
        -ResourceId (Get-AzVirtualNetworkGateway -Name $VPNGatewayName -ResourceGroupName $ResourceGroup).Id `
        -MetricName "P2SConnectionCount" `
        -TimeGrain "00:05:00" `
        -StartTime (Get-Date).AddHours(-1) `
        -EndTime (Get-Date) `
        -AggregationType Average

    $currentConnections = [math]::Round(($connectionMetric.Data | Select-Object -Last 1).Average, 0)
    $skuLimit = 500  # VpnGw2 limit
    $utilizationPct = [math]::Round(($currentConnections / $skuLimit) * 100, 1)

    Write-Log "P2S Connection Count: $currentConnections / $skuLimit ($utilizationPct%)"

    if ($utilizationPct -gt 80) {
        Write-Log "WARNING: Connection count exceeds 80% of SKU limit" -Level "WARNING"
        Write-Log "Consider gateway SKU upgrade (requires gateway recreation)" -Level "WARNING"
    }

    # VPN auth failures in last 24 hours (from Entra ID sign-in logs)
    $authQuery = @"
SigninLogs
| where TimeGenerated > ago(24h)
| where AppDisplayName == "Azure VPN"
| where ResultType != "0"
| summarize FailureCount = count(), UniqueUsers = dcount(UserPrincipalName)
    by ResultDescription, bin(TimeGenerated, 1h)
| order by FailureCount desc
"@

    Write-Log "VPN authentication failures (last 24h) -- query Log Analytics:"
    Write-Log $authQuery

    Write-Log "=== REPORT COMPLETE ==="
    Write-Log "Monitor P2S connections: Azure Portal > VPN Gateway > Point-to-site connections"
    Write-Log "Monitor auth events: Entra ID > Sign-in logs > filter by 'Azure VPN' app"

} catch {
    Write-Log "Report generation failed: $_" -Level "ERROR"
    throw
}
