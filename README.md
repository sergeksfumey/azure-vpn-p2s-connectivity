# Hybrid Cloud Connectivity with Azure VPN Gateway P2S

[![Case Study](https://img.shields.io/badge/Live%20Case%20Study-sergeksfumey.com-0A66C2?style=flat&logo=google-chrome&logoColor=white)](https://sergeksfumey.com/projects/hybrid-cloud-with-azurevpn)
[![Architecture](https://img.shields.io/badge/Architecture-P2S%20VPN%20Hub--Spoke-7B2D8B?style=flat)]()
[![Auth](https://img.shields.io/badge/Auth-Azure%20AD%20%2B%20MFA-blue?style=flat)]()
[![Protocol](https://img.shields.io/badge/Protocol-OpenVPN-green?style=flat)]()

> **Design Study** -- Independent architecture exercise for hybrid cloud environments. Not associated with a production deployment.

Secure Point-to-Site VPN connectivity platform -- Azure VPN Gateway VpnGw2 with Azure AD authentication and MFA enforcement, OpenVPN tunnel protocol, hub-spoke network segmentation, Azure Firewall traffic inspection, jumpbox-controlled private workload access, and Terraform IaC automation.

---

## Architecture Diagram

```mermaid
flowchart TD
    subgraph Client["Remote Client"]
        User["Administrator / Developer\nAzure VPN Client\nWindows / macOS / Linux"]
    end

    subgraph AuthFlow["Authentication Flow"]
        EntraID["Microsoft Entra ID\nAzure AD authentication\nConditional Access + MFA"]
    end

    subgraph Hub["Hub VNet (10.0.0.0/16)"]
        VPNGateway["Azure VPN Gateway\nVpnGw2 -- 500 P2S connections\nOpenVPN -- Azure AD auth\nClient pool: 172.16.0.0/24"]
        Firewall["Azure Firewall\nAll hub-to-spoke traffic\nApplication + network rules"]
        Jumpbox["Jumpbox VMs\nJumpboxSubnet: 10.0.3.0/28\nNo public IP\nAccess from P2S pool only"]
    end

    subgraph Workloads["Workloads Spoke VNet (10.1.0.0/16)"]
        WinServers["Windows Server 2022 VMs\nNo public IP\nRDP from Jumpbox only"]
        RHELVMs["RHEL VMs\nNo public IP\nSSH from Jumpbox only"]
    end

    subgraph Monitoring["Observability"]
        LA["Log Analytics\nVPN tunnel events\nNSG flow logs\nFirewall logs"]
    end

    User -->|OpenVPN TCP 443| VPNGateway
    User <-->|MFA challenge| EntraID
    EntraID -->|Token validated| VPNGateway
    VPNGateway -->|P2S client IP assigned| Jumpbox
    Jumpbox -->|RDP 3389 from Jumpbox subnet| WinServers
    Jumpbox -->|SSH 22 from Jumpbox subnet| RHELVMs
    VPNGateway --> Firewall
    Firewall --> Workloads
    Hub --> LA
    Workloads --> LA
```

---

## P2S VPN Protocol Selection

| Protocol | MFA Support | Platform | Port | Selected |
|---|---|---|---|---|
| OpenVPN | Azure AD + MFA | Windows, macOS, Linux, iOS, Android | TCP 443 / UDP 1194 | YES |
| IKEv2 | Certificate only | Windows, macOS, iOS | UDP 500/4500 | No |
| SSTP | Certificate only | Windows only | TCP 443 | No |

OpenVPN is the only protocol supporting Azure AD authentication with MFA -- the required choice for Zero Trust-aligned P2S connectivity.

---

## VPN Gateway SKU Selection

| SKU | Max P2S | Throughput | Use Case |
|---|---|---|---|
| VpnGw1 | 250 | 650 Mbps | Small teams |
| VpnGw2 | 500 | 1 Gbps | Mid-sized teams (selected) |
| VpnGw3 | 1000 | 1.25 Gbps | Large enterprise |

VpnGw2 selected: 500 concurrent P2S connections, 1 Gbps. SKU upgrades require gateway recreation -- validate against max expected concurrent connections before deployment.

---

## Network Address Design

| VNet / Range | CIDR | Purpose |
|---|---|---|
| vnet-hub | 10.0.0.0/16 | Hub -- shared services |
| GatewaySubnet | 10.0.1.0/27 | VPN Gateway (minimum /27) |
| AzureFirewallSubnet | 10.0.2.0/26 | Azure Firewall (minimum /26) |
| JumpboxSubnet | 10.0.3.0/28 | Jumpbox VMs |
| vnet-workloads | 10.1.0.0/16 | Workload VMs |
| P2S client pool | 172.16.0.0/24 | VPN client addresses (254 IPs) |

---

## Authentication Flow

1. User opens Azure VPN Client
2. Client initiates OpenVPN connection to VPN Gateway
3. Gateway redirects to Microsoft Entra ID
4. User authenticates with Entra ID credentials
5. Conditional Access evaluates: MFA required, sign-in risk, device compliance
6. MFA challenge (Authenticator app / SMS / hardware token)
7. MFA satisfied -- Entra ID issues token
8. Gateway validates token -- OpenVPN tunnel established
9. User receives P2S client IP from 172.16.0.0/24
10. User can reach private workloads through VPN tunnel

---

## Jumpbox Access Model
Remote Administrator
--> Azure AD-authenticated OpenVPN P2S tunnel
--> VPN Gateway (hub) -- assigned 172.16.0.x
--> Jumpbox VM (JumpboxSubnet 10.0.3.0/28)
NSG: allow inbound RDP/SSH from 172.16.0.0/24 only
--> Workload VMs (vnet-workloads)
NSG: allow inbound RDP/SSH from JumpboxSubnet only

Workload VMs are unreachable directly from VPN client IPs -- must transit through jumpbox.

Jumpbox vs Azure Bastion:
- Jumpbox (current): higher operational overhead (patching, hardening, availability) but lower cost, supports legacy tooling
- Azure Bastion (planned): PaaS, no VM management, browser-based RDP/SSH, Standard SKU required
- Migration to Bastion is the planned future evolution -- jumpbox is transitional

---

## Split Tunnelling Decision

Selected: Azure-bound traffic only through VPN tunnel

| Approach | Benefit | Trade-off |
|---|---|---|
| Split tunnelling (selected) | Lower latency, lower gateway bandwidth | Internet traffic not governed by Azure Firewall |
| Full tunnelling | All traffic inspected via Firewall | Higher latency, higher gateway bandwidth |

Full tunnelling justified only when regulatory requirements mandate internet traffic inspection for remote workers. If required: Azure Firewall FQDN-based filtering + capacity planning for all remote user internet traffic.

---

## Conditional Access Policy for VPN

| Condition | Configuration | Purpose |
|---|---|---|
| Target app | Azure VPN enterprise app | Scope to VPN auth only |
| MFA requirement | Always required | No exemption for VPN |
| Sign-in risk | Block High | Prevent compromised credential access |
| Device compliance | Optional | Additional assurance for managed devices |
| Location | No trusted location exclusion | MFA required regardless of network |

---

## Design Decisions

### ADR-001 -- P2S over S2S VPN
**Decision:** Point-to-Site VPN for remote user connectivity
**Rationale:** S2S requires on-premises VPN appliance -- not viable for cloud-native teams or distributed users. P2S enables individual user connectivity without on-premises infrastructure dependency.
**Trade-off:** Per-user connection management vs site-level gateway. Appropriate for distributed operations teams.

### ADR-002 -- Azure AD Auth over Certificate-Based P2S
**Decision:** Azure AD authentication with Conditional Access MFA
**Rationale:** Certificate-based P2S cannot enforce MFA through Conditional Access. Certificate compromise provides VPN access with no additional factor. Azure AD is the only P2S model supporting Zero Trust identity-first principles.
**Trade-off:** Azure AD auth requires OpenVPN protocol only. Acceptable -- OpenVPN provides broader platform support than IKEv2/SSTP.

### ADR-003 -- OpenVPN TCP 443
**Decision:** OpenVPN over TCP 443 (default Azure VPN Client config)
**Rationale:** TCP 443 universally permitted through corporate firewalls and proxies. Maximum compatibility for distributed users behind varying network restrictions.
**Trade-off:** UDP 1194 provides better performance (lower latency, higher throughput). Consider UDP for environments with reliable connectivity and no restrictive outbound firewalls.

### ADR-004 -- Split Tunnelling
**Decision:** Azure VNet traffic through VPN, internet direct from client
**Rationale:** Access requirement is Azure workload connectivity. Full tunnelling introduces significant latency and gateway bandwidth overhead not justified by the access use case.
**Trade-off:** Internet traffic not governed by Azure Firewall. Mitigate with Defender for Endpoint web content filtering if internet traffic governance is required.

### ADR-005 -- Hub-Spoke with Azure Firewall
**Decision:** Hub-spoke with all inter-layer traffic through Azure Firewall
**Rationale:** Flat VNet places VPN gateway and workloads on same network layer -- lateral movement risk if any component compromised. Hub-spoke isolates layers and routes all VPN-to-workload traffic through centralised firewall inspection.
**Trade-off:** Firewall throughput bottleneck. VpnGw2 at 1 Gbps -- validate against expected aggregate VPN client bandwidth.

### ADR-006 -- Jumpbox (Transitional)
**Decision:** Jumpbox VMs as interim administrative access model
**Rationale:** Azure Bastion Standard SKU not yet approved. Jumpbox provides equivalent security isolation at higher operational cost.
**Trade-off:** Ongoing VM patching, hardening, availability management. Set defined timeline for Bastion migration.

---

## Technologies

| Category | Technologies |
|---|---|
| Hybrid Connectivity | Azure VPN Gateway (P2S, VpnGw2, OpenVPN) |
| VPN Authentication | Microsoft Entra ID + Conditional Access + MFA |
| VPN Client | Azure VPN Client |
| Hub Network | Azure VNet + Hub-Spoke + VNet Peering + UDRs |
| Network Security | Azure Firewall + NSGs |
| Administrative Access | Jumpbox VMs (Windows Server 2022, RHEL) |
| Infrastructure as Code | Terraform |
| CI/CD | Azure DevOps YAML Pipelines + Approval Gates |
| Monitoring | Azure Monitor + Log Analytics |
| Governance | Azure RBAC + Azure Policy |

---

## Repository Structure
```
azure-vpn-p2s-connectivity/
├── terraform/
│   ├── modules/
│   │   ├── vpn-gateway/
│   │   ├── hub-network/
│   │   ├── azure-firewall/
│   │   ├── jumpbox/
│   │   └── monitoring/
│   └── environments/
│       └── prod/
├── scripts/
│   ├── Configure-VPNClientProfile.ps1
│   └── Get-VPNConnectivityReport.ps1
├── kql/
│   ├── vpn-connection-events.kql
│   └── vpn-auth-failures.kql
├── docs/
│   ├── architecture.md
│   ├── vpn-client-setup.md
│   └── conditional-access-config.md
└── pipelines/
    └── azure-pipelines.yml
```
---

## Future Evolution

- Azure Bastion migration replacing jumpbox VMs (PaaS, no VM management)
- ExpressRoute for enterprise-grade dedicated hybrid connectivity
- Entra Private Access (ZTNA) for per-application access replacing full VPN tunnel
- Conditional Access device compliance enforcement for VPN sessions
- Active-active VPN Gateway for geographic resilience
- Azure Network Watcher for VPN tunnel diagnostics automation

---

*Part of the [sergeksfumey](https://github.com/sergeksfumey) infrastructure architecture portfolio · [sergeksfumey.com](https://sergeksfumey.com)*
