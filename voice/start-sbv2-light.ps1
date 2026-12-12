param(
    [int]$Port = 9885,
    [switch]$VisibleServiceWindows
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$stageRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$sbv2Python = Join-Path $stageRoot 'runtime\sbv2-venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $sbv2Python)) {
    throw "Lightweight SBV2 runtime not found at $sbv2Python."
}

$existing = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($existing) {
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/health" -TimeoutSec 2
        if ($health.status -eq 'ok') {
            Write-Host "Reusing sbv2_light on 127.0.0.1:$Port"
            return
        }
    } catch {}
}

$logs = Join-Path $stageRoot '.runtime'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$env:ARCUEID_SBV2_PORT = "$Port"
$env:ARCUEID_SBV2_MODELS_DIR = Join-Path $stageRoot 'models\sbv2_light'

$proc = Start-Process -FilePath $sbv2Python -ArgumentList '-m voice.sbv2_light.server' `
    -WorkingDirectory $stageRoot -WindowStyle $(if ($VisibleServiceWindows) { 'Normal' } else { 'Hidden' }) `
    -RedirectStandardOutput (Join-Path $logs 'sbv2_light.stdout.log') `
    -RedirectStandardError (Join-Path $logs 'sbv2_light.stderr.log') -PassThru

$deadline = (Get-Date).AddSeconds(60)
$ready = $false
while ((Get-Date) -lt $deadline) {
    if ($proc.HasExited) {
        throw "sbv2_light exited during startup (exit code $($proc.ExitCode)). Inspect .runtime\sbv2_light.stderr.log."
    }
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/health" -TimeoutSec 2
        if ($health.status -eq 'ok') { $ready = $true; break }
    } catch {}
    Start-Sleep -Milliseconds 400
}
if (-not $ready) {
    throw "sbv2_light did not become healthy on 127.0.0.1:$Port."
}

$identityFile = Join-Path $logs 'services.json'
$identities = @{}
if (Test-Path -LiteralPath $identityFile) {
    $saved = Get-Content -Raw -LiteralPath $identityFile | ConvertFrom-Json
    foreach ($p in $saved.PSObject.Properties) { $identities[$p.Name] = $p.Value }
}
$listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($listener) {
    $details = Get-CimInstance Win32_Process -Filter "ProcessId=$($listener.OwningProcess)"
    if ($details) {
        $identities["$Port"] = @{
            port = $Port
            pid = $details.ProcessId
            executable = $details.ExecutablePath
            created = $details.CreationDate.ToUniversalTime().Ticks.ToString()
        }
        ConvertTo-Json -InputObject $identities -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath $identityFile
    }
}
Write-Host "sbv2_light ready on 127.0.0.1:$Port"
