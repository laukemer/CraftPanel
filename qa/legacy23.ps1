param([Parameter(Mandatory)][string]$Source)
# Supply a folder with official 26.4 server.jar, Fabric launcher and accepted eula.txt.
# No live world, launcher scripts, credentials or runtime are copied. The fixture
# generates its own vanilla world, then tests migration from a stopped BAT layout.
$ErrorActionPreference='Stop'
$OutputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$bundle=(Get-FileHash -LiteralPath "$Source\server.jar").Hash
if($bundle -ne '1B7108022D738AA558AE4834CC361F9FC0082F63B9D4962F21B191866E62465D'){throw 'Expected vanilla Minecraft 26.4.'}
if(!(Select-String -Quiet -LiteralPath "$Source\eula.txt" -Pattern '^eula=true\s*$')){throw 'Missing EULA acceptance'}
$src=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
$lab=Join-Path $PSScriptRoot ('legacy23-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$folder="$lab\original"
$panel="$lab\panel"
$null=[IO.Directory]::CreateDirectory($folder)
$null=[IO.Directory]::CreateDirectory("$panel\native")
Write-Host "QA lab $lab"
$env:LOCALAPPDATA="$lab\user"
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start()
try{$port=$listener.LocalEndpoint.Port}finally{$listener.Stop()}
# The real legacy launcher requires 25565. Use a staged copy of our own panel
# with the test port so any existing local server is never queried or stopped.
Copy-Item -Path "$src\*.ps1","$src\version.txt","$src\ArchiveIntegrity.cs" -Destination $panel
Copy-Item -Path "$src\native\*.ps1" -Destination "$panel\native"
$common="$panel\native\Common.ps1"
$text=[IO.File]::ReadAllText($common)
if(!$text.Contains('$ServerPort=25565;')){throw 'Review legacy fixture for changed launcher'}
[IO.File]::WriteAllText($common,$text.Replace('$ServerPort=25565;',('$ServerPort='+$port+';')),[Text.UTF8Encoding]::new($true))
foreach($file in 'eula.txt','server.jar','fabric-server-launch.jar'){
    Copy-Item -LiteralPath "$Source\$file" -Destination "$folder\$file"
}
if((Get-FileHash -LiteralPath "$folder\server.jar").Hash -ne $bundle){throw 'JAR copy changed'}
. "$panel\Wizard.ps1"
$java=WizardGetJava -Major 25
if(!$java){throw 'A trusted, installed Java 25 is required'}
$settings=@("server-port=$port",'server-ip=127.0.0.1','level-name=world','level-seed=42','view-distance=3','simulation-distance=3','online-mode=true','enable-rcon=false','hardcore=true','motd=Migration QA')
[IO.File]::WriteAllLines("$folder\server.properties",$settings,$OutputEncoding)
$psi=[Diagnostics.ProcessStartInfo]::new($java,'-Xms256m -Xmx1500m -XX:ActiveProcessorCount=2 -jar server.jar nogui')
$psi.WorkingDirectory=$folder
$psi.UseShellExecute=$false
$psi.CreateNoWindow=$true
$psi.RedirectStandardInput=$psi.RedirectStandardOutput=$psi.RedirectStandardError=$true
foreach($key in 'JAVA_TOOL_OPTIONS','JDK_JAVA_OPTIONS','_JAVA_OPTIONS','CLASSPATH'){$psi.EnvironmentVariables.Remove($key)}
$proc=[Diagnostics.Process]::Start($psi)
try{
    $stdout=$proc.StandardOutput.ReadToEndAsync()
    $stderr=$proc.StandardError.ReadToEndAsync()
    $ready=$false
    for($i=0;$i -lt 180;$i++){
        if($proc.WaitForExit(500)){break}
        if([IO.File]::Exists("$folder\logs\latest.log") -and (Get-Content -LiteralPath "$folder\logs\latest.log" -Encoding UTF8 -Tail 30) -match 'Done \('){$ready=$true;break}
    }
}finally{
    if(!$proc.HasExited){$proc.StandardInput.WriteLine('stop')}
    if(!$proc.WaitForExit(90000)){throw 'QA world server still stopping'}
    $proc.Dispose()
}
if(!$ready -or ![IO.File]::Exists("$folder\world\level.dat")){throw 'The QA world did not finish generating'}
# Marker files for Test-Legacy. No fixture script or legacy JAR is executed.
foreach($path in 'tools\guard\ServerConsole.class','tools\versions.json','tools\PanelProfiles.ps1','runtime\jdk-25.0.5.1+2\bin\java.exe','config\DistantHorizons.toml','START.bat','STOP.ps1','world\migration-marker.txt'){
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$folder\$path"))
    [IO.File]::WriteAllText("$folder\$path",'QA only',$OutputEncoding)
}
$before=@{}
foreach($key in 'server.jar','fabric-server-launch.jar','server.properties','world\level.dat','START.bat','tools\PanelProfiles.ps1'){
    $before[$key]=(Get-FileHash -LiteralPath "$folder\$key").Hash
}
function Test-Original {
    foreach($key in $before.Keys){
        if((Get-FileHash -LiteralPath "$folder\$key").Hash -ne $before[$key]){throw "Changed source $key"}
    }
}
function Invoke-LegacyTest($op,$body=@{},$fail=''){
    $request=@{op=$op;sid=$sid}+$body
    $json=($request|ConvertTo-Json -Compress -Depth 10) | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1"
    $result=$json|ConvertFrom-Json
    if($fail){
        if($result.ok -or $result.error -notmatch $fail){throw "Missing rejection $op $($result.error)"}
        Write-Host "Rejected $op ($fail)"
        return
    }
    if(!$result.ok){throw "Failed $op $($result.error)"}
    Write-Host "OK $op"
    return $result.data
}
$entry=Invoke-LegacyTest attach @{path=$folder}
$sid=$entry.id
if(!$entry.legacy -or $entry.core -cne 'Fabric' -or $entry.version -cne '26.4'){throw 'Legacy detection failed'}
$info=Invoke-LegacyTest migrateInfo
if($info.block -or 'Vanilla' -notin $info.cores){throw "Legacy migration blocked $($info.block)"}
$to=@{core='Vanilla';version='26.4';build='26.4'}
Invoke-LegacyTest migrateApply $to 'подтверд'
Invoke-LegacyTest migratePlan @{core='Paper';version='26.4';build='1'} 'Bukkit'
$cfg="$folder\server.properties"
$original=[IO.File]::ReadAllBytes($cfg)
try {
    foreach($line in 'level-name=other','  level-name=world'){
        [IO.File]::AppendAllText($cfg,([Environment]::NewLine+$line),[Text.Encoding]::ASCII)
        Invoke-LegacyTest migratePlan $to 'level-name=world'
        [IO.File]::WriteAllBytes($cfg,$original)
    }
}finally{[IO.File]::WriteAllBytes($cfg,$original)}
$plan=Invoke-LegacyTest migratePlan $to
if(!$plan.proof -or $plan.worlds -ne 1 -or $plan.major -ne 25 -or !($plan.warnings -match 'BAT')){throw 'Missing compatibility check or BAT warning'}
Invoke-LegacyTest migrateApply ($to+@{confirm='CHANGE';proof='wrong'}) 'измен'
$null=Invoke-LegacyTest migrateApply ($to+@{confirm='CHANGE';proof=$plan.proof})
$next=(Invoke-LegacyTest library).entries[0]
if($next.legacy -or $next.running -or $next.core -cne 'Vanilla' -or $next.id -ne $sid -or [IO.Path]::GetDirectoryName($next.path) -ne $lab -or $next.path -eq $folder){throw 'Managed copy mismatch'}
$managed=$next.path
foreach($path in 'world\level.dat','world\migration-marker.txt','.craftpanel\engine.json','logs\latest.log'){
    if(![IO.File]::Exists("$managed\$path")){throw "Missing $path in managed copy"}
}
if(!(Select-String -Quiet -LiteralPath "$managed\server.properties" -Pattern "^server-port=$port$") -or !(Select-String -Quiet -LiteralPath "$managed\server.properties" -Pattern '^hardcore=true$')){throw 'Port or hardcore changed'}
$unexpected=@(foreach($path in 'START.bat','STOP.ps1','tools','runtime','fabric-server-launch.jar'){if(Test-Path -LiteralPath "$managed\$path"){$path}})
Test-Original
$back=(Invoke-LegacyTest migrateInfo).rollback
if(!$back.proof -or $back.path -ne $folder -or (Get-FileHash -LiteralPath $back.archive).Hash -cne [IO.File]::ReadAllText($back.archive+'.sha256').Trim()){throw 'Missing verified rollback archive'}
Invoke-LegacyTest migrateUndo @{confirm='UNDO';proof='wrong'} 'измен'
$null=Invoke-LegacyTest migrateUndo @{confirm='UNDO';proof=$back.proof}
$prev=(Invoke-LegacyTest library).entries[0]
if(!$prev.legacy -or $prev.path -ne $folder -or $prev.core -ne 'Fabric' -or $prev.id -ne $sid -or $prev.running -or ![IO.File]::Exists("$managed\world\level.dat")){throw 'Rollback failed'}
Test-Original
if($unexpected.Count){throw "Legacy files in managed copy: $unexpected"}
Write-Host 'PASS: stopped BAT layout, managed Vanilla 26.4 probe, world, backups and rollback.'
