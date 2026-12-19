$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\..\panel\Content.ps1"
$Root=(New-Item -ItemType Directory -Path "$PSScriptRoot\content-$([guid]::NewGuid().ToString('N').Substring(0,7))").FullName
$Version='26.4';$Core='Fabric'
function Enter-McLock {[IO.File]::Open("$Root\qa.lock",'OpenOrCreate','ReadWrite','None')}
try{
$v=(Invoke-ContentOperation @{op='contentDetails';source='modrinth';project='lithium'}).releases
if($v.Count -lt 2){throw 'Need old release'}
$old=$v[1];$latest=$v[0]
Invoke-ContentOperation @{op='contentInstall';source='modrinth';project='lithium';release=$old.rel}
$rel='mods/'+$old.name
$update=Invoke-ContentOperation @{op='contentCheck';file=$rel}
if($update.rel -ne $latest.rel){throw 'No update'}
Invoke-ContentOperation @{op='contentUpgrade';file=$rel;release=$update.rel}
$latestPath=Join-Path $Root ('mods/'+$latest.name)
if(!(Test-Path -LiteralPath $latestPath)){throw 'Missing upgraded file'}
$info=Invoke-ContentOperation @{op='contentCheck';file=('mods/'+$latest.name)}
if (!$info.current){throw 'Version mismatch'}
Invoke-ContentOperation @{op='contentRollback'}
if(!(Test-Path -LiteralPath "$Root\$rel") -or (Test-Path -LiteralPath $latestPath)){throw 'Rollback failed'}
'UPDATE/RESTORE OK'
$cp=New-ContentContext $Root $Version $Core
Read-ContentInventory
Start-ContentBatch
$temp=New-ContentScratch
[IO.File]::WriteAllText($temp,'rollback test')
Add-ContentWrite 'config/first.json' $temp $null
$temp=New-ContentScratch
[IO.File]::WriteAllText($temp,'rollback test')
Add-ContentWrite 'config/second.json' $temp $null
[IO.File]::Delete($temp)
$failed=$false
try{Complete-ContentBatch}catch{$failed=$true; $_.Exception.Message}
if (!$failed -or (Test-Path -LiteralPath "$Root\config\first.json")){throw 'Injected transaction failure not handled'}
'INJECTED FAILURE REVERTED'
$blocked=$false
try{Get-ContentHttp 'http://example.org/blocked'}catch{$blocked=$true}
if(!$blocked){throw 'HTTP transport allowed'}
'HTTP BLOCKED'
}catch{$_.Exception.Message;$_.ScriptStackTrace;exit 1}
