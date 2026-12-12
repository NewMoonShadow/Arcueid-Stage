param([switch]$SkipVoice, [switch]$VisibleServiceWindows)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\paths.ps1')
. (Join-Path $PSScriptRoot 'status.ps1')
$python = Get-StagePython
$env:ARCUEID_PYTHON = $python
$coreConfig = Get-StageCoreLaunchConfig $python
$env:ARCUEID_LAUNCHED_CORE_URL = "http://127.0.0.1:$($coreConfig.port)"
$useFullVoice = -not $SkipVoice -and $coreConfig.voice_engine -ne 'sbv2_light'
if (-not $useFullVoice) {
    $detail = if ($SkipVoice) { 'SkipVoice' } else { 'Style-Bert-VITS2 ONNX' }
    foreach ($step in @('wsl', 'arcueid', 'neco_arc', 'ciel', 'proxy')) {
        Write-StageLaunchStatus $step skipped $detail
    }
}
$logs = Join-Path $script:StageRoot '.runtime'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$identityFile = Join-Path $logs 'services.json'
$identities = @{}
if (Test-Path -LiteralPath $identityFile) {
    $savedIdentities = Get-Content -Raw -LiteralPath $identityFile | ConvertFrom-Json
    foreach ($property in $savedIdentities.PSObject.Properties) { $identities[$property.Name] = $property.Value }
}
if ($useFullVoice) {
    & (Join-Path $script:StageRoot 'voice\start-wsl.ps1') -VisibleServiceWindows:$VisibleServiceWindows
}
foreach ($service in @(@{Port=$coreConfig.port; Script='Run-Core.ps1'; Health='/api/v2/health'; Name='Core'},
                       @{Port=8766; Script='start_voice_proxy.ps1'; Health='/health'; Name='Proxy'})) {
    $isCore = $service.Name -eq 'Core'
    if (-not $useFullVoice -and -not $isCore) { continue }
    $step = $service.Name.ToLowerInvariant()
    Write-StageLaunchStatus $step starting "127.0.0.1:$($service.Port)"
    $startedNow = $false
    $serviceProcess = $null
    $listener = Get-NetTCPConnection -LocalPort $service.Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $listener) {
        $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:StageRoot $service.Script))
        $serviceProcess = Start-Process -FilePath 'powershell.exe' -ArgumentList (Join-StageNativeArguments $arguments) `
            -WorkingDirectory $script:StageRoot -WindowStyle $(if ($VisibleServiceWindows) { 'Normal' } else { 'Hidden' }) `
            -RedirectStandardOutput (Join-Path $logs ($service.Name + '.stdout.log')) `
            -RedirectStandardError (Join-Path $logs ($service.Name + '.stderr.log')) -PassThru
        $startedNow = $true
    }
    $ready = $false
    $deadline = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $deadline) {
        if ($serviceProcess -and $serviceProcess.HasExited) {
            throw "$($service.Name) exited during startup (exit code $($serviceProcess.ExitCode)). See .runtime\$($service.Name).stderr.log."
        }
        $health = $null
        try { $health = Invoke-RestMethod -Uri ("http://127.0.0.1:" + $service.Port + $service.Health) -TimeoutSec 2 } catch {}
        if ($health -and $isCore -and $health.PSObject.Properties['ok'] -and $health.ok) {
            if (-not $health.PSObject.Properties['stage_instance'] -or $health.stage_instance -ne $coreConfig.stage_instance) {
                throw "Port $($service.Port) is serving another or older Stage Core. Stop that instance or set a free port in config/runtime_config.json."
            }
            $ready = $true
            break
        }
        if ($health -and -not $isCore -and $health.PSObject.Properties['status'] -and $health.status -eq 'ok') { $ready = $true; break }
        Start-Sleep -Milliseconds 500
    }
    if (-not $ready) { throw "$($service.Name) did not become healthy; inspect .runtime logs locally." }
    if ($startedNow) {
        $listener = Get-NetTCPConnection -LocalPort $service.Port -State Listen | Select-Object -First 1
        $details = Get-CimInstance Win32_Process -Filter "ProcessId=$($listener.OwningProcess)"
        $identities[[string]$service.Port] = @{ port=$service.Port; service=$service.Name; pid=$details.ProcessId; executable=$details.ExecutablePath; created=$details.CreationDate.ToUniversalTime().Ticks.ToString() }
        ConvertTo-Json -InputObject $identities -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath $identityFile
    }
    Write-Host "$($service.Name) ready on 127.0.0.1:$($service.Port)"
    $state = if ($startedNow) { 'ready' } else { 'reused' }
    Write-StageLaunchStatus $step $state "127.0.0.1:$($service.Port) | PID $($listener.OwningProcess)"
    if ($isCore -and -not $SkipVoice -and $coreConfig.voice_engine -eq 'sbv2_light') {
        try {
            Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$($service.Port)/api/v2/settings/voice/warmup" -TimeoutSec 2 | Out-Null
        } catch {
            Write-Warning 'Light voice warmup could not be scheduled. First speech will retry.'
        }
    }
    if ($service.Name -eq 'Proxy') {
        & (Join-Path $script:StageRoot 'voice\warmup.ps1') -StreamUrl "http://127.0.0.1:$($service.Port)/api/tts/stream"
    }
}
