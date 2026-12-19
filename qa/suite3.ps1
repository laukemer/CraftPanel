$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$panel="$w\panel"
function Invoke-Backend([object[]]$Requests,[switch]$Production) {
    $old=$env:LOCALAPPDATA
    if(!$Production){$env:LOCALAPPDATA="$w\qa\lab"}
    try {
        $OutputEncoding=[Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding=$OutputEncoding
        $Requests | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 10 } | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" | ForEach-Object { try { ConvertFrom-Json -InputObject $_ -Depth 40 } catch { Write-Host $_ } }
    } finally { $env:LOCALAPPDATA=$old }
}
$sid=((Invoke-Backend @(@{op='library'})).data.entries|Where-Object path -eq "$w\qa\lab\local1").id
if(!$sid){throw 'Missing fixture'}
function Invoke-Check([string]$op,$props=@{},[switch]$fail){
    $out=Invoke-Backend @(@{op=$op;sid=$sid}+$props)
    if([bool]$out.ok -eq $fail.IsPresent){throw "Unexpected $op $($out.error)"}
    Write-Host "OK $op denied=$fail"
    return $out.data
}
$cat=Invoke-Check 'catalog'
if(!$cat.backups.Count){
    $null=Invoke-Check 'backup'
    $cat=Invoke-Check 'catalog'
}
$name=$cat.backups[0].name
$null=Invoke-Check 'verify' @{name=$name}
$null=Invoke-Check 'vaultDelete' @{names=@($name)} -fail
$null=Invoke-Check 'vaultRename' @{name=$name;label='../../bad'} -fail
$null=Invoke-Check 'vaultRename' @{name=$name;label='Контрольный мир'}
$name='MC264-Контрольный мир.zip'
$target=Join-Path "$w\qa\lab" ('export-'+[guid]::NewGuid().ToString('N').Substring(0,6))
$null=New-Item $target -ItemType Directory
$null=Invoke-Check 'vaultExport' @{name=$name;exportPath=$target}
$null=Invoke-Check 'vaultImport' @{zipPath="$target\$name"}
$broken="$target\bad.zip"
[IO.File]::Copy("$target\$name",$broken)
$stream=[IO.File]::Open($broken,'Open','ReadWrite','None')
try{$stream.Position=512;$b=$stream.ReadByte();$stream.Position=512;$stream.WriteByte($b -bxor 80)}finally{$stream.Dispose()}
$null=Invoke-Check 'vaultImport' @{zipPath=$broken} -fail
$null=Invoke-Check 'backupClone' @{zipPath="$target\$name";confirm='IMPORT';path=$target} -fail
$folder=Join-Path $target 'fresh'
$null=New-Item $folder -ItemType Directory
$null=Invoke-Check 'backupClone' @{zipPath="$target\$name";confirm='IMPORT';path=$folder}
if(!(Test-Path "$folder\server.properties")){throw 'Clone missing properties'}
$null=Invoke-Check 'restore' @{name=$name;confirm=$name}
$copy=Invoke-Check 'catalog'
if($copy.backups.Count -ne ($cat.backups.Count+2)){throw 'Backup before restore missing'}
$null=Invoke-Check 'vaultDelete' @{names=@($name,($copy.backups|Where-Object name -like 'MC264-import-*').name);confirm='DELETE'}
$null=Invoke-Check 'vaultSettings' @{folder=$target;protect=$true;compression='Optimal';keep=2}
$null=Invoke-Check 'scheduleSave' @{backupAt=(Get-Date -Format 'HH:mm');startAt='';commandAt='';restart=$false;local=$true;confirm='SCHEDULE'}
$null=Invoke-Check 'scheduleTick'
$null=Invoke-Check 'scheduleTick'
if((Invoke-Check 'catalog').backups.Count -ne 1){throw 'Scheduler duplicate/missed'}
$null=Invoke-Check 'vaultSettings' @{folder='';protect=$true;compression='Fastest';keep=7}
$null=Invoke-Check 'fileList' @{relative='../'} -fail
$null=Invoke-Check 'fileRead' @{relative='server.properties'} -fail
[IO.File]::WriteAllText("$w\qa\lab\local1\demo.json",'{"playing":true}')
$f=Invoke-Check 'fileRead' @{relative='demo.json'}
$null=Invoke-Check 'fileSave' @{relative='demo.json';text='bad';hash=$f.hash} -fail
$null=Invoke-Check 'fileSave' @{relative='demo.json';text='{"ok":1}';hash=$f.hash}
$null=Invoke-Check 'fileSave' @{relative='demo.json';text='{"ok":2}';hash=$f.hash} -fail
$null=Invoke-Check 'netStatus'
$null=Invoke-Check 'netControl' @{confirm=''} -fail
$null=Invoke-Check 'netPublic' @{confirm=''} -fail
