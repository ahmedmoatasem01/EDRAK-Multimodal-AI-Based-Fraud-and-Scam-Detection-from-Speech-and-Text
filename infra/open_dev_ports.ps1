# Opens the development ports in the Windows firewall, for devices on the same network only (docs/PLAN.md, task 0.8).
# Run it in a PowerShell window started as administrator. -Close removes the rules again.
param([switch]$Close)
$ErrorActionPreference = 'Stop'

$rules = @(
    @{ Name = 'EDRAK dev server'; Protocol = 'TCP'; Port = 8000 },
    @{ Name = 'EDRAK dev LiveKit'; Protocol = 'TCP'; Port = 7880, 7881 },
    @{ Name = 'EDRAK dev LiveKit audio'; Protocol = 'UDP'; Port = 7882 }
)
foreach ($rule in $rules) {
    Get-NetFirewallRule -DisplayName $rule.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    if (-not $Close) {
        New-NetFirewallRule -DisplayName $rule.Name -Direction Inbound -Action Allow -Protocol $rule.Protocol `
            -LocalPort $rule.Port -RemoteAddress LocalSubnet | Out-Null
    }
}
if ($Close) { 'The EDRAK development ports are closed.' } else { 'The EDRAK development ports are open for this network.' }
