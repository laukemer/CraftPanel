# Recreate isolated fixtures for dual.ps1 and manager.cjs. No Java process is launched.
$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$panel="$w\panel"
$desk=Join-Path $env:USERPROFILE 'Desktop\сервер'
if(!(Select-String -Quiet -LiteralPath "$desk\eula.txt" -Pattern '^eula=true$')){throw 'First accept the Minecraft EULA locally.'}
$lab=Join-Path $PSScriptRoot 'lab'
if(Test-Path -LiteralPath $lab){throw 'Use an empty QA workspace.'}
$null=New-Item -ItemType Directory -Path $lab
function Invoke-Backend([object[]]$Requests) {
    $old=$env:LOCALAPPDATA
    $env:LOCALAPPDATA=$lab
    try {
        $OutputEncoding=[Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding=$OutputEncoding
        $Requests | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 10 } | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" | ForEach-Object { try { ConvertFrom-Json -InputObject $_ } catch { Write-Host $_ } }
    } finally { $env:LOCALAPPDATA=$old }
}

foreach ($index in 1,2) {
    $target=Join-Path $lab "local$index"
    $null=New-Item -ItemType Directory -Path $target
    Copy-Item -LiteralPath "$desk\server.jar" -Destination $target
    Copy-Item -LiteralPath "$desk\eula.txt" -Destination $target
    [IO.File]::WriteAllLines("$target\server.properties",@('server-ip=127.0.0.1',"server-port=2567$index",'max-players=4','view-distance=3','simulation-distance=3','online-mode=true','motd=Isolated local copy'),[Text.Encoding]::ASCII)
    $info=Invoke-Backend @(@{op='inspect';path=$target})
    if(!$info.ok -or $info.data.server.version -ne '26.4'){throw 'Expected a Vanilla 26.4 server.jar.'}
    $result=Invoke-Backend @(@{op='attach';path=$target;name="Lab $index";heap=2;core='Vanilla'})
    if(!$result.ok){throw $result.error}
    Write-Output "Lab $index ready"
}
