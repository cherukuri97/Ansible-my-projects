<#
.SYNOPSIS
    Connect to Linux servers via SSH (10.10.20.0/24) and Windows servers via RDP or SSH (10.20.30.0/24).

.EXAMPLE
    .\scripts\connect.ps1
    .\scripts\connect.ps1 -TargetHost linux-web-01 -Mode ssh
    .\scripts\connect.ps1 -TargetHost win-app-01 -Mode rdp
    .\scripts\connect.ps1 -CheckPorts
#>

param(
    [string]$TargetHost,
    [ValidateSet("ssh", "rdp")]
    [string]$Mode,
    [switch]$CheckPorts,
    [string]$LinuxUser = "ansible_svc",
    [string]$WindowsUser = "Administrator",
    [string]$SshKeyPath = "$HOME\.ssh\id_ed25519"
)

$Servers = @(
    # Linux Subnet: 10.10.20.0/24
    [PSCustomObject]@{ Name = "linux-web-01"; IP = "10.10.20.10"; OS = "Linux";   Subnet = "10.10.20.0/24"; DefaultMode = "ssh" }
    [PSCustomObject]@{ Name = "linux-app-01"; IP = "10.10.20.11"; OS = "Linux";   Subnet = "10.10.20.0/24"; DefaultMode = "ssh" }
    [PSCustomObject]@{ Name = "linux-db-01";  IP = "10.10.20.12"; OS = "Linux";   Subnet = "10.10.20.0/24"; DefaultMode = "ssh" }

    # Windows Subnet: 10.20.30.0/24
    [PSCustomObject]@{ Name = "win-app-01";   IP = "10.20.30.10"; OS = "Windows"; Subnet = "10.20.30.0/24"; DefaultMode = "rdp" }
    [PSCustomObject]@{ Name = "win-ad-01";    IP = "10.20.30.11"; OS = "Windows"; Subnet = "10.20.30.0/24"; DefaultMode = "rdp" }
    [PSCustomObject]@{ Name = "win-jump-01";  IP = "10.20.30.12"; OS = "Windows"; Subnet = "10.20.30.0/24"; DefaultMode = "rdp" }
    [PSCustomObject]@{ Name = "win-ssh-01";   IP = "10.20.30.20"; OS = "Windows"; Subnet = "10.20.30.0/24"; DefaultMode = "ssh" }
)

function Test-ServerPorts {
    Write-Host "`nChecking TCP reachability across Linux (10.10.20.0/24) and Windows (10.20.30.0/24)..." -ForegroundColor Cyan
    foreach ($s in $Servers) {
        $port = if ($s.OS -eq "Linux") { 22 } else { 3389 }
        $result = Test-NetConnection -ComputerName $s.IP -Port $port -WarningAction SilentlyContinue
        $status = if ($result.TcpTestSucceeded) { "OPEN" } else { "CLOSED/UNREACHABLE" }
        $color  = if ($result.TcpTestSucceeded) { "Green" } else { "Yellow" }
        Write-Host ("{0,-14} {1,-13} {2,-8} Port {3}: {4}" -f $s.Name, $s.IP, $s.OS, $port, $status) -ForegroundColor $color
    }
}

function Connect-Server {
    param($Server, [string]$ChosenMode)

    if (-not $ChosenMode) { $ChosenMode = $Server.DefaultMode }

    if ($ChosenMode -eq "rdp") {
        if ($Server.OS -ne "Windows") {
            Write-Warning "$($Server.Name) is a Linux host. Use SSH instead."
            return
        }
        Write-Host "Launching Windows RDP (mstsc) -> $($Server.Name) ($($Server.IP):3389)..." -ForegroundColor Green
        Start-Process "mstsc.exe" -ArgumentList "/v:$($Server.IP)"
    }
    elseif ($ChosenMode -eq "ssh") {
        $user = if ($Server.OS -eq "Linux") { $LinuxUser } else { $WindowsUser }
        Write-Host "Launching SSH -> $user@$($Server.IP) ($($Server.Name))..." -ForegroundColor Green
        if (Test-Path $SshKeyPath) {
            & ssh -i $SshKeyPath "$user@$($Server.IP)"
        } else {
            & ssh "$user@$($Server.IP)"
        }
    }
}

if ($CheckPorts) {
    Test-ServerPorts
    exit 0
}

if ($TargetHost) {
    $match = $Servers | Where-Object { $_.Name -eq $TargetHost -or $_.IP -eq $TargetHost }
    if (-not $match) {
        Write-Error "Host '$TargetHost' not found in inventory."
        exit 1
    }
    Connect-Server -Server $match -ChosenMode $Mode
    exit 0
}

# Interactive Menu
Write-Host "`n=== Multi-Subnet Server Connection Helper ===" -ForegroundColor Cyan
for ($i = 0; $i -lt $Servers.Count; $i++) {
    $s = $Servers[$i]
    Write-Host ("[{0}] {1,-14} IP: {2,-13} OS: {3,-8} Subnet: {4,-14} Default: {5}" -f ($i + 1), $s.Name, $s.IP, $s.OS, $s.Subnet, $s.DefaultMode.ToUpper())
}
Write-Host "[P] Check TCP Ports (SSH 22 / RDP 3389)"
Write-Host "[Q] Quit`n"

$choice = Read-Host "Select a server number, P, or Q"
if ($choice -match "^[Qq]$") { exit 0 }
if ($choice -match "^[Pp]$") { Test-ServerPorts; exit 0 }

$index = [int]$choice - 1
if ($index -lt 0 -or $index -ge $Servers.Count) {
    Write-Error "Invalid selection."
    exit 1
}

$selected = $Servers[$index]
$override = Read-Host "Connection mode [Enter for $($selected.DefaultMode), or type ssh / rdp]"
Connect-Server -Server $selected -ChosenMode $override
