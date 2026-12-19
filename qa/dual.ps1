$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$panel="$w\panel"
function Invoke-Backend([object[]]$Requests,[switch]$Production) {
    $old=$env:LOCALAPPDATA
    if(!$Production){$env:LOCALAPPDATA="$w\qa\lab"}
    try {
        $OutputEncoding=[Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding=$OutputEncoding
        $Requests | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 10 } | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" | ForEach-Object { try { ConvertFrom-Json -InputObject $_ } catch { Write-Host $_ } }
    } finally { $env:LOCALAPPDATA=$old }
}

function Test-Request($sid,$op,$argsForReq=@{}){
    $resp=Invoke-Backend @(@{op=$op;sid=$sid}+$argsForReq)
    if (!$resp.ok){throw "Ошибка $op $($resp.error)"}
    Write-Host "OK $op"
    return $resp.data
}
$entries=(Invoke-Backend @(@{op='library'})).data.entries
$ids=@(1,2|ForEach-Object {$expected="$w\qa\lab\local$_";($entries | Where-Object path -eq $expected).id})
if ($ids.Count -ne 2 -or !$ids[0] -or !$ids[1]){throw 'Wrong test folders'}
try{
    foreach ($sid in $ids){Test-Request $sid 'start'}
    $s1=Test-Request $ids[0] 'state'
    $s2=Test-Request $ids[1] 'state'
    if(!$s1.ready -or !$s2.ready -or $s1.javaPid -eq $s2.javaPid){throw 'Not ready'}
    Write-Host "Both servers ready $($s1.address) and $($s2.address)"
    $null=Test-Request $ids[0] 'command' @{session=$s1.session;text='say Привет только первому'}
    $null=Test-Request $ids[1] 'command' @{session=$s2.session;text='time query minecraft:day'}
    $invalid=Invoke-Backend @(@{op='command';sid=$ids[1];session=$s1.session;text='help'})
    if($invalid.ok){throw 'Session mismatch'}
    $first=Test-Request $ids[0] 'state'
    $second=Test-Request $ids[1] 'state'
    if(!($first.log -match 'Привет') -or ($second.log -match 'Привет')){throw 'Command isolation'}
    if(!($second.log -match 'Timeline minecraft:day is at \d+') -or ($first.log -match 'Timeline minecraft:day is at \d+')){throw 'Wrong or missing time query response'}
    Write-Output 'Timeline response verified for second server only'
    Test-Request $ids[0] 'restart' @{confirm=$s1.session}
}finally{
    foreach ($sid in $ids){
        $cur=Test-Request $sid 'state'
        if ($cur.running){Test-Request $sid 'stop' @{confirm=$cur.session}}
    }
}
Test-Request $ids[1] 'backup'
$name=(Test-Request $ids[1] 'catalog').backups[0].name
Test-Request $ids[1] 'verify' @{name=$name}
Test-Request $ids[1] 'restore' @{name=$name;confirm=$name}
