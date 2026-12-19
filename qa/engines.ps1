$ErrorActionPreference='Stop'
$rootDir=Split-Path -Parent $PSScriptRoot
$ProgressPreference='SilentlyContinue'
$base=Join-Path $PSScriptRoot 'engines-test'
$env:LOCALAPPDATA=$base
. "$rootDir\panel\Library.ps1"
. "$rootDir\panel\Wizard.ps1"
foreach($core in 'Bedrock','PocketMine-MP','BungeeCord','Quilt','Sponge','PowerNukkitX'){
    try{
        $game=@{Bedrock='1.26.71';'PocketMine-MP'='1.26.30';BungeeCord='26.4';Quilt='1.21.1';Sponge='26.4';PowerNukkitX='1.26.70'}[$core]
        $dir=Join-Path $base $core
        $result=Get-EngineChoices @{core=$core;version=$game}
        Write-Host "$core options $($result.builds.Count) $($result.versions -join ',')"
        $f=Get-WizardCore $game $core
        $rq=@{name='Test';version=$game;core=$core;port=25711;players=20;backends=@(25601,25602);heap=2;major=$f.major;localOnly=($core -ne 'Bedrock');game='survival';diff='normal';view=10;sim=8;whitelist=$true}
        if(!(Test-Path -LiteralPath $dir)){
            $null=New-Item $dir -ItemType Directory
            Install-WizardCore $dir $core $game (WizardGetJava -Major 25) $f
        }
        Write-WizardConfig $dir $rq @{}
        Save-EngineDescriptor $dir $rq $f
        $s=Inspect-Server $dir @{core=$core;version=$game;jar=$f.jar}
        Write-Host "$core $($f.build) $($s.core) $($s.jar) $($s.major): $($s.port)"
    }catch{Write-Host "$core FAILED $($_.Exception.Message) $($_.ScriptStackTrace)"}
}
