$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$desk="$env:USERPROFILE\Desktop\сервер"
$area=Join-Path $PSScriptRoot 'lab'
$testDir=Join-Path $area 'originalTest'
$panel=Join-Path $area 'legacyApp'
if (Test-Path $testDir){throw 'Use a fresh test directory.'}
$null=New-Item $testDir -ItemType Directory
Copy-Item -LiteralPath "$w\panel" -Destination $panel -Recurse
foreach($file in 'runtime','libraries','mods','config','server.jar','fabric-server-launch.jar','fabric-server-launcher.properties','eula.txt','server.properties','versions'){
    Copy-Item -LiteralPath "$desk\$file" -Destination $testDir -Recurse
}
$null=New-Item "$testDir\tools" -ItemType Directory
foreach($file in 'guard','versions.json','PanelProfiles.ps1'){
    Copy-Item -LiteralPath "$desk\tools\$file" -Destination "$testDir\tools" -Recurse
}
Copy-Item -LiteralPath "$area\local1\world" -Destination $testDir -Recurse
Get-ChildItem -LiteralPath $panel -File -Recurse -Filter *.ps1|ForEach-Object {[IO.File]::WriteAllText($_.FullName,[IO.File]::ReadAllText($_.FullName).Replace('25565','25676'),[Text.UTF8Encoding]::new($true))}
[IO.File]::WriteAllText("$testDir\server.properties",([IO.File]::ReadAllText("$testDir\server.properties") -replace 'server-ip=.*','server-ip=127.0.0.1' -replace 'server-port=.*','server-port=25676'),[Text.UTF8Encoding]::new($false))
function Invoke-Backend([object[]]$Requests,[switch]$Production) {
    $old=$env:LOCALAPPDATA
    if(!$Production){$env:LOCALAPPDATA="$w\qa\lab"}
    try {
        $OutputEncoding=[Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding=$OutputEncoding
        $Requests | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 10 } | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" | ForEach-Object { try { ConvertFrom-Json -InputObject $_ -Depth 40 } catch { Write-Host $_ } }
    } finally { $env:LOCALAPPDATA=$old }
}

$entry=Invoke-Backend @(@{op='attach';path=$testDir})
if (!$entry.ok -or !$entry.data.legacy -or $entry.data.path -ne $testDir){throw "Wrong legacy fixture $($entry.error)"}
$sid=$entry.data.id
try{
    $launch=Invoke-Backend @(@{op='start';sid=$sid;mode='BALANCED';local=$true})
    if(!$launch.ok){throw $launch.error}
    $launch.data
    $s=(Invoke-Backend @(@{op='state';sid=$sid})).data
    if(!$s.ready -or $s.address -ne '127.0.0.1:25676'){throw 'Not ready'}
    $checks=Invoke-Backend @(@{op='command';sid=$sid;session=$s.session;text='say Новая панель'},@{op='stats';sid=$sid},@{op='settings';sid=$sid;values=@{motd='bad'}})
    if(!$checks[0].ok -or !$checks[1].ok -or $checks[2].ok){throw 'Legacy routing'}
    Start-Sleep -Seconds 1
    $log=Get-Content -LiteralPath "$testDir\logs\latest.log" -Tail 36
    if (!($log -match 'Новая панель')){throw 'Controller did not send command'}
    Write-Output 'Legacy profile, session, UTF-8 commands, statistics and lock verified'
} finally {
    $s=(Invoke-Backend @(@{op='state';sid=$sid})).data
    if($s.running){$result=Invoke-Backend @(@{op='stop';sid=$sid;confirm=$s.session});if(!$result.ok){throw $result.error};$result.data}
}
