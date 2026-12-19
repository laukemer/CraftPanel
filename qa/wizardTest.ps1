param([switch]$Network,[switch]$Content,[switch]$Forge)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\panel\Wizard.ps1"
$base=Join-Path $PSScriptRoot ('wizard-test-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$null=New-Item -ItemType Directory -Path $base
function Assert-Wizard($Value,[string]$Message) { if (!$Value) { throw $Message } }
$all=@(Get-WizardTemplates)
Assert-Wizard ($all.Count -eq 14) 'Expected 13 templates and custom'
foreach ($tpl in $all) {
    $q=@{template=$tpl.id;name='Ваниль $1';version='26.4';core=$tpl.core;heap=$tpl.heap;port=25678;players=20;seed='Привет=мир';diff='normal';game='survival';world='normal';view=10;sim=6;spawn=16;idle=0;opLevel=4;
        pvp=$false;whitelist=$false;hardcore=$false;structures=$true;flight=$false;forceMode=$false;localOnly=$true;hidden=$false;installJava=$false;allowBeta=$false}
    if($tpl.versions){$q.version=$tpl.versions[0]}
    if($tpl.pack){$q.world='flat';$q.structures=$false;$q.spawn=0}
    $temp=Join-Path $base $tpl.id
    $null=New-Item -ItemType Directory -Path $temp
    $a=Test-WizardRequest $q
    Write-WizardConfig $temp $q $a
    Assert-Wizard ((Get-Content "$temp\server.properties") -contains 'server-ip=127.0.0.1') 'Invalid binding'
    if ($tpl.pack) { Assert-Wizard (Test-Path "$temp\world\datapacks\craftpanel_island\data\craftpanel\function\setup.mcfunction") 'Island not created' }
}
Write-Output '14 settings presets generated'
$bad=0
foreach ($key in 'port','name','view','game','version','core','pvp') {
  $invalid=$q.Clone();$invalid[$key]="bad$([char]10)motd=unsafe"
  try { $null=Test-WizardRequest $invalid } catch { $bad++ }
}
try {$null=New-WizardServer $q $base} catch { if ($_.Exception.Message -like '*EULA*') { $bad++ } }
Assert-Wizard ($bad -eq 8) 'Invalid data accepted'
Write-Output '8/8 invalid requests rejected'
foreach ($group in 'Vanilla','Fabric','Forge') {
    if (!$Network -or ($group -eq 'Forge' -and !$Forge)) { continue }
    $folder=Join-Path $base $group
    $null=New-Item -ItemType Directory -Path $folder
    $files=Get-WizardCore '26.4' $group ''
    $java=WizardGetJava -Major 25
    Install-WizardCore $folder $group '26.4' $java $files
    Assert-Wizard (!(Test-Path "$folder\eula.txt")) 'EULA modified by installer'
    $entry=if ($files.argFile) { $files.argFile } else { $files.jar }
    Assert-Wizard (Test-Path "$folder\$entry") 'Server missing'
    Write-Output "Installed $group 26.4 $entry"
    if ($Content -and $group -eq 'Fabric') {
        . "$PSScriptRoot\..\panel\Content.ps1"
        $null=Install-ContentBundle -ServerRoot $folder -GameVersion '26.4' -ServerCore 'Fabric' -Projects @('fabric-api','lithium','ferrite-core')
        $mods=Get-ChildItem "$folder\mods" -Filter '*.jar'
        Assert-Wizard ($mods.Count -ge 3) 'Incomplete bundle'
        Write-Output "$($mods.Count) mods installed"
    }
}
Write-Output $base
