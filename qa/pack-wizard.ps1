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
function Ask-QA($body){
    $x=Invoke-Backend @($body)
    if(!$x.ok){throw "Ошибка $($body.op) $($x.error)"}
    return $x.data
}
$pack=Ask-QA @{op='packInspect';pack=@{source='modrinth';project='2wkV8mHp';versionId='dN9OOTOB'}}
if($pack.version -ne '26.3' -or $pack.core -ne 'Fabric'){throw 'Unexpected project details'}
$checked=Ask-QA @{op='wizardCheck';version=$pack.version;core=$pack.core;pickedBuild=$pack.pickedBuild}
if($checked.build -ne $pack.pickedBuild){throw 'Wrong Fabric version'}
$req=@{op='wizardCreate';job=[guid]::NewGuid().ToString('N');path=$testPath;name='Server Optimization QA';template='custom';version=$pack.version;core=$pack.core;heap=4;minHeap=2;port=25677;players=5;seed='1821';diff='normal';game='survival';world='normal';view=6;sim=4;spawn=16;idle=0;opLevel=4;pvp=$true;whitelist=$true;hardcore=$false;structures=$true;flight=$false;forceMode=$false;localOnly=$true;hidden=$false;installJava=$false;allowBeta=$false;major=$checked.major;build=$checked.build;motd='Test';eula=$true;pack=$pack.pack}
$info=Ask-QA $req
$rec=Ask-QA @{op='attach';path=$info.path;version=$info.version;core=$info.core;name=$info.name;heap=$info.heap;jar=$info.jar}
$sid=$rec.id
$meta=Ask-QA @{op='packMeta';sid=$sid}
$cat=Ask-QA @{op='catalog';sid=$sid}
if($cat.mods.Count -ne 11 -or $meta.installed.versionId -ne $pack.pack.versionId){throw 'Broken content inventory'}
Write-Host "Pack wizard passed. $($meta.installed.title) $($rec.core) $($rec.version) mods=$($cat.mods.Count)."
$bad=Invoke-Backend @(@{op='setHeap';sid=$sid;heap=1})
if($bad.ok -or $bad.error -notlike '*стартовой памяти*'){throw 'minHeap check failed'}
$null=Ask-QA @{op='setHeap';sid=$sid;heap=3}
if((Get-Content -Raw "$testPath\.craftpanel\engine.json" | ConvertFrom-Json).heap -ne 3){throw 'descriptor out of sync'}
$null=Ask-QA @{op='netSave';sid=$sid;method='playit';remote=25677;control=22;auto=$true;confirm='AUTO'}
$null=Ask-QA @{op='netBind';sid=$sid;confirm='LOCAL'}
$net=Ask-QA @{op='netStatus';sid=$sid}
if($net.cfg.auto -or !$net.localOnly){throw 'network reset failed'}
Write-Host 'Memory bounds and return to loopback passed. No server launch or publication.'
