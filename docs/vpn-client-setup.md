# VPN Client Setup Guide

## Prerequisites

- Azure VPN Client installed (Microsoft Store or download from aka.ms/azvpnclient)
- VPN profile file: vpn-client-config.azurevpnconfig.xml (distributed by IT)
- Microsoft Authenticator app (or hardware token) configured for MFA

## Setup Steps

1. Open Azure VPN Client
2. Click + (bottom left) > Import
3. Select vpn-client-config.azurevpnconfig.xml
4. Profile appears as "Azure-P2S-VPN" (or configured name)
5. Click Connect
6. Browser opens for Azure AD authentication
7. Sign in with corporate credentials
8. MFA challenge appears -- approve in Authenticator app
9. Connection establishes -- VPN status shows Connected
10. Assigned IP shown: 172.16.0.x

## Verifying Connectivity

After connecting, verify access to private resources:

Test jumpbox connectivity:
  mstsc /v:10.0.3.4  (Windows RDP to jumpbox)

Test DNS resolution:
  nslookup vm-workload-01.internal.example.com

## Token Expiry Re-authentication

VPN session tokens expire after 1 hour.
When token expires:
- Active session disconnects
- Re-authentication prompt appears in Azure VPN Client
- Click Connect and complete MFA again

If working on long-running administrative tasks:
- Save work before the 1-hour mark
- Re-authentication takes approximately 30 seconds

## Troubleshooting

VPN fails to connect:
1. Check Azure AD credentials -- account locked?
2. Check MFA method -- Authenticator app registered?
3. Check Conditional Access: device compliant? Sign-in risk level?
4. Check VPN Client version -- update if out of date

VPN connects but cannot reach resources:
1. Verify assigned IP is in 172.16.0.0/24 range
2. Ping jumpbox: ping 10.0.3.4
3. If jumpbox unreachable: NSG rule issue -- contact IT
4. If jumpbox reachable but workloads not: connect to jumpbox first, then to workload

VPN disconnects frequently:
1. Token lifetime expiry (expected at 1 hour) -- re-authenticate
2. Network instability -- try switching from WiFi to wired
3. Corporate firewall blocking UDP 1194 -- profile uses TCP 443 by default (should work)
