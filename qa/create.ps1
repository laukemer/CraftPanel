$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$panel="$w\panel"
$desk=Join-Path $env:USERPROFILE 'Desktop\сервер'
function Invoke-Backend([object[]]$Requests,[switch]$Production) {
    $old=$env:LOCALAPPDATA
    if(!$Production){$env:LOCALAPPDATA="$w\qa\lab"}
    try {
        $OutputEncoding=[Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding=$OutputEncoding
        $Requests | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 10 } | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" | ForEach-Object { try { ConvertFrom-Json -InputObject $_ -Depth 40 } catch { Write-Host $_ } }
    } finally { $env:LOCALAPPDATA=$old }
}

if(!(Select-String -Quiet -LiteralPath "$desk\eula.txt" -Pattern '^eula=true$')){throw 'No local EULA acceptance'}
$testPath=Join-Path "$w\qa\lab" ('create-'+[guid]::NewGuid().ToString('N').Substring(0,5))
$null=New-Item $testPath -ItemType Directory
$checked=Invoke-Backend @(@{op='wizardCheck';version='26.4';core='Fabric'})
if(!$checked.ok){throw $checked.error}
$req=@{op='wizardCreate';job=[guid]::NewGuid().ToString('N');path=$testPath;name='Isolated 26.4';template='fast';version='26.4';core='Fabric';heap=3;port=25675;players=5;seed='1821';diff='normal';game='survival';world='normal';view=6;sim=4;spawn=16;idle=0;opLevel=4;pvp=$false;whitelist=$true;hardcore=$false;structures=$true;flight=$false;forceMode=$false;localOnly=$true;hidden=$false;installJava=$false;allowBeta=$false;major=$checked.data.major;build=$checked.data.build;motd='Test';eula=$true}
$res=Invoke-Backend @($req)
if(!$res.ok){throw $res.error}
if($res.data.path -ne $testPath){throw 'Wrong return value'}
Write-Host "Created $($res.data.core) $($res.data.version)"
$info=$res.data
$rec=Invoke-Backend @(@{op='attach';path=$info.path;version=$info.version;core=$info.core;name=$info.name;heap=$info.heap;jar=$info.jar})
if(!$rec.ok){throw $rec.error}
$sid=$rec.data.id
Write-Host "Registered $sid"
$details=Invoke-Backend @(@{op='catalog';sid=$sid},@{op='contentList';sid=$sid})
if(!$details[0].ok -or !$details[1].ok){throw $details.error}
Write-Host "Detected $($details[0].data.mods.Count) mods, content $($details[1].data.items.Count)"
try {
    $out=Invoke-Backend @(@{op='start';sid=$sid})
    if(!$out.ok){throw $out.error}
    $out.data
    $state=(Invoke-Backend @(@{op='state';sid=$sid})).data
    if(!$state.ready -or $state.address -ne '127.0.0.1:25675'){throw 'Not ready'}
    $q=Invoke-Backend @(@{op='command';sid=$sid;session=$state.session;text='gamerule pvp'})
    if(!$q.ok){throw $q.error}
    Start-Sleep -Seconds 1
    Get-Content -LiteralPath "$testPath\logs\latest.log" -Tail 6
} finally {
    $state=(Invoke-Backend @(@{op='state';sid=$sid})).data
    if($state.running){$result=Invoke-Backend @(@{op='stop';sid=$sid;confirm=$state.session});if(!$result.ok){throw $result.error};$result.data}
}
