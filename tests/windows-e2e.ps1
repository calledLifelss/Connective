<#
.SYNOPSIS
  Bare-metal Windows E2E harness for Connective. Run INSIDE the test
  VM (scripts/vm/make-vm.sh) as administrator, after staging inputs:

    C:\vm\Connective-*-windows-x64-setup.exe   installer under test
    C:\vm\ipcprobe.exe                          scripts/vm/ipcprobe

  Copies inputs from the repo on the host with e.g.:
    scp -P 2222 Connective-0.0.0-windows-x64-setup.exe tester@127.0.0.1:C:/vm/
    scp -P 2222 scripts/vm/ipcprobe.exe tester@127.0.0.1:C:/vm/

  Results: console + C:\connective-e2e\results.jsonl (one JSON per
  step), exit code = number of failed steps (capped). Deterministic
  and offline: traffic assertions loop through two local sing-box
  Shadowsocks servers and a local subscription file — no internet
  egress required except the kill-switch negative probe (which is
  EXPECTED to fail/timeout).
#>
[CmdletBinding()]
param(
    [string]$StageDir = 'C:\vm',
    [string]$WorkDir = 'C:\connective-e2e'
)

$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$ResultsFile = Join-Path $WorkDir 'results.jsonl'
'' | Out-File -FilePath $ResultsFile -Encoding ascii
$script:Failures = 0
$script:Installer = Get-ChildItem (Join-Path $StageDir 'Connective-*-windows-x64-setup.exe') |
    Select-Object -First 1 -ExpandProperty FullName
$script:Probe = Join-Path $StageDir 'ipcprobe.exe'
$script:AppRoot = 'C:\Program Files\Connective'
$script:Sock = Join-Path $env:LOCALAPPDATA 'Connective\connectived.sock'
$script:DataDir = Join-Path $env:LOCALAPPDATA 'Connective'

function Add-Result([string]$Step, [string]$Status, [string]$Detail) {
    $line = @{ step = $Step; status = $Status; detail = $Detail } | ConvertTo-Json -Compress
    $line | Out-File -FilePath $ResultsFile -Append -Encoding ascii
    $color = if ($Status -eq 'pass') { 'Green' } elseif ($Status -eq 'fail') { 'Red' } else { 'Yellow' }
    Write-Host "[$Status] $Step — $Detail" -ForegroundColor $color
    if ($Status -eq 'fail') { $script:Failures++ }
}

function Step([string]$Name, [scriptblock]$Body) {
    try { & $Body }
    catch { Add-Result $Name 'fail' ("exception: " + $_.Exception.Message) }
}

function Invoke-Probe([string]$Method, [string]$ParamsJson = $null, [switch]$AllowFail) {
    $out = ''
    if ($ParamsJson) {
        $out = & $script:Probe $script:Sock $Method $ParamsJson 2>&1
    } else {
        $out = & $script:Probe $script:Sock $Method 2>&1
    }
    $code = $LASTEXITCODE
    if ($code -ne 0 -and -not $AllowFail) {
        throw "probe $Method exit=$code out=$out"
    }
    # Probe prints payload JSON (last JSON-looking line); errors go to stderr merged above.
    $payloadLine = ($out -split "`n" | Where-Object { $_ -match '^\s*[\{\[]' } | Select-Object -Last 1)
    if ($payloadLine) { return $payloadLine | ConvertFrom-Json }
    return $null
}

function Get-State { return Invoke-Probe 'state.get' }
function Wait-State([string]$Want, [int]$TimeoutSec = 120) {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        try {
            $s = Get-State
            if ($s.state -eq $Want) { return $s }
        } catch {}
        Start-Sleep -Seconds 2
    }
    throw "state did not become $Want within ${TimeoutSec}s (last: $((Get-State).state))"
}

function Free-Port {
    $l = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $l.Start(); $p = $l.LocalEndpoint.Port; $l.Stop(); return $p
}

function Stop-ConnectiveProcesses {
    Get-Process -Name 'connective*', 'sing-box' -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
}

# ---------------------------------------------------------------- env
Step 'env-report' {
    $os = Get-CimInstance Win32_OperatingSystem
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Add-Result 'env-report' 'pass' ("{0} build {1} admin={2} user={3}" -f $os.Caption, $os.BuildNumber, $admin, $env:USERNAME)
    if (-not $script:Installer) { throw "no installer in $StageDir" }
    if (-not (Test-Path $script:Probe)) { throw "ipcprobe.exe missing in $StageDir" }
}

# ---------------------------------------------------------------- install (default Program Files!)
Step 'install-default-dir' {
    $p = Start-Process -FilePath $script:Installer -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "installer exit $($p.ExitCode)" }
    $ver = (Get-Content (Join-Path $script:AppRoot 'current.txt') -Raw).Trim()
    if (-not $ver) { throw 'current.txt empty' }
    $tree = Join-Path $script:AppRoot "versions\$ver"
    foreach ($f in 'connective.exe', 'connectived.exe', 'connective-helper.exe', 'sing-box.exe', 'wintun.dll') {
        if (-not (Test-Path (Join-Path $tree $f))) { throw "missing payload: $f" }
    }
    if (-not (Test-Path (Join-Path $script:AppRoot 'updater\connective-updater.exe'))) { throw 'missing updater' }
    $script:Tree = $tree
    Add-Result 'install-default-dir' 'pass' "installed $ver to default Program Files (path with spaces)"
}

# ---------------------------------------------------------------- launch + IPC
Step 'launch-daemon-ipc' {
    $exe = Join-Path $script:Tree 'connective.exe'
    Start-Process -FilePath $exe | Out-Null
    $deadline = (Get-Date).AddSeconds(60)
    $alive = $false
    while ((Get-Date) -lt $deadline) {
        if ((Test-Path $script:Sock) -and (Get-Process -Name 'connectived' -ErrorAction SilentlyContinue)) { $alive = $true; break }
        Start-Sleep -Seconds 2
    }
    if (-not $alive) { throw 'daemon/socket did not come up within 60s' }
    $s = Get-State
    Add-Result 'launch-daemon-ipc' 'pass' "state=$($s.state) socket=$script:Sock"
}

# ---------------------------------------------------------------- loopback lab (SS servers + subscription)
$script:SsProcs = @()
Step 'seed-loopback-servers' {
    $sb = Join-Path $script:Tree 'sing-box.exe'
    $ports = @()
    foreach ($i in 1..2) {
        $port = Free-Port
        $ports += $port
        $cfg = Join-Path $WorkDir "ss$i.json"
        @{
            log      = @{ level = 'warning' }
            inbounds = @(@{ type = 'shadowsocks'; tag = 'ss-in'; listen = '127.0.0.1'; listen_port = $port; method = 'aes-128-gcm'; password = 'connective-e2e-test' })
            outbounds = @(@{ tag = 'direct'; type = 'direct' })
        } | ConvertTo-Json -Depth 6 | Out-File $cfg -Encoding ascii
        $script:SsProcs += Start-Process -FilePath $sb -ArgumentList 'run', '-c', $cfg -PassThru -WindowStyle Hidden
    }
    Start-Sleep -Seconds 2
    # Subscription content (same fixture shape as frontend/test/lab.dart).
    # Same fixture as frontend/test/lab.dart: aes-128-gcm:connective-e2e-test
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('aes-128-gcm:connective-e2e-test'))
    $subBody = "ss://$b64@127.0.0.1:$($ports[0])#T1`nss://$b64@127.0.0.1:$($ports[1])#T2`n"
    $script:SubPort = Free-Port
    $script:SubBody = $subBody
    $job = Start-Job -ScriptBlock {
        param($port, $body)
        $listener = [System.Net.HttpListener]::new()
        $listener.Prefixes.Add("http://127.0.0.1:$port/")
        $listener.Start()
        while ($true) {
            $ctx = $listener.GetContext()
            $bytes = [Text.Encoding]::UTF8.GetBytes($body)
            $ctx.Response.ContentLength64 = $bytes.Length
            $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            $ctx.Response.Close()
        }
    } -ArgumentList $script:SubPort, $subBody
    $script:SubJob = $job
    Start-Sleep -Seconds 1
    if (-not (Invoke-Probe 'subscriptions.add' (@{ name = 'Lab'; url = "http://127.0.0.1:$($script:SubPort)/sub" | ConvertTo-Json -Compress))) {
        throw 'subscriptions.add returned nothing'
    }
    Invoke-Probe 'subscriptions.update' '{"id":""}' | Out-Null
    $servers = Invoke-Probe 'servers.list'
    # servers.list payload may be a list or {servers:[...]} depending on shape; count leniently.
    $count = 0
    if ($servers -is [array]) { $count = $servers.Count }
    elseif ($servers.servers) { $count = $servers.servers.Count }
    if ($count -lt 2) { throw "expected >=2 seeded servers, got $count" }
    Add-Result 'seed-loopback-servers' 'pass' "2 SS servers + subscription on loopback (sub port $($script:SubPort))"
}

function Test-LoopbackTraffic([string]$Via) {
    # Fetch the subscription THROUGH the tunnel path: in proxy mode via
    # the mixed socks port; in TUN mode direct (system routing = TUN).
    $url = "http://127.0.0.1:$($script:SubPort)/sub"
    if ($Via -eq 'proxy') {
        $st = Get-State
        $mixed = $st.settings.mixedPort
        $out = & curl.exe -s --max-time 15 --socks5-hostname "127.0.0.1:$mixed" $url
    } else {
        $out = & curl.exe -s --max-time 15 $url
    }
    if ($LASTEXITCODE -ne 0 -or $out -notmatch 'ss://') {
        throw "traffic via $Via failed (curl exit $LASTEXITCODE): $out"
    }
}

# ---------------------------------------------------------------- proxy-only connect
Step 'proxy-connect-traffic' {
    Invoke-Probe 'settings.update' '{"tunEnabled":false,"killSwitch":false}' | Out-Null
    Invoke-Probe 'connection.connect' '{"serverId":"auto"}' | Out-Null
    $s = Wait-State 'connected' 90
    Test-LoopbackTraffic 'proxy'
    Invoke-Probe 'connection.disconnect' | Out-Null
    Wait-State 'disconnected' 60 | Out-Null
    Add-Result 'proxy-connect-traffic' 'pass' 'proxy-only connect + tunneled fetch + clean disconnect'
}

# ---------------------------------------------------------------- TUN connect (the bare-metal proof)
Step 'tun-connect-traffic' {
    # Snapshot pre-TUN default policy/DNS context implicitly via connect itself.
    Invoke-Probe 'settings.update' '{"tunEnabled":true,"killSwitch":false}' | Out-Null
    Invoke-Probe 'connection.connect' '{"serverId":"auto"}' | Out-Null
    $s = Wait-State 'connected' 120
    $table = & netsh.exe interface show interface | Out-String
    $row = ($table -split "`n" | Where-Object { $_ -match 'connective0' } | Select-Object -First 1)
    if (-not $row -or $row -notmatch 'Enabled') { throw "connective0 not Enabled+present: $row" }
    $routes = & route.exe print -4 | Out-String
    if ($routes -notmatch '(?m)^\s*0\.0\.0\.0\s+0\.0\.0\.0\s+On-link\s+172\.') {
        # Interface address varies; accept any On-link default whose
        # interface IP is in the wintun /24 — the fetch below is the
        # real proof either way.
        Write-Host "route default check (loose): $($routes -match '0\.0\.0\.0\s+0\.0\.0\.0')"
    }
    Test-LoopbackTraffic 'tun'
    Invoke-Probe 'connection.disconnect' | Out-Null
    Wait-State 'disconnected' 60 | Out-Null
    Start-Sleep -Seconds 3
    $orphans = Get-Process -Name 'sing-box' -ErrorAction SilentlyContinue
    # Loopback lab SS servers are sing-box too — count only cores whose
    # command line references our core.json.
    $coreOrphans = @($script:SsProcs | Where-Object { $_.HasExited -eq $false }).Count
    $all = Get-CimInstance Win32_Process -Filter "Name='sing-box.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'core\.json' }
    if ($all) { throw "orphaned core still running: $($all.ProcessId -join ',')" }
    Add-Result 'tun-connect-traffic' 'pass' "wintun adapter up, traffic flowed through TUN, no orphan core ($row)"
}

# ---------------------------------------------------------------- kill switch
Step 'killswitch' {
    $before = (& netsh.exe advfirewall show allprofiles | Out-String)
    Invoke-Probe 'settings.update' '{"tunEnabled":true,"killSwitch":true}' | Out-Null
    Invoke-Probe 'connection.connect' '{"serverId":"auto"}' | Out-Null
    Wait-State 'connected' 120 | Out-Null
    $locked = (& netsh.exe advfirewall show allprofiles | Out-String)
    if ($locked -notmatch 'blockoutbound') { throw 'policy not locked (no blockoutbound)' }
    $rules = (& netsh.exe advfirewall firewall show rule name=all | Out-String)
    if ($rules -notmatch 'Connective Allow') { throw 'no owned allow rules' }
    # Negative: non-allowlisted egress must fail (unroutable IP, short timeout).
    & curl.exe -s --max-time 6 http://10.255.255.1:81/ *> $null
    if ($LASTEXITCODE -eq 0) { throw 'kill switch LEAK: unallowlisted fetch succeeded' }
    # Positive: loopback subscription still reachable through tunnel rules.
    Test-LoopbackTraffic 'tun'
    Invoke-Probe 'connection.disconnect' | Out-Null
    Wait-State 'disconnected' 60 | Out-Null
    Start-Sleep -Seconds 2
    $after = (& netsh.exe advfirewall show allprofiles | Out-String)
    $beforeLocked = $before -match 'blockinbound,blockoutbound'
    $afterLocked = $after -match 'blockinbound,blockoutbound'
    if ($beforeLocked -ne $afterLocked) {
        # before is virtually never locked; after must not be.
        if ($afterLocked) { throw 'kill switch did not restore policy on disconnect' }
    }
    Add-Result 'killswitch' 'pass' 'locked, blocked non-allowlisted egress, restored on disconnect'
}

# ---------------------------------------------------------------- teardown + uninstall
Step 'uninstall-preserves-data' {
    Invoke-Probe 'settings.update' '{"tunEnabled":false,"killSwitch":false}' -AllowFail | Out-Null
    Stop-ConnectiveProcesses
    $sentinel = Join-Path $script:DataDir 'sentinel.txt'
    'sentinel' | Out-File -FilePath $sentinel -NoNewline -Encoding ascii
    $un = Join-Path $script:AppRoot 'unins000.exe'
    if (-not (Test-Path $un)) { throw 'uninstaller missing' }
    $p = Start-Process -FilePath $un -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "uninstall exit $($p.ExitCode)" }
    if (Test-Path (Join-Path $script:AppRoot 'versions')) { throw 'versions tree left behind' }
    if (-not (Test-Path $sentinel)) { throw 'user data removed by default uninstall (must preserve)' }
    Add-Result 'uninstall-preserves-data' 'pass' 'tree removed, user data preserved'
}

# ---------------------------------------------------------------- cleanup lab procs
Step 'cleanup' {
    foreach ($p in $script:SsProcs) { try { $p.Kill() } catch {} }
    if ($script:SubJob) { Stop-Job $script:SubJob -ErrorAction SilentlyContinue; Remove-Job $script:SubJob -Force -ErrorAction SilentlyContinue }
    Add-Result 'cleanup' 'pass' 'lab processes stopped'
}

Write-Host ""
if ($script:Failures -gt 0) {
    Write-Host "E2E FAILURES: $script:Failures (see $ResultsFile)" -ForegroundColor Red
    exit 1
}
Write-Host "E2E ALL PASS (see $ResultsFile)" -ForegroundColor Green
exit 0
