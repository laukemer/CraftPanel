param([Parameter(Mandatory)][string]$ServerJar,[Parameter(Mandatory)][string]$Java,[switch]$AcceptedEula,[switch]$Bedrock)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$base=Join-Path $PSScriptRoot 'net22-lab'
$panel=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
if(!$AcceptedEula){throw 'Only run after accepting the Minecraft EULA'}
if((Get-FileHash -LiteralPath $ServerJar).Hash -ne '1B7108022D738AA558AE4834CC361F9FC0082F63B9D4962F21B191866E62465D'){throw 'Use Mojang 26.4'}
if((Test-Path -LiteralPath $base) -and ((Get-ChildItem -LiteralPath $base -Force) -or ([IO.File]::GetAttributes($base) -band 1024))){throw 'Start with an empty isolated QA folder'}
$env:LOCALAPPDATA=$base
$Root=Join-Path $base 'sandbox'
$env:CRAFT_PATH=$Root
$env:CRAFT_MODE='managed'
. "$panel\Library.ps1"
$Server=@{id=[guid]::NewGuid().ToString('N');core='Vanilla';name='Network QA';legacy=$false;version='26.4';java=$Java;major=25;heap=2;port=45433;path=$Root;jar='server.jar'}
. "$panel\native\Common.ps1"
. "$panel\Network.ps1"
Initialize-Network
Initialize-McFolder
Copy-Item -LiteralPath $ServerJar -Destination "$Root\server.jar"
Save-McText "$Root\server.properties" "server-ip=127.0.0.1`nserver-port=45433`nonline-mode=true`nview-distance=3`nsimulation-distance=3`nlevel-type=flat`nmax-players=2`nenable-rcon=false`nenable-status=true`nenable-query=false`nlog-ips=false`n"
Save-McText "$Root\eula.txt" 'eula=true'
Save-McText "$Root\.craftpanel\engine.json" '{"cpu":3}'
Save-Registered $Server
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$archive=Join-Path $base 'frp.zip'
Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/fatedier/frp/releases/download/v0.72.1/frp_0.72.1_windows_amd64.zip' -OutFile $archive
if((Get-FileHash -LiteralPath $archive).Hash -ne 'a84999c49c57a6a984b294b569b4432529a526d3772e213da21eb8a2802f4e25'){throw 'FRP hash mismatch'}
$zip=[IO.Compression.ZipFile]::OpenRead($archive)
try{[IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('frp_0.72.1_windows_amd64/frps.exe'),"$base\frps.exe")}finally{$zip.Dispose()}
foreach($m in 'frp','playit','ngrok'){
    Install-NetBinary $m
    Assert-NetBinary (Get-NetBinary $m) $m
    Write-Output "verified $m"
}
if($Bedrock){
$homeNet=$NetHome

$env:LOCALAPPDATA="$base\pm-qa"
. "$panel\Library.ps1"
. "$panel\Wizard.ps1"
$dir=Join-Path $env:LOCALAPPDATA 'sandbox'
$null=New-Item $dir -ItemType Directory
$core='PocketMine-MP'
$result=Get-EngineChoices @{core=$core;version='1.26.30'}
$game='1.26.30'
if(!$game){throw 'No PocketMine-MP versions'}
$f=Get-WizardCore $game $core
"Installing PocketMine-MP $game $($f.build)"
Install-EngineNative $dir $core $f
$env:LOCALAPPDATA="$base\pm-qa"
. "$panel\Library.ps1"
$Root=Join-Path $env:LOCALAPPDATA 'sandbox'
$env:CRAFT_PATH=$Root
$env:CRAFT_MODE='managed'
$Server=@{id=[guid]::NewGuid().ToString('N');core='PocketMine-MP';name='Network QA UDP';legacy=$false;version='1.26.30';java="$Root\bin\php\php.exe";heap=2;port=45433;path=$Root;jar='PocketMine-MP.phar'}
. "$panel\native\Common.ps1"
. "$panel\Network.ps1"
Initialize-Network
Initialize-McFolder
Copy-Item -LiteralPath "$homeNet\frpc.exe" -Destination "$NetHome\frpc.exe"
Protect-NetSecret frpHash (Get-FileHash -LiteralPath "$NetHome\frpc.exe").Hash
Save-McText "$Root\server.properties" "server-ip=127.0.0.1`nserver-ipv6=::1`nenable-ipv6=false`nserver-port=45433`nonline-mode=true`nview-distance=3`nlevel-type=FLAT`nmax-players=2`nenable-rcon=false`nenable-query=false`n"
Save-McText "$Root\eula.txt" 'eula=true'
Save-McText "$Root\pocketmine.yml" @"
settings:
  language: eng
  async-workers: 2
network:
  upnp-forwarding: false
auto-updater:
  enabled: false
auto-report:
  enabled: false
anonymous-statistics:
  enabled: false
"@
Save-Registered $Server
}
