param(
    [Parameter(Mandatory)][ValidateSet('Start.ps1', 'tools/start_stage_demo.ps1')][string]$EntryScript,
    [switch]$SkipVoice,
    [switch]$Display,
    [switch]$Worker
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))

if ($Worker) {
    $env:ARCUEID_LAUNCH_UI = '1'
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    . (Join-Path $PSScriptRoot 'status.ps1')
    try {
        $startupOptions = @{}
        if ($SkipVoice) { $startupOptions.SkipVoice = $true }
        & (Join-Path $root $EntryScript) @startupOptions
        exit 0
    } catch {
        Write-StageLaunchStatus launcher error $_.Exception.Message
        exit 1
    }
}

function New-StageLauncherProcessInfo {
    param([ValidateSet('-Display', '-Worker')][string]$Mode)

    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = Join-Path $PSHOME 'powershell.exe'
    $info.Arguments = '-NoProfile -STA -ExecutionPolicy Bypass -File "{0}" -EntryScript "{1}" {2}' -f $PSCommandPath, $EntryScript, $Mode
    if ($SkipVoice) { $info.Arguments += ' -SkipVoice' }
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    return $info
}

if (-not $Display) {
    $process = [Diagnostics.Process]::Start((New-StageLauncherProcessInfo '-Display'))
    $process.Dispose()
    return
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$form = [Windows.Forms.Form]::new()
$form.Text = 'Arcueid Stage · 启动进度'
$form.StartPosition = 'CenterScreen'
$form.AutoScaleMode = 'Dpi'
$form.ClientSize = [Drawing.Size]::new(770, 625)
$form.MinimumSize = [Drawing.Size]::new(680, 595)
$form.BackColor = [Drawing.Color]::FromArgb(16, 21, 31)
$form.ForeColor = [Drawing.Color]::FromArgb(228, 235, 246)
$form.Font = [Drawing.Font]::new('Microsoft YaHei UI', 10)
$muted = [Drawing.Color]::FromArgb(165, 180, 201)
$green = [Drawing.Color]::FromArgb(133, 221, 179)
$amber = [Drawing.Color]::FromArgb(255, 200, 115)
$red = [Drawing.Color]::FromArgb(255, 146, 151)
$blue = [Drawing.Color]::FromArgb(146, 201, 255)

function New-StageLabel {
    param([string]$Text, [Drawing.Color]$Color)
    $label = [Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.ForeColor = $Color
    $label.TextAlign = 'MiddleLeft'
    $label.AutoEllipsis = $true
    $label.Dock = 'Fill'
    return $label
}

$layout = [Windows.Forms.TableLayoutPanel]::new()
$layout.Dock = 'Fill'
$layout.Padding = [Windows.Forms.Padding]::new(24, 16, 24, 16)
$layout.ColumnCount = 1
$layout.RowCount = 6
foreach ($height in @(47, 36, 284, 30)) {
    $layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', $height)) | Out-Null
}
$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100)) | Out-Null
$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 44)) | Out-Null
$form.Controls.Add($layout)

$title = New-StageLabel 'Arcueid Stage' $form.ForeColor
$title.Font = [Drawing.Font]::new('Segoe UI', 25, [Drawing.FontStyle]::Bold)
$layout.Controls.Add($title, 0, 0)
$summary = New-StageLabel '正在启动。这里会显示每个服务的进度。' $blue
$layout.Controls.Add($summary, 0, 1)

$services = [ordered]@{
    setup = '环境与游戏资源'
    wsl = 'WSL 语音配置'
    arcueid = '爱尔奎特语音'
    neco_arc = '猫姬语音'
    ciel = '希耶尔语音'
    core = 'Core 对话服务'
    proxy = '语音代理'
    game = 'Godot 游戏窗口'
}
$statuses = @{
    waiting = @{ Text = '等待启动'; Color = $muted }
    checking = @{ Text = '正在检查'; Color = $blue }
    starting = @{ Text = '正在启动'; Color = $blue }
    listening = @{ Text = '已监听'; Color = $blue }
    ready = @{ Text = '已就绪'; Color = $green }
    reused = @{ Text = '已在运行'; Color = $green }
    warming = @{ Text = '正在预热'; Color = $blue }
    warmed = @{ Text = '预热完成'; Color = $green }
    skipped = @{ Text = '已跳过'; Color = $muted }
    stopped = @{ Text = '未启动'; Color = $muted }
    warning = @{ Text = '启动警告'; Color = $amber }
    error = @{ Text = '启动失败'; Color = $red }
}
$table = [Windows.Forms.TableLayoutPanel]::new()
$table.Dock = 'Fill'
$table.RowCount = $services.Count + 1
$table.ColumnCount = 3
$table.BackColor = [Drawing.Color]::FromArgb(25, 33, 47)
$table.Padding = [Windows.Forms.Padding]::new(12, 0, 12, 0)
foreach ($width in @(35, 23, 42)) {
    $table.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent', $width)) | Out-Null
}
for ($index = 0; $index -lt $table.RowCount; $index++) {
    $table.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100.0 / $table.RowCount)) | Out-Null
}
$table.Controls.Add((New-StageLabel '启动项' $muted), 0, 0)
$table.Controls.Add((New-StageLabel '状态' $muted), 1, 0)
$table.Controls.Add((New-StageLabel '详情' $muted), 2, 0)
$layout.Controls.Add($table, 0, 2)
$rows = @{}
$index = 1
foreach ($step in $services.Keys) {
    $status = New-StageLabel $statuses.waiting.Text $muted
    $detail = New-StageLabel '' $muted
    $table.Controls.Add((New-StageLabel $services[$step] $form.ForeColor), 0, $index)
    $table.Controls.Add($status, 1, $index)
    $table.Controls.Add($detail, 2, $index)
    $rows[$step] = @{ State = 'waiting'; Status = $status; Detail = $detail }
    $index++
}

function Set-StageRow {
    param([string]$Step, [string]$State, [string]$Detail = '')
    $row = $rows[$Step]
    $row.State = $State
    $row.Status.Text = $statuses[$State].Text
    $row.Status.ForeColor = $statuses[$State].Color
    $row.Detail.Text = $Detail
}

if ($SkipVoice) {
    foreach ($step in @('wsl', 'arcueid', 'neco_arc', 'ciel', 'proxy')) {
        Set-StageRow $step skipped '文字模式'
    }
}

$layout.Controls.Add((New-StageLabel '启动日志' $muted), 0, 3)
$log = [Windows.Forms.TextBox]::new()
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.Dock = 'Fill'
$log.BackColor = $table.BackColor
$log.ForeColor = $form.ForeColor
$log.BorderStyle = 'FixedSingle'
$layout.Controls.Add($log, 0, 4)
$close = [Windows.Forms.Button]::new()
$close.Text = '关闭'
$close.Dock = 'Right'
$close.Width = 96
$close.Enabled = $false
$close.FlatStyle = 'Flat'
$close.BackColor = $table.BackColor
$close.Add_Click({ $form.Close() })
$layout.Controls.Add($close, 0, 5)

function Add-StageLog {
    param([string]$Line)
    if (-not $Line.Trim()) { return }
    if ($log.TextLength -gt 16000) {
        $log.Text = $log.Text.Substring($log.TextLength - 8000)
    }
    $log.AppendText($Line + [Environment]::NewLine)
}

$launch = @{ Process = $null; Streams = @(); Failure = ''; Finished = $false; ExitedAt = $null }
$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($eventArgs.CloseReason -eq [Windows.Forms.CloseReason]::UserClosing) {
        $eventArgs.Cancel = -not $launch.Finished
    }
})

function Complete-StageLaunch {
    param([bool]$Failed)
    $timer.Stop()
    $launch.Finished = $true
    $close.Enabled = $true
    $warnings = $false
    foreach ($step in $services.Keys) {
        $row = $rows[$step]
        switch ($row.State) {
            'waiting' { Set-StageRow $step stopped }
            { $_ -in @('checking', 'starting', 'warming') } {
                Set-StageRow $step error $launch.Failure
            }
            'warning' { $warnings = $true }
        }
    }
    if ($Failed) {
        $summary.Text = '启动中断。请查看失败项和下方日志。'
        $summary.ForeColor = $red
    } elseif ($warnings) {
        $summary.Text = '启动完成，但有服务需要检查。'
        $summary.ForeColor = $amber
    } else {
        $summary.Text = '游戏窗口已打开。'
        $summary.ForeColor = $green
    }
}

$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 100
$timer.Add_Tick({
    foreach ($stream in $launch.Streams) {
        for ($count = 0; $count -lt 100 -and $stream.Read -and $stream.Read.IsCompleted; $count++) {
            $line = $stream.Read.GetAwaiter().GetResult()
            if ($null -eq $line) {
                $stream.Read = $null
                break
            }
            $stream.Read = $stream.Reader.ReadLineAsync()
            if ($line.StartsWith('STAGE_STATUS ')) {
                $update = $line.Substring(13) | ConvertFrom-Json
                if ($update.step -eq 'launcher' -and $update.state -eq 'error') {
                    $launch.Failure = $update.detail
                    Add-StageLog $update.detail
                } elseif ($rows.ContainsKey($update.step) -and $statuses.ContainsKey($update.state)) {
                    Set-StageRow $update.step $update.state $update.detail
                }
            } else {
                Add-StageLog $line
            }
        }
    }
    if ($launch.Process.HasExited) {
        if (-not $launch.ExitedAt) { $launch.ExitedAt = Get-Date }
        $remaining = @($launch.Streams | Where-Object { $_.Read })
        if (-not $remaining -or ((Get-Date) - $launch.ExitedAt).TotalSeconds -gt 1) {
            $failed = $launch.Process.ExitCode -ne 0 -or $rows.game.State -notin @('ready', 'warning')
            Complete-StageLaunch $failed
        }
    }
})

$form.Add_Shown({
    try {
        $info = New-StageLauncherProcessInfo '-Worker'
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.Encoding]::UTF8
        $info.StandardErrorEncoding = [Text.Encoding]::UTF8
        $launch.Process = [Diagnostics.Process]::Start($info)
        foreach ($reader in @($launch.Process.StandardOutput, $launch.Process.StandardError)) {
            $launch.Streams += @{ Reader = $reader; Read = $reader.ReadLineAsync() }
        }
        $timer.Start()
    } catch {
        Add-StageLog $_.Exception.Message
        Complete-StageLaunch $true
    }
})

try {
    [void]$form.ShowDialog()
} finally {
    $timer.Dispose()
    if ($launch.Process) { $launch.Process.Dispose() }
    $form.Dispose()
}
