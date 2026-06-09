# Architecture Notes -- Azure VPN Gateway P2S Connectivity

## VPN Gateway Configuration Details

Gateway type: VPN (Route-based)
SKU: VpnGw2 (Generation2)
- 500 concurrent P2S connections
- 1 Gbps aggregate throughput
- Zone-redundant (zones 1, 2, 3)

Tunnel protocol: OpenVPN
- Required for Azure AD authentication
- Default: TCP 443 (maximum firewall compatibility)
- Optional: UDP 1194 (better performance, less compatible)

Client address pool: 172.16.0.0/24
- 254 available client IPs
- Must not overlap any VNet CIDR or on-premises network range
- Each connected client receives unique IP from this pool

Deployment time: 25-45 minutes
- Account for this in CI/CD pipeline timeout configuration
- Plan maintenance windows for gateway changes

## Azure AD Authentication Setup

Required steps (one-time):

1. Register Azure VPN Server app in Entra ID:
   - Enterprise Applications > New application > Azure VPN
   - Grant admin consent for the Azure VPN app
   - App ID: 41b23e61-6c1e-4545-b367-cd054e0ed4b4 (Microsoft constant)

2. Create Conditional Access policy:
   - Target: Azure VPN enterprise application
   - Grant: Require MFA
   - Sign-in risk: Block High
   - Named location exclusion: None (MFA required everywhere)

3. Configure VPN Gateway with AAD auth (via Terraform):
   aad_tenant   = "https://login.microsoftonline.com/<tenant-id>/"
   aad_audience = "41b23e61-6c1e-4545-b367-cd054e0ed4b4"
   aad_issuer   = "https://sts.windows.net/<tenant-id>/"

4. Download VPN client profile (see Configure-VPNClientProfile.ps1)

5. Distribute .azurevpnconfig.xml to users

## Token Lifetime Configuration

VPN session tokens expire after configured lifetime.
Recommended: 1 hour

Configure in Entra ID:
Token lifetime policies > VPN app > Access token lifetime: 1 hour

Trade-off:
- Shorter lifetime: smaller compromise window, more re-authentication friction
- Longer lifetime: less friction, larger compromise window
- 1 hour balances security and operational disruption for administrative sessions

## Split Tunnelling Routes

Split tunnelling: only Azure VNet traffic routes through VPN.
Routes advertised to VPN clients:
- 10.0.0.0/16 (vnet-hub)
- 10.1.0.0/16 (vnet-workloads)

All other traffic (internet, SaaS) routes directly from client device.

To switch to full tunnelling (routes ALL traffic through VPN):
  In vpn_client_configuration:
  route {
    address_prefixes = ["0.0.0.0/0"]
  }

Full tunnelling considerations:
- Azure Firewall must handle all remote user internet traffic (capacity planning)
- VPN Gateway bandwidth consumption increases significantly
- Latency for internet traffic increases (backhauled through Azure)

## Jumpbox Security Hardening Checklist

Each jumpbox VM requires:
- [ ] Windows Update configured and current
- [ ] Defender for Endpoint enrolled
- [ ] Local admin accounts disabled (Azure AD authentication only)
- [ ] RDP NLA enforced
- [ ] Jumpbox VM backed up to Recovery Services Vault
- [ ] Azure Monitor Agent installed (Terraform-managed)
- [ ] Session recording enabled if required by compliance policy
- [ ] Defined maintenance schedule for OS patching
- [ ] Jumpbox auto-shutdown configured for off-hours (cost + security)

Azure Bastion migration trigger:
- When Azure Bastion Standard SKU cost is approved
- When legacy administrative tooling is updated to support browser-based RDP
- When jumpbox patching operational overhead becomes unacceptable

## NSG Flow Log Queries

Connections from VPN client to jumpbox:
  AzureNetworkAnalytics_CL
  | where SubType_s == "FlowLog"
  | where SrcIP_s startswith "172.16.0."  // P2S client pool
  | where DestIP_s startswith "10.0.3."   // Jumpbox subnet
  | project TimeGenerated, SrcIP_s, DestIP_s, DestPort_d, FlowStatus_s
  | order by TimeGenerated desc

Denied connections (security investigation):
  AzureNetworkAnalytics_CL
  | where SubType_s == "FlowLog"
  | where FlowStatus_s == "D"
  | summarize DeniedCount = count() by SrcIP_s, DestIP_s, DestPort_d, bin(TimeGenerated, 1h)
  | order by DeniedCount desc
