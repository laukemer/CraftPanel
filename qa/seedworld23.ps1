param([string]$SourceJar,[string]$License,[string]$JavaExe)
# Tests use a disposable library, never the active server or its registration.
$ErrorActionPreference='Stop'
$lab=Join-Path ([IO.Path]::GetTempPath()) ('craft-seed-'+[guid]::NewGuid().ToString('N'))
$panel=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
$oldLocal=$env:LOCALAPPDATA
$oldRoot=$env:CRAFT_PATH
$oldMode=$env:CRAFT_MODE
$env:LOCALAPPDATA=$lab
$env:CRAFT_MODE='managed'
$env:CRAFT_PATH=Join-Path $lab 'server'
$null=[IO.Directory]::CreateDirectory($env:CRAFT_PATH)
$checks=0
$keepLab=$false
function Test-SeedOnJava($exe,$expected) {
    $info=[Diagnostics.ProcessStartInfo]::new($exe,'-XX:ActiveProcessorCount=2 -Xms384m -Xmx2G -jar server.jar nogui')
    $info.WorkingDirectory=$Root
    $info.CreateNoWindow=$true
    $info.UseShellExecute=$false
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    foreach($k in 'JAVA_TOOL_OPTIONS','JDK_JAVA_OPTIONS','_JAVA_OPTIONS','CLASSPATH'){$info.EnvironmentVariables.Remove($k)}
    $started=[datetime]::UtcNow
    $proc=[Diagnostics.Process]::Start($info)
    $script:keepLab=$true
    try{
        $stdout=$proc.StandardOutput.ReadToEndAsync()
        $stderr=$proc.StandardError.ReadToEndAsync()
        $log="$Root\logs\latest.log"
        $ready=$false
        do{
            if($proc.WaitForExit(500)){throw "Server exited: $($stdout.Result) $($stderr.Result)"}
            if([IO.File]::GetLastWriteTimeUtc($log) -lt $started){continue}
            if(Select-String -Quiet -LiteralPath $log -Pattern 'Done \('){$ready=$true;break}
        }while([datetime]::UtcNow -lt $started.AddMinutes(2))
        if(!$ready){throw "Java $($proc.Id) not ready"}
        $proc.StandardInput.WriteLine('seed')
        $proc.StandardInput.WriteLine('save-all flush')
        $proc.StandardInput.WriteLine('stop')
        $proc.StandardInput.Flush()
        if(!$proc.WaitForExit(90000)){throw "Java $($proc.Id) still stopping"}
        $out=$stdout.Result
        Assert-SeedResult ($proc.ExitCode -eq 0 -and $out -match "Seed: \[$expected\]" -and $out -match 'Saving worlds') "Seed $expected not confirmed. $out"
        Write-Host "Verified localhost Java PID $($proc.Id), seed $expected, graceful shutdown."
    }finally{
        if(!$proc.HasExited){
            $proc.StandardInput.WriteLine('stop')
            $proc.StandardInput.Close()
            $null=$proc.WaitForExit(90000)
        }
        $script:keepLab=!$proc.HasExited
        $proc.Dispose()
    }
}
function Assert-SeedResult($ok,$msg){
    if(!$ok){throw $msg}
    $script:checks++
}
function Expect-SeedFailure([scriptblock]$action,[string]$reason){
    $actual=''
    try{$null=& $action}catch{$actual=$_.Exception.Message}
    Assert-SeedResult ($actual -and $actual -match $reason) "Expected rejection $reason, got $actual"
}
function Get-SeedRecord($id){
    if($id -ceq 'isle'){return @{seed='-6757756256267079195';versions=@('26.4');generation='default'}}
    if($id -ceq 'ridge'){return @{seed='42';versions=@('26.4');generation='amplified'}}
}
function New-TestWorld($name){
    $null=[IO.Directory]::CreateDirectory("$Root\$name\region")
    Save-McText "$Root\$name\level.dat" $name
    Save-McText "$Root\$name\region\r.0.0.mca" "chunk-$name"
    Save-McText "$Root\$name\session.lock" 'lock'
}
function Test-SeedRequest($r) {
    $properties=Read-MetaText "$Root\server.properties"
    $LevelName=Get-LevelName $properties
    return Invoke-SeedWorld $r
}
function Test-SeedArchive($zipPath,[string[]]$names){
    Assert-SeedResult ((Get-FileHash -LiteralPath $zipPath).Hash -ceq (Read-MetaText "$zipPath.sha256")) 'Backup hash mismatch'
    $zip=[IO.Compression.ZipFile]::OpenRead($zipPath)
    try{
        foreach($n in $names){
            Assert-SeedResult ($null -ne $zip.GetEntry("$n/level.dat")) "Missing $n/level.dat"
            Assert-SeedResult ($null -ne $zip.GetEntry("$n/region/r.0.0.mca")) "Missing $n chunk"
            Assert-SeedResult ($null -eq $zip.GetEntry("$n/session.lock")) "Lock archived for $n"
        }
    }finally{$zip.Dispose()}
}
try{
    . "$panel\Library.ps1"
    . "$panel\Options.ps1"
    . "$panel\Vault.ps1"
    . "$panel\native\Common.ps1"
    . "$panel\native\Archive.ps1"
    . "$panel\SeedWorld.ps1"
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start()
    $ServerPort=$listener.LocalEndpoint.Port
    $Core='Paper'
    $Version='26.4'
    $Server=[pscustomobject]@{id=[guid]::NewGuid().ToString('N');core=$Core;version=$Version;legacy=$false;path=$Root;port=$ServerPort}
    Save-Registered $Server
    foreach($name in 'old','old_nether','old_the_end'){New-TestWorld $name}
    $config="$Root\server.properties"
    $before=@('level-name=old','level-seed=1','level-type=minecraft\:flat','generate-structures=false','generator-settings={"layers":[]}','hardcore=true','online-mode=true',"server-port=$ServerPort") -join [Environment]::NewLine
    Save-McText $config $before
    $new=@{op='seedPlan';mode='new';seed='-6757756256267079195';catalogId='isle';name='New_1'}
    $replace=@{op='seedPlan';mode='replace';seed='-9223372036854775808'}
    try{Expect-SeedFailure {Test-SeedRequest $new} 'Порт'}finally{$listener.Stop()}
    foreach($name in '..','CON','logs','backups','old','old_nether','world_the_end','../outside','a.b'){
        $invalid=$new.Clone()
        $invalid.name=$name
        Expect-SeedFailure {Test-SeedRequest $invalid} 'имя'
    }
    foreach($bad in '','-9223372036854775809','9223372036854775808',42,"text$([char]10)extra=true"){
        $invalid=$replace.Clone()
        $invalid.seed=$bad
        Expect-SeedFailure {Test-SeedRequest $invalid} 'Введите|диапазон'
    }
    $invalid=$new.Clone()
    $invalid.seed='42'
    Expect-SeedFailure {Test-SeedRequest $invalid} 'каталог'
    $invalid.seed=$new.seed+[char]0xAD
    Expect-SeedFailure {Test-SeedRequest $invalid} 'каталог'
    $Version=$Server.version='1.21.1'
    Save-Registered $Server
    Expect-SeedFailure {Test-SeedRequest $new} 'каталог'
    $Version=$Server.version='26.4'
    Save-Registered $Server
    $null=[IO.Directory]::CreateDirectory("$Root\New_1_the_end")
    Expect-SeedFailure {Test-SeedRequest $new} 'занято'
    [IO.Directory]::Delete("$Root\New_1_the_end")
    $junction="$Root\old\linked"
    $sibling="$lab\outside"
    $null=[IO.Directory]::CreateDirectory($sibling)
    $null=New-Item -ItemType Junction -Path $junction -Target $sibling
    try{Expect-SeedFailure {Test-SeedRequest $replace} 'ссылка'}
    finally{
        if([IO.File]::GetAttributes($junction) -band [IO.FileAttributes]::ReparsePoint){[IO.Directory]::Delete($junction)}
    }
    Save-McText "$Root\bukkit.yml" '  world-container: custom'
    Expect-SeedFailure {Test-SeedRequest $new} 'Bukkit'
    [IO.File]::Delete("$Root\bukkit.yml")
    $pin=[IO.File]::Open("$Root\old_nether\session.lock",'Open','Read','None')
    try{Expect-SeedFailure {Test-SeedRequest $new} 'занят'}finally{$pin.Dispose()}
    $guard=[IO.File]::Open("$State\server.lock",'Open','ReadWrite','None')
    try{Expect-SeedFailure {Test-SeedRequest $new} 'обслуживанием'}finally{$guard.Dispose()}
    Save-McText "$State\update.pending" 'test'
    Expect-SeedFailure {Test-SeedRequest $new} 'обслуживание'
    [IO.File]::Delete("$State\update.pending")
    foreach($extra in 'level-name=old',' level-name=old','level-name: old','motd=ends\','level\u002dname=old','GENERATOR-SETTINGS={}',"#$([char]13)level-name=folder"){
        Save-McText $config ($before+[Environment]::NewLine+$extra)
        Expect-SeedFailure {Test-SeedRequest $new} 'server.properties'
    }
    Save-McText $config $before
    $plan=Test-SeedRequest $replace
    Assert-SeedResult ($plan.worlds.Count -eq 3 -and $plan.seed -is [string] -and $plan.seed -ceq '-9223372036854775808' -and $plan.backup) 'Wrong plan'
    $apply=$replace.Clone()
    $apply.op='seedApply'
    $apply.proof=$plan.proof
    Expect-SeedFailure {Test-SeedRequest $apply} 'подтверждения'
    $apply.confirm='old'+[char]0xAD
    Expect-SeedFailure {Test-SeedRequest $apply} 'подтверждения'
    $apply.confirm='old'
    $apply.seed='9223372036854775807'
    Expect-SeedFailure {Test-SeedRequest $apply} 'изменились'
    $apply.seed=$plan.seed
    Save-McText "$Root\old\region\r.0.0.mca" 'changed'
    Expect-SeedFailure {Test-SeedRequest $apply} 'изменились'
    $apply.proof=(Test-SeedRequest $replace).proof
    Save-McText $config ($before+[Environment]::NewLine+'difficulty=normal')
    Expect-SeedFailure {Test-SeedRequest $apply} 'изменились'
    Save-McText $config $before
    Assert-SeedResult (!(Get-McBackup)) 'Unexpected backup for rejected request'
    $pin=[IO.File]::Open("$Root\old\region\r.0.0.mca",'Open','Read','None')
    try{Expect-SeedFailure {Test-SeedRequest $apply} 'Open|занят|используется|being used'}finally{$pin.Dispose()}
    Assert-SeedResult (!(Get-McBackup) -and !(Get-ChildItem -LiteralPath "$Root\backups" -Filter '*.partial') -and (Read-MetaText $config) -ceq $before) 'Failed archive leaked into world change'
    # Deny replacement, allow archive reads. Every moved dimension must roll back.
    $pin=[IO.File]::Open($config,'Open','Read','Read')
    try{Expect-SeedFailure {Test-SeedRequest $apply} 'Replace|используется|being used|занят|отказано|denied'}finally{$pin.Dispose()}
    Assert-SeedResult ((Read-MetaText $config) -ceq $before -and !(Test-Path -LiteralPath "$State\update.pending")) 'Failed rollback'
    foreach($n in $plan.worlds){Assert-SeedResult ((Read-MetaText "$Root\$n\level.dat") -ceq $n) "Rollback lost $n"}
    $apply.proof=(Test-SeedRequest $replace).proof
    $result=Test-SeedRequest $apply
    Test-SeedArchive $result.archive $plan.worlds
    foreach($n in $plan.worlds){
        Assert-SeedResult (![IO.Directory]::Exists("$Root\$n") -and (Read-MetaText "$($result.retained)\$n\level.dat") -ceq $n) "Lost replacement $n"
    }
    Assert-SeedResult ((Read-MetaText $config) -ceq $before.Replace('level-seed=1','level-seed=-9223372036854775808')) 'Manual seed changed other settings'
    New-TestWorld 'old'
    $plan=Test-SeedRequest $new
    $apply=$new.Clone()
    $apply.op='seedApply'
    $apply.proof=$plan.proof
    $apply.confirm=$plan.target
    $result=Test-SeedRequest $apply
    Test-SeedArchive $result.archive @('old')
    Assert-SeedResult ($result.retained -ceq "$Root\old" -and [IO.File]::Exists("$Root\old\level.dat")) 'Original folder missing'
    $raw=Read-MetaText $config
    foreach($pair in 'level-name=New_1','level-seed=-6757756256267079195','level-type=minecraft\:normal','generator-settings={}','generate-structures=true','hardcore=true','online-mode=true',"server-port=$ServerPort"){
        Assert-SeedResult (($raw -split '\r?\n') -ccontains $pair) "Missing $pair"
    }
    Expect-SeedFailure {Test-SeedRequest $apply} 'имя'
    $manual=@{op='seedPlan';mode='new';seed='Сид ++ # : $ \ 你好';name='next'}
    $plan=Test-SeedRequest $manual
    $manual.op='seedApply'
    $manual.confirm=$plan.target
    $manual.proof=$plan.proof
    $null=Test-SeedRequest $manual
    Assert-SeedResult ((ConvertFrom-PanelText (Get-ServerProperty (Read-MetaText $config) 'level-seed' '')) -ceq $manual.seed) 'Text seed not preserved'

    # Legacy launcher requires the literal directory "world".
    $Server.legacy=$true
    $Core=$Server.core='Fabric'
    Save-Registered $Server
    $env:CRAFT_MODE='original'
    . "$panel\native\Common.ps1"
    $ServerPort=$Server.port
    New-TestWorld 'world'
    Save-McText $config $before.Replace('level-name=old','level-name=world')
    Expect-SeedFailure {Test-SeedRequest $new} 'world'
    $req=@{op='seedPlan';mode='replace';catalogId='ridge';seed='42'}
    $plan=Test-SeedRequest $req
    $req.op='seedApply'
    $req.confirm='world'
    $req.proof=$plan.proof
    $result=Test-SeedRequest $req
    Test-SeedArchive $result.archive @('world')
    Assert-SeedResult ([IO.File]::Exists("$($result.retained)\world\level.dat") -and (Read-MetaText $config).Contains('level-type=minecraft\:amplified')) 'Legacy failed'
    if($SourceJar){
        if((Get-FileHash -LiteralPath $SourceJar).Hash -cne '1B7108022D738AA558AE4834CC361F9FC0082F63B9D4962F21B191866E62465D'){throw 'Expected Mojang 26.4'}
        if(!(Select-String -Quiet -LiteralPath $License -Pattern '^eula=true\s*$')){throw 'Missing EULA acceptance'}
        $env:CRAFT_PATH=Join-Path $lab 'java'
        $env:CRAFT_MODE='managed'
        $null=[IO.Directory]::CreateDirectory($env:CRAFT_PATH)
        . "$panel\native\Common.ps1"
        $Server.legacy=$false
        $Server.path=$Root
        $Core=$Server.core='Vanilla'
        $ServerPort=$Server.port
        Save-Registered $Server
        [IO.File]::Copy($SourceJar,"$Root\server.jar")
        [IO.File]::Copy($License,"$Root\eula.txt")
        $live=@("server-port=$ServerPort",'server-ip=127.0.0.1','online-mode=true','max-players=1','white-list=true','view-distance=3','simulation-distance=3','level-name=temp')
        Save-McText "$Root\server.properties" ($live -join [Environment]::NewLine)
        $create=@{op='seedPlan';mode='new';seed='-6757756256267079195';catalogId='isle';name='fresh'}
        $swap=@{op='seedPlan';mode='replace';seed='9223372036854775807'}
        foreach($task in $create,$swap){
            $plan=Test-SeedRequest $task
            $task.op='seedApply'
            $task.proof=$plan.proof
            $task.confirm=$plan.target
            $done=Test-SeedRequest $task
            Test-SeedOnJava $JavaExe $done.seed
            Assert-SeedResult ([IO.File]::Exists("$Root\fresh\level.dat")) 'Missing generated level.dat'
        }
        Assert-SeedResult ([IO.File]::Exists("$($done.retained)\fresh\level.dat")) 'Missing first world after replacement'
    }
    Write-Host "SeedWorld checks passed: $checks"
}finally{
    $env:LOCALAPPDATA=$oldLocal
    $env:CRAFT_PATH=$oldRoot
    $env:CRAFT_MODE=$oldMode
    if(!$keepLab -and [IO.Directory]::Exists($lab)){
        $resolved=(Resolve-Path -LiteralPath $lab).Path
        if($resolved -ceq $lab -and [IO.Path]::GetDirectoryName($resolved) -ieq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($resolved) -cmatch '^craft-seed-[a-f0-9]{32}$'){
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
