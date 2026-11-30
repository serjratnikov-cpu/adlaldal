param([switch]$Once)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$managerType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime]
$propertiesType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties, Windows.Media.Control, ContentType=WindowsRuntime]
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetGenericArguments().Count -eq 1 -and
    $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1
function Await-Media($operation, $resultType) {
    $task = $asTask.MakeGenericMethod($resultType).Invoke($null, @($operation))
    if (!$task.Wait(3000)) { throw 'Media session request timed out' }
    return $task.Result
}
$manager = Await-Media ($managerType::RequestAsync()) $managerType
$owner = if ($env:NULLCLIENT_MEDIA_OWNER) { [Diagnostics.Process]::GetProcessById([int]$env:NULLCLIENT_MEDIA_OWNER) } else { $null }
do {
    $active = $manager.GetCurrentSession()
    $sessions = @()
    foreach ($session in $manager.GetSessions()) {
        try {
            $properties = Await-Media ($session.TryGetMediaPropertiesAsync()) $propertiesType
            $status = $session.GetPlaybackInfo().PlaybackStatus.ToString()
            if (![string]::IsNullOrWhiteSpace($properties.Title)) {
                $sessions += @{
                    app = $session.SourceAppUserModelId
                    title = $properties.Title
                    artist = $properties.Artist
                    playing = ($status -eq 'Playing')
                    current = ($null -ne $active -and $session.SourceAppUserModelId -eq $active.SourceAppUserModelId)
                }
            }
        } catch { }
    }
    [Console]::WriteLine((@{sessions = @($sessions)} | ConvertTo-Json -Compress -Depth 4))
    [Console]::Out.Flush()
    if ($Once) { break }
    Start-Sleep -Milliseconds 400
} while ($null -eq $owner -or !$owner.HasExited)