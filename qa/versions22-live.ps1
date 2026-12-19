param([string]$Contact='',[string]$Core='Vanilla',[string]$Game='26.4.1',[int]$BuildIndex=0,[int]$Port=25893)
$ErrorActionPreference='Stop'
$rootDir=Split-Path -Parent $PSScriptRoot
$panel="$rootDir\panel"
$testHome=Join-Path $PSScriptRoot 'versions22-lab'
if(!(Select-String -Quiet -LiteralPath "$env:USERPROFILE\Desktop\сервер\eula.txt" -Pattern '^eula=true$')){throw 'No local EULA acceptance'}
$env:JAVA_HOME=Join-Path $env:LOCALAPPDATA 'CraftPanel\Java\21'
$env:LOCALAPPDATA=$testHome
function Send-WizardTest($Request) {
    $OutputEncoding=[Text.UTF8Encoding]::new($false)
    [Console]::OutputEncoding=$OutputEncoding
    $answer=$Request|ConvertTo-Json -Compress -Depth 10| & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1" |ConvertFrom-Json
    if(!$answer.ok){throw "Operation $($Request.op) failed $($answer.error)"}
    $answer.data
}
$testPath=Join-Path $testHome ('game-'+[guid]::NewGuid().ToString('N').Substring(0,5))
$null=New-Item $testPath -ItemType Directory
$choices=Send-WizardTest @{op='wizardBuilds';version=$Game;core=$Core;contact=$Contact;exact=$true}
$build=$choices.builds[$BuildIndex].build
if(!$build -or $choices.version -ne $Game){throw 'Missing build'}
$check=Send-WizardTest @{op='wizardCheck';version=$Game;core=$Core;contact=$Contact;pickedBuild=$build}
if($check.build -cne $build){throw 'Selected a different build'}
$create=@{op='wizardCreate';job=[guid]::NewGuid().ToString('N');path=$testPath;name="QA $Core $Game";template='custom';version=$Game;core=$Core;contact=$Contact;heap=2;port=$Port;players=2;seed='1821';diff='normal';game='survival';world='normal';view=4;sim=3;spawn=16;idle=0;opLevel=4;pvp=$true;whitelist=$true;hardcore=$false;structures=$true;flight=$false;forceMode=$false;localOnly=$true;hidden=$false;installJava=$false;allowBeta=$false;major=$check.major;build=$build;motd='Test';eula=$true;cpu=3}
$info=Send-WizardTest $create
$desc=Get-Content -LiteralPath "$testPath\.craftpanel\engine.json" -Raw |ConvertFrom-Json
if($desc.build -cne $build -or $desc.game -cne $Game){throw 'Incorrect engine descriptor'}
$rec=Send-WizardTest @{op='attach';path=$info.path;version=$info.version;core=$info.core;name=$info.name;heap=$info.heap;jar=$info.jar}
$sid=$rec.id
if($rec.major -ne $check.major -or $rec.version -cne $Game){throw 'Incorrect JVM or game version'}
"Created $Core $Game build $build Java $($check.major) in $([IO.Path]::GetFileName($testPath))"
try {
    Send-WizardTest @{op='start';sid=$sid}
    $state=Send-WizardTest @{op='state';sid=$sid}
    if(!$state.ready -or $state.address -ne "127.0.0.1:$Port"){throw 'Not ready'}
    $lines=Get-Content -Encoding UTF8 -LiteralPath "$testPath\logs\latest.log"
    if(!($lines|Select-String -SimpleMatch "Starting minecraft server version $Game")){throw 'Unexpected Minecraft launch version'}
    if($Core -eq 'Paper' -and !($lines|Select-String -SimpleMatch "$Game-$build")){throw 'Unexpected Paper build'}
    if($Core -eq 'Fabric' -and !($lines|Select-String -SimpleMatch "Fabric Loader $build")){throw 'Unexpected Fabric Loader version'}
    $lines|Select-String -Pattern "Starting minecraft server version|Fabric Loader |This server is running Paper"|ForEach-Object Line
}finally{
    $state=Send-WizardTest @{op='state';sid=$sid}
    if($state.running){Send-WizardTest @{op='stop';sid=$sid;confirm=$state.session}}
}
