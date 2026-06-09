# Conditional Access Configuration for P2S VPN

## Required Entra ID Configuration

Step 1: Grant admin consent for Azure VPN app
  Azure portal > Entra ID > Enterprise Applications
  Search: "Azure VPN"
  Permissions > Grant admin consent

Step 2: Create Conditional Access policy

Policy name: CA-VPN-001 - Require MFA for Azure VPN

Assignments:
  Users: All users (or VPN-Users security group)
  Target resources: Azure VPN (by app ID)

Conditions:
  Sign-in risk: Block High (high risk sign-ins blocked)
  Device platforms: Any
  Locations: Any (no trusted location exemption -- MFA everywhere)

Grant controls:
  Require MFA: Enabled
  Require compliant device: Optional (enable when Intune coverage is complete)
  Require Hybrid AAD join: Optional

Session controls:
  Sign-in frequency: 1 hour (matches VPN token lifetime)
  Persistent browser session: Never (each VPN connection requires fresh auth)

Step 3: Test policy in report-only mode first
  Before enabling, run in Report-only mode for 2 weeks
  Review sign-in logs for VPN app -- identify users who would be blocked
  Resolve issues before switching to Enabled

## Monitoring Authentication Events

Entra ID Sign-in logs for VPN:
  Azure portal > Entra ID > Sign-in logs
  Filter: Application = "Azure VPN"

Export to Log Analytics:
  Entra ID > Diagnostic settings > Send to Log Analytics
  Enable: SignInLogs

KQL query (see kql/vpn-auth-failures.kql for full query):
  SigninLogs
  | where AppDisplayName == "Azure VPN"
  | where ResultType != "0"

Alert trigger: > 10 VPN auth failures in 1 hour from same IP
  Potential brute-force or credential stuffing attack
  Investigate: IP reputation, user account status, sign-in pattern
