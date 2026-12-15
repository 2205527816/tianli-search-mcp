[CmdletBinding()]
param(
    [ValidateSet('Start', 'Status', 'Stop', 'Restart')]
    [string]$Action = 'Start',
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9._-]*$')]
    [string]$SshHost = 'search-vps',
    [ValidateRange(1024, 65535)]
    [int]$LocalPort = 18744
)

$ErrorActionPreference = 'Stop'
$sshRoot = Join-Path $env:WINDIR 'System32\OpenSSH'
$sshClient = Join-Path $sshRoot 'ssh.exe'
$port = $LocalPort
$stateFile = Join-Path $env:LOCALAPPDATA ('Tianli-Search-{0}-{1}.pid' -f $SshHost, $port)
$forward = '127.0.0.1:{0}:127.0.0.1:18744' -f $port
$endpoint = 'http://127.0.0.1:{0}' -f $port
$sshOptions = @(
    '-o', 'StrictHostKeyChecking=yes', '-o', 'UpdateHostKeys=no',
    '-o', 'BatchMode=yes',
    '-o', 'IdentitiesOnly=yes', '-o', 'PreferredAuthentications=publickey',
    '-o', 'ForwardAgent=no', '-o', 'ExitOnForwardFailure=yes',
    '-o', 'ServerAliveInterval=20', '-o', 'ServerAliveCountMax=3', '-o', 'ConnectTimeout=10',
    '-N', '-T', '-L', $forward, $SshHost
)

function Get-TianliSearchTunnelProcess {
    $listeners = @(Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -eq $port })
    if ($listeners.Count -eq 0) { return }
    if ($listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne '127.0.0.1') {
        throw '该端口的监听地址不符合预期，未更改任何进程。'
    }
    $process = Get-Process -Id $listeners[0].OwningProcess
    $marker = '{0}-{1}' -f $process.Id, $process.StartTime.ToUniversalTime().Ticks
    if ($process.Path -ne $sshClient -or -not (Test-Path -LiteralPath $stateFile) -or [IO.File]::ReadAllText($stateFile) -ne $marker) {
        throw '该端口由其他进程占用。请先核对端口占用。'
    }
    return $process
}

function Confirm-TianliSearchHealth {
    $reply = & (Join-Path $env:WINDIR 'System32\curl.exe') --noproxy '*' --silent --show-error --fail --max-time 8 ($endpoint + '/ping')
    if ($LASTEXITCODE -ne 0 -or $reply -ne 'ok') {
        throw 'SSH 已监听，但远端 TianliSearch 未响应。请先执行 Restart，仍失败时检查 VPS 的 tianli-search 服务。'
    }
    Write-Host ('[已连接] ' + $endpoint + '/mcp   /ping = ok。此检查不调用搜索 API。')
}

$tunnel = Get-TianliSearchTunnelProcess
if ($Action -in @('Stop', 'Restart')) {
    if ($tunnel) {
        $tunnel.Kill()
        if (-not $tunnel.WaitForExit(5000)) { throw '隧道仍在退出，请稍后重试。' }
        Remove-Item -LiteralPath $stateFile -ErrorAction SilentlyContinue
        $tunnel = $null
    }
    if ($Action -eq 'Stop') { Write-Host '[已关闭] 本机 TianliSearch 隧道。'; return }
}
if ($tunnel) { Confirm-TianliSearchHealth; return }
if ($Action -eq 'Status') { Write-Host '[未连接] 请运行 Start。'; exit 1 }
$started = Start-Process -FilePath $sshClient -ArgumentList $sshOptions -WindowStyle Hidden -PassThru
$timer = [Diagnostics.Stopwatch]::StartNew()
try {
    $marker = '{0}-{1}' -f $started.Id, $started.StartTime.ToUniversalTime().Ticks
    [IO.File]::WriteAllText($stateFile, $marker)
    while ($timer.Elapsed.TotalSeconds -lt 18) {
        if ($started.HasExited) { throw 'SSH 未能建立隧道。请核对本机密钥授权、主机指纹和网络连接。' }
        $tunnel = Get-TianliSearchTunnelProcess
        if ($tunnel -and $tunnel.Id -eq $started.Id) { Confirm-TianliSearchHealth; return }
        Start-Sleep -Milliseconds 350
    }
    throw 'SSH 连接超时。请检查网络后重试。'
} catch {
    if (-not $started.HasExited) { $started.Kill() }
    if ((Test-Path -LiteralPath $stateFile) -and [IO.File]::ReadAllText($stateFile) -eq $marker) {
        Remove-Item -LiteralPath $stateFile -ErrorAction SilentlyContinue
    }
    throw
}
