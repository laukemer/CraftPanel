# Windows PowerShell 5.1. Isolated logs and metadata only, no game or network access.
param([string]$PanelDirectory="$PSScriptRoot\..\panel",[switch]$MeasureOnly)
$ErrorActionPreference='Stop'
. "$PanelDirectory\Wizard.ps1"
. "$PanelDirectory\ServerConfig.ps1"

$Root=Join-Path ([IO.Path]::GetTempPath()) ('craftpanel-control-'+[guid]::NewGuid().ToString('N'))
$script:WizardBase=$Root
$Latest="$Root\logs\latest.log"
$ConsoleFile="$Root\logs\console.log"
$Utf=$script:WizardUtf
$Version='26.4'
$Core='Vanilla'
$Server=@{major=25}
$mockSession=@{Ready=$true;Id='test'}
$commands=[Collections.Generic.List[string]]::new()
$gameRules=@{}
$mode=''
function Assert-Control($ok,[string]$reason){if(!$ok){throw $reason}}
function Assert-Failure([scriptblock]$action,[string]$reason){
    try {$null=& $action} catch {if($_.Exception.Message -like "$reason*"){return}; throw}
    throw "Expected error $reason"
}
function Get-McSession {return $mockSession}
function Test-McManager {return $true}
function Send-McRequest([string]$command){
    $commands.Add($command)
    if($command -cnotmatch '^console gamerule ([a-zA-Z0-9_:]+)(?: (true|false))?$'){throw "Unexpected command $command"}
    $name=$Matches[1]
    if($Matches[2]){
        if($mode -ne 'reject'){$gameRules[$name]=$Matches[2]}
        if($mode -eq 'restart'){$mockSession.Id='other'}
        return
    }
    $value=if($gameRules[$name]){$gameRules[$name]}else{'true'}
    $line="[12:34:56] [Server thread/INFO]: Game rule $name is currently set to $value"
    if($mode -eq 'split'){
        [IO.File]::AppendAllText($ConsoleFile,'[12:34:56] [INFO]: <user> ',$Utf)
        [IO.File]::AppendAllText($Latest,$line.Substring(0,$line.Length-2),$Utf)
    }elseif($mode -eq 'spoof'){
        [IO.File]::AppendAllText($Latest,"[12:34:56] [INFO]: <user> $line"+[Environment]::NewLine+$line,$Utf)
    }else{[IO.File]::AppendAllText($Latest,$line+[Environment]::NewLine,$Utf)}
}
function Start-Sleep([int]$Milliseconds){
    if($mode -eq 'split'){
        [IO.File]::AppendAllText($ConsoleFile,[Environment]::NewLine,$Utf)
        [IO.File]::AppendAllText($Latest,'ue'+[Environment]::NewLine,$Utf)
    }
    if($mode -eq 'spoof'){[IO.File]::AppendAllText($Latest,' (chat)'+[Environment]::NewLine,$Utf)}
}
$manifestFetches=0
$parses=0
$offline=$false
function Get-WizardData([string]$Url,[string]$Hash,[string]$Algorithm){
    if($Url -ceq $script:GameManifest){
        $script:manifestFetches++
        if($offline){throw 'Offline fixture'}
        return $fixture
    }
    if($Url -ceq $descriptorUrl -and $Hash -ceq $descriptorSha -and $Algorithm -ceq 'SHA1'){return $descriptor}
    throw "Unexpected metadata request $Url"
}
function ConvertFrom-Json([string]$InputObject){
    if($InputObject -ceq $fixture){$script:parses++}
    Microsoft.PowerShell.Utility\ConvertFrom-Json -InputObject $InputObject -ErrorAction Stop
}
try {
    $null=[IO.Directory]::CreateDirectory("$Root\logs")
    foreach($path in $Latest,$ConsoleFile){[IO.File]::WriteAllText($path,'',$Utf)}
    $change=@{op='serverRules';session='test';section='mobs';key='loot';before='true';value='false';confirm='RULE'}
    $null=Invoke-ServerConfig $change
    $mobCalls=$commands.Count
    $commands.Clear()
    $pvp=$change.Clone()
    $pvp.section='rules'
    $pvp.key='pvp'
    $null=Invoke-ServerConfig $pvp
    $ruleCalls=$commands.Count
    "gamerule commands per change: mobs=$mobCalls, rules=$ruleCalls"

    # One selectable release plus 749 snapshots, with hash-checked version metadata.
    $serverSha='a'*40
    $descriptor=@{id=$Version;javaVersion=@{majorVersion=25};downloads=@{server=@{sha1=$serverSha;url="https://piston-data.mojang.com/v1/objects/$serverSha/server.jar"}}}|ConvertTo-Json -Depth 6 -Compress
    $sha=[Security.Cryptography.SHA1]::Create()
    try{$descriptorSha=[BitConverter]::ToString($sha.ComputeHash($Utf.GetBytes($descriptor))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
    $descriptorUrl="https://piston-meta.mojang.com/v1/packages/$descriptorSha/test.json"
    $versions=@(foreach($i in 0..749){
        $id=if($i){"26.4-snapshot-$i"}else{$Version}
        $type=if($i){'snapshot'}else{'release'}
        @{id=$id;type=$type;releaseTime='2026-01-01T12:00:00Z';url=$descriptorUrl;sha1=$descriptorSha}
    })
    $fixture=ConvertTo-Json -InputObject @{versions=$versions} -Depth 5 -Compress
    $req=@{core=$Core;version=$Version}
    foreach($op in 'Get-EngineChoices','Get-HistoryEngine'){
        $null=& $op $req
        $parses=0
        $times=@(foreach($i in 1..9){
            $watch=[Diagnostics.Stopwatch]::StartNew()
            $result=& $op $req
            $watch.Stop()
            Assert-Control ($result.version -ceq $Version -and !$result.offline) $op
            if($op -eq 'Get-HistoryEngine'){Assert-Control ($result.supported -and $result.major -eq 25) 'Vanilla lookup'}
            $watch.Elapsed.TotalMilliseconds
        })
        "$op ($($versions.Count) rows, 9 warm samples): median=$([math]::Round(($times|Sort-Object)[4],2)) ms, manifest parses=$parses"
        if(!$MeasureOnly){Assert-Control ($parses -eq 9) 'Manifest must be parsed once per request'}
    }
    if($MeasureOnly){return}

    Assert-Control ($mobCalls -eq 3 -and $ruleCalls -eq 3 -and $gameRules['minecraft:mob_drops'] -ceq 'false' -and $gameRules['minecraft:pvp'] -ceq 'false') 'Unexpected game rule change'
    $commands.Clear()
    Assert-Failure {Invoke-ServerConfig $change} 'Правило изменилось'
    Assert-Control ($commands.Count -eq 1) 'Stale before'
    $commands.Clear()
    foreach($field in 'section','confirm','key','value','session'){
        $invalid=$change.Clone()
        $invalid[$field]='INVALID'
        $expected=if($field -eq 'section'){'Выберите раздел'}elseif($field -eq 'session'){'Сессия изменилась'}else{'Подтвердите выбранное правило'}
        Assert-Failure {Invoke-ServerConfig $invalid} $expected
    }
    Assert-Control (!$commands.Count) 'Invalid command dispatched'
    $change.key='spawn'
    $mode='reject'
    Assert-Failure {Invoke-ServerConfig $change} 'Правило не применилось'
    $mode='restart'
    Assert-Failure {Invoke-ServerConfig $change} 'Сессия изменилась'
    $mockSession.Id='test'
    $mode=''
    $commands.Clear()
    $read=@{op='serverConfig';section='mobs';session='test'}
    $result=Invoke-ServerConfig $read
    Assert-Control ($commands.Count -eq 5 -and $result.values.Count -eq 5 -and $result.values.loot -ceq 'false') 'Full section'
    $mode='split'
    $result=Get-LiveRules 'test' @{grief='minecraft:mob_griefing'}
    Assert-Control ($result.grief -ceq 'true') 'Split response'
    $mode='spoof'
    Assert-Failure {Get-LiveRules 'test' @{grief='minecraft:mob_griefing'}} 'Сервер не подтвердил'
    $mode=''
    [IO.File]::AppendAllText($Latest,'[12:34:56] [INFO]: <user> ',$Utf)
    Assert-Failure {Get-LiveRules 'test' @{grief='minecraft:mob_griefing'}} 'Сервер не подтвердил'
    $Version='1.20.4'
    $change.key='grief'
    $null=Invoke-ServerConfig $change
    Assert-Control ($gameRules.mobGriefing -ceq 'false') 'Legacy spelling'

    Assert-Control ($manifestFetches -eq 1) 'Cold and warm cache'
    $req.force=$true
    $null=Get-EngineChoices $req
    $null=Get-EngineChoices $req
    Assert-Control ($manifestFetches -eq 3) 'One refresh per forced request'
    $offline=$true
    $result=Get-EngineChoices $req
    Assert-Control $result.offline 'Forced offline read'
    $offline=$false
    $EngineCatalogState=@{seen=@{};offline=$false}
    $null=Get-EngineMeta $script:GameManifest
    $script:NoEngineCache=$true
    $before=$manifestFetches
    $null=Get-EngineMeta $script:GameManifest
    $null=Get-EngineMeta $script:GameManifest
    Assert-Control ($manifestFetches -eq $before+2) 'Disabled cache bypass'
    $script:NoEngineCache=$false
    $EngineCatalogState=$null
    $offline=$true
    Get-ChildItem -LiteralPath "$Root\Engines" -Filter '*.data' |ForEach-Object {$_.LastWriteTimeUtc=[datetime]::UtcNow.AddMinutes(-30)}
    Assert-Failure {Get-EngineMeta $script:GameManifest} 'Offline fixture'
    'control25 OK'
} finally {
    $tmp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if((Split-Path -Parent $Root) -eq $tmp -and (Split-Path -Leaf $Root) -match '^craftpanel-control-[a-f0-9]{32}$' -and [IO.Directory]::Exists($Root)){
        Remove-Item -LiteralPath $Root -Recurse -Force
    }
}
