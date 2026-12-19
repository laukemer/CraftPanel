# Windows PowerShell 5.1. Read-only against official APIs. No server, player or production data.
param([switch]$VerifyInstall,[switch]$MigrationOnly)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$env:LOCALAPPDATA=Join-Path $PSScriptRoot 'versions24-lab'
. "$PSScriptRoot\..\panel\Library.ps1"
. "$PSScriptRoot\..\panel\Wizard.ps1"
$checks=0
function Confirm-Case($Condition,[string]$Label){
    if(!$Condition){throw "FAILED $Label"}
    $script:checks++
}
. "$PSScriptRoot\..\panel\Migrate.ps1"
function Test-MigrationProfiles {
    $target=@{core='Fabric';version='1.21.8'}
    $old=@{core='Vanilla';version='1.12.2'}
    $config="view-distance=12"
    $entry=[pscustomobject]@{legacy=$false;heap=6;tuning=[pscustomobject]@{name='custom';values=[pscustomobject]@{
        View=10;Sim=8;Entity=100;Heap=5;Min=2;Cpu=4;Gc='g1';Flags='-XX:+UseStringDeduplication'
    }}}
    $descriptor=@{minHeap=1;gc='auto';cpu=2}
    $launch=Get-MigrationLaunch $entry $null $target 21 $config
    Confirm-Case ($launch.tuning.name -ceq 'custom' -and $launch.tuning.values.Flags -ceq $entry.tuning.values.Flags) 'Imported JVM flags preserved'
    Confirm-Case ($launch.gc -ceq 'g1' -and $launch.minHeap -eq 2 -and $launch.cpu -eq 4) 'No engine.json required'
    Confirm-Case ($launch.tuning.values.View -eq 12 -and $launch.tuning.values.Heap -eq 6) 'Use latest settings and heap'
    $entry.tuning.name='performance'
    $launch=Get-MigrationLaunch $entry $descriptor $target 21 $config
    Confirm-Case ($launch.tuning.name -ceq 'performance' -and $launch.gc -ceq 'g1' -and $launch.minHeap -eq 2 -and $launch.cpu -eq 4) 'Managed profile beats stale descriptor'
    foreach($scenario in 'cpu','zgc','flags','min'){
        $v=$entry.tuning.values
        $v.Cpu=0;$v.Gc='g1';$v.Flags='';$v.Min=2
        switch($scenario){
            cpu {$v.Cpu=4}
            zgc {$v.Gc='zgc'}
            flags {$v.Flags='-XX:InvalidOption'}
            min {$v.Min=7}
        }
        $blocked=$false
        try{$null=Get-MigrationLaunch $entry $descriptor $old 8 $config}catch{$blocked=$_.Exception.Message -like '*Java 8*'}
        Confirm-Case $blocked ('Reject incompatible tuning '+$scenario)
    }
    $entry.tuning.values.Min=2
    $launch=Get-MigrationLaunch $entry $null $old 8 $config
    Confirm-Case ($launch.omitted.Count -eq 2 -and !$launch.tuning.values.Contains('Sim') -and !$launch.tuning.values.Contains('Cpu')) 'Old target removes unsupported fields'
    Confirm-Case ($entry.tuning.values.Sim -eq 8 -and $entry.tuning.values.Heap -eq 5) 'Original rollback record is unchanged'
    $entry.legacy=$true
    $launch=Get-MigrationLaunch $entry $null $target 21 $config
    Confirm-Case (!$launch.tuning) 'No BAT-only settings in a managed copy'
    $entry.legacy=$false;$entry.tuning=$null
    $launch=Get-MigrationLaunch $entry $descriptor $target 21 $config
    Confirm-Case (!$launch.tuning -and $launch.minHeap -eq 1 -and $launch.cpu -eq 2) 'Descriptor-only installation retains launch settings'
}
Test-MigrationProfiles
if($MigrationOnly){"PASS $checks migration checks";return}
$catalog=Invoke-WizardOperation @{op='wizardMeta';history=$true}
$manifest=Get-EngineMeta $script:GameManifest
$rows=$catalog.history
Confirm-Case ($rows.Count -eq $manifest.versions.Count) 'Full manifest'
Confirm-Case (@($rows|Where-Object recommended).Count -eq 1) 'Recommended'
Confirm-Case (($rows|Where-Object recommended).id -ceq $manifest.latest.release) 'Recommended is latest stable'
Confirm-Case (!($rows|Where-Object date -notmatch '^\d{4}-\d\d-\d\d$')) 'Dates'
foreach($kind in 'Alpha','Beta','Snapshot','Release','Pre-release','Release Candidate'){
    $found=@($rows|Where-Object category -eq $kind)
    Confirm-Case ($found.Count -gt 0) $kind
    "$kind $($found.Count)"
}
foreach($entry in $manifest.versions){
    if($entry.type -in 'release','snapshot'){Confirm-Case ($entry.id -cmatch $script:EngineGameId) ('Syntax '+$entry.id)}
}
$examples=[ordered]@{'a1.2.6'=0;'b1.7.3'=0;'1.2.4'=0;'1.2.5'=8;'13w16a'=8;'1.7.10'=8;
    '1.14 Pre-Release 3'=8;'20w45a'=8;'1.17'=16;'21w37a'=16;'1.18.2'=17;'24w14a'=21;'26.4'=25;'26.4.1-rc-4'=25}
foreach($game in $examples.Keys){
    $major=$examples[$game]
    $d=Invoke-WizardOperation @{op='wizardMeta';history=$true;version=$game}
    Confirm-Case ($major -eq $d.major -and [bool]$major -eq $d.available) ("Java $game")
    if(!$major){Confirm-Case ($d.reason -eq 'missing') "Missing $game";continue}
    $pre=($rows|Where-Object id -CEQ $game).category -cne 'Release'
    $p=Invoke-WizardOperation @{op='wizardBuilds';probe=$true;version=$game;core='Vanilla'}
    Confirm-Case ($p.supported -and $p.beta -eq $pre -and $p.major -eq $major) "Probe $game"
    $b=Invoke-WizardOperation @{op='wizardBuilds';core='Vanilla';version=$game;experimental=$true}
    Confirm-Case ($b.version -ceq $game -and $b.builds[0].beta -eq $pre) "Exact $game"
    $f=Invoke-WizardOperation @{op='wizardCheck';core='Vanilla';version=$game;pickedBuild=$game}
    Confirm-Case ($f.major -eq $major -and $f.beta -eq $pre) "Resolved $game"
    if($pre -or $major -lt 17){Confirm-Case ($f.runtimes.Count -eq 1) "Runtime $game"}
    if($pre){
        $test=Invoke-WizardOperation @{op='wizardBuilds';core='Vanilla';probe=$true;stableOnly=$true;version=$game}
        Confirm-Case (!$test.supported) "Protected migration $game"
    }
}
foreach($game in 'a1.2.6','b1.7.3','1.2.4','-jar something','1.22/../../','26.4 unknown'){
    $blocked=$false
    try{$null=Get-WizardCore $game 'Vanilla' ''}catch{$blocked=$true}
    Confirm-Case $blocked "Refuse $game"
}
foreach($game in '1.7.10','1.16.5'){
    $fix=Get-GameLogFix $game Vanilla
    $dir=Join-Path $env:LOCALAPPDATA ('log-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory("$dir\.craftpanel")
    $file=Join-Path "$dir\.craftpanel" $fix.file
    Get-WizardData "https://launcher.mojang.com/v1/objects/$($fix.sha1)/$($fix.file)" $file $fix.sha1 SHA1 1
    $opts=Get-GameLogOptions $dir $game Vanilla @{mojangLog=$true}
    Confirm-Case ($opts.Contains($fix.file)) "Official Log4j XML $game"
    [IO.File]::AppendAllText($file,' ')
    $blocked=$false
    try{$null=Get-GameLogOptions $dir $game Vanilla @{mojangLog=$true}}catch{$blocked=$true}
    Confirm-Case $blocked "Reject changed XML $game"
}
Confirm-Case (!(Get-GameFeatures '1.2.5').spectator) 'No spectator 1.2.5'
Confirm-Case (!(Get-GameFeatures '1.17').simulation) 'No simulation 1.17'
Confirm-Case (Get-GameFeatures '1.18').simulation 'Simulation 1.18'
if($VerifyInstall){
    # Download and validate one official archive; do not execute any binaries.
    $dir=Join-Path $env:LOCALAPPDATA ('jar-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($dir)
    $req=@{core='Vanilla';version='1.7.10';major=8;heap=2;game='survival';diff='hard';world='normal';view=10;sim=6;port=25567;players=3;localOnly=$true}
    $files=Get-WizardCore $req.version $req.core ''
    Install-WizardCore $dir $req.core $req.version '' $files
    Save-EngineDescriptor $dir $req $files
    Write-WizardConfig $dir $req @{}
    $props=Read-MetaText "$dir\server.properties"
    $engine=Read-MetaText "$dir\.craftpanel\engine.json"|ConvertFrom-Json
    Confirm-Case ($props -match '(?m)^difficulty=3' -and $props -notmatch 'simulation-distance') 'Legacy properties'
    Confirm-Case ($engine.minimumJava -eq 8 -and $engine.mojangLog -and [IO.File]::Exists("$dir\server.jar")) 'Legacy installation'
}
"PASS $checks checks, $($rows.Count) entries"
