param([switch]$Online)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$base=Join-Path $PSScriptRoot ('crossplay-test-'+[guid]::NewGuid().ToString('N'))
$env:LOCALAPPDATA=$base
$env:CRAFT_MODE='managed'
. "$PSScriptRoot\..\panel\Library.ps1"
. "$PSScriptRoot\..\panel\Content.ps1"
. "$PSScriptRoot\..\panel\Crossplay.ps1"
function Assert-Rejection($argsMap,[string]$message){
    try {$null=Invoke-Crossplay $argsMap}
    catch {if($_.Exception.Message -like "*$message*"){return};throw}
    throw "Не получен отказ $message"
}
foreach ($platform in 'Fabric','Paper') {
    $Core=$platform
    $Version=if ($Core -eq 'Fabric') {'26.3'} else {'1.21.1'}
    $Server=@{major=25;core=$Core}
    $ServerPort=35523
    $LevelName='world'
    $env:CRAFT_PATH=Join-Path $base $Core
    . "$PSScriptRoot\..\panel\native\Common.ps1"
    Initialize-McFolder
    $cp=New-ContentContext $Root $Version $Core
    [IO.File]::WriteAllText("$State\engine.json",'{"build":"0.19.5"}')
    [IO.File]::WriteAllText("$Root\server.properties",'online-mode=true')
    $req=@{op='crossplayInstall';proof='X';port=35525;address='0.0.0.0'}
    Assert-Rejection $req 'Подтвердите'
    $req.confirm='BEDROCK_LAN'
    Assert-Rejection $req 'частный адрес'
    $req.address=@(Get-CrossplayAddresses)[0]
    if (!$req.address) {throw 'No private IPv4 address'}
    [IO.File]::WriteAllText("$Root\server.properties",'online-mode=false')
    Assert-Rejection $req 'online-mode'
    [IO.File]::WriteAllText("$Root\server.properties",'online-mode=true')
    Write-Output "$Core guards OK"
    if (!$Online) {continue}
    $check=Invoke-Crossplay @{op='crossplayCheck'}
    Write-Output ($check.files -join ', ')
    $req.proof=$check.proof
    $null=Invoke-Crossplay $req
    $yaml=Read-MetaText (Get-ContentPath $check.config)
    if ($yaml -notmatch 'auth-type: floodgate' -or $yaml -notmatch 'stun-discovery: false' -or !$yaml.Contains($req.address) -or $yaml.Contains('0.0.0.0')) {throw 'Config check failed'}
    if (@(Get-ChildItem (Get-ContentPath $cp.folder) -File -Filter '*.jar').Count -ne 3) {throw 'Missing jars'}
    Assert-Rejection $req 'Обнаружен'
    $null=Invoke-ContentOperation @{op='contentRollback'}
    if ([IO.File]::Exists((Get-ContentPath $check.config)) -or @(Get-ChildItem (Get-ContentPath $cp.folder) -File -Filter '*.jar').Count) {throw 'Rollback failed'}
    Write-Output "$Core install + rollback OK"
}
