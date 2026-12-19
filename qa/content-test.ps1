param([string]$Source='modrinth',[string]$Slug='lithium',[string]$Game='26.4',[string]$Loader='Fabric',[switch]$Template,[switch]$Pack)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\..\panel\Content.ps1"
$Root=(New-Item -ItemType Directory -Path "$PSScriptRoot\content-$([guid]::NewGuid().ToString('N').Substring(0,7))").FullName
$Version=$Game
$Core=$Loader
function Enter-McLock { [IO.File]::Open("$Root\qa.lock",'OpenOrCreate','ReadWrite','None') }
function Test-State([bool]$ok,[string]$message) {
    if (!$ok) {throw $message}
    Write-Host "OK $message"
}
try {
    Write-Host "$Source $Slug $Game $Core $Root"
    $start=Get-Date
    if ($Template) {
        Install-ContentBundle -ServerRoot $Root -ServerCore $Core -GameVersion $Version -Projects ($Slug.Split(','))
    } else {
        $kind=if ($Pack) {'pack'} else {'mod'}
        $items=(Invoke-ContentOperation @{op='contentSearch';source=$Source;query=$Slug;kind=$kind}).items
        Test-State ($items.Count -gt 0) "Search result $($items.Count)"
        $meta=$items[0]
        $rel=(Invoke-ContentOperation @{op='contentDetails';source=$Source;project=$meta.id}).releases
        Test-State ($rel.Count -gt 0) "Release $($rel[0].name)"
        Invoke-ContentOperation @{op='contentInstall';source=$Source;project=$meta.id;release=$rel[0].rel}
    }
    $list=Invoke-ContentOperation @{op='contentList'}
    Test-State ($list.items.Count -gt 0 -and $list.canUndo) "Inventory $($list.items.Count)"
    $first=$list.items[0].file
    if ($list.items.Count -eq 1) {
        Invoke-ContentOperation @{op='contentManage';action='off';file=$first}
        Test-State ([IO.File]::Exists("$Root\$first.disabled")) 'Disable'
        Invoke-ContentOperation @{op='contentManage';action='on';file="$first.disabled"}
        Test-State ([IO.File]::Exists("$Root\$first")) 'Enable'
        Invoke-ContentOperation @{op='contentManage';action='remove';file=$first}
        Test-State (![IO.File]::Exists("$Root\$first")) 'Remove'
        Invoke-ContentOperation @{op='contentRollback'}
        Test-State ([IO.File]::Exists("$Root\$first")) 'Restore'
        Invoke-ContentOperation @{op='contentRollback'}
        Invoke-ContentOperation @{op='contentRollback'}
    }
    Invoke-ContentOperation @{op='contentRollback'}
    Test-State ((Invoke-ContentOperation @{op='contentList'}).items.Count -eq 0) 'Full revert'
    $cp=New-ContentContext $Root $Game $Loader
    foreach($bad in 'mods/../test.jar','config/../server.properties','tools/X.jar','mods/C:\file.jar','config/a.exe','mods/CON.jar','mods/x:abc.jar') {
        $blocked=$false
        try {Test-ContentTarget $bad} catch {$blocked=$true}
        Test-State $blocked "Refuse $bad"
    }
    (Get-Date)-$start | Select-Object TotalSeconds
} catch {$_.Exception.Message; $_.ScriptStackTrace; exit 1}
