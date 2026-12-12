function Write-StageLaunchStatus {
    param([string]$Step, [string]$State, [string]$Detail = '')

    if ($env:ARCUEID_LAUNCH_UI -eq '1') {
        $event = @{ step = $Step; state = $State; detail = $Detail } | ConvertTo-Json -Compress
        [Console]::WriteLine("STAGE_STATUS $event")
    }
}

function Confirm-StageGameWindow {
    param([System.Diagnostics.Process]$Game)

    if ($env:ARCUEID_LAUNCH_UI -ne '1') { return }
    $deadline = (Get-Date).AddSeconds(35)
    do {
        $Game.Refresh()
        if ($Game.HasExited) { throw "Godot exited before opening its window (exit code $($Game.ExitCode))." }
        if ($Game.MainWindowHandle -ne [IntPtr]::Zero) {
            Write-StageLaunchStatus game ready "PID $($Game.Id)"
            return
        }
        Start-Sleep -Milliseconds 250
    } while ((Get-Date) -lt $deadline)
    Write-StageLaunchStatus game warning "Godot is running (PID $($Game.Id)), but its window did not appear within 35 seconds."
}
