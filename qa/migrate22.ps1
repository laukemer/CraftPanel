param([Parameter(Mandatory)][string]$SourceJar,[Parameter(Mandatory)][string]$License,[switch]$Online)
# Real, disposable localhost server. Supply the official 1.21.1 JAR and an already accepted EULA file.
$ErrorActionPreference='Stop'
if((Get-FileHash -LiteralPath $SourceJar -Algorithm SHA1).Hash -ne '59353fb40c36d304f2035d51e7d6e6baa98dc05c'){throw 'Expected Mojang 1.21.1.'}
if(!(Select-String -Quiet -LiteralPath $License -Pattern '^eula=true\s*$')){throw 'Missing EULA acceptance'}
$panel=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
$lab=Join-Path $PSScriptRoot ('migrate22-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$folder=Join-Path $lab 'world-test'
$null=[IO.Directory]::CreateDirectory($folder)
Write-Host "QA lab $lab"
$env:LOCALAPPDATA=$lab
$OutputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
Copy-Item -LiteralPath $SourceJar -Destination "$folder\server.jar"
Copy-Item -LiteralPath $License -Destination "$folder\eula.txt"
$lines=@("server-port=$port",'server-ip=127.0.0.1','level-name=qa','view-distance=3','simulation-distance=3','online-mode=true','enable-rcon=false','motd=Migration QA')
[IO.File]::WriteAllLines("$folder\server.properties",$lines,$OutputEncoding)
$initial=(Get-FileHash -LiteralPath "$folder\server.jar").Hash
function Invoke-MigrationTest($op,$body=@{},$fail=''){
 $request=@{op=$op;sid=$sid}+$body
 $json=($request|ConvertTo-Json -Compress -Depth 10) | & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$panel\Bridge.ps1"
 $result=$json | ConvertFrom-Json
 if($fail){if($result.ok -or $result.error -notmatch $fail){throw "Missing rejection $op $($result.error)"};Write-Host "Rejected $op ($fail)";return}
 if(!$result.ok){throw "Failed $op $($result.error)"}
 Write-Host "OK $op"
 return $result.data
}
$entry=Invoke-MigrationTest attach @{path=$folder;core='Vanilla';version='1.21.1';heap=2}
$sid=$entry.id
$info=Invoke-MigrationTest migrateInfo
if($info.current -ne '1.21.1' -or 'Fabric' -notin $info.cores){throw 'Wrong source metadata'}
$to=@{core='Vanilla';version='1.21.2';build='1.21.2'}
$null=Invoke-MigrationTest migrateApply $to 'подтверд'
$null=Invoke-MigrationTest migrateUndo @{} 'подтверд'
$null=Invoke-MigrationTest migratePlan @{core='Bedrock';version='1.21.1';build='1'} 'ядр'
$null=[IO.Directory]::CreateDirectory("$folder\.craftpanel-content")
$pack="$folder\.craftpanel-content\pack.json"
[IO.File]::WriteAllText($pack,'{}')
$null=Invoke-MigrationTest migratePlan $to 'модпак'
[IO.File]::Delete($pack)
if(!$Online){return}
$check=Invoke-MigrationTest migrateCheck
if(!$check.latest -or !$check.changes.Count){throw 'Expected a new Mojang release'}
$null=Invoke-MigrationTest javaInstall
try {
 $null=Invoke-MigrationTest start
 $status=Invoke-MigrationTest state
 if(!$status.ready){throw 'Initial server failed to start'}
 $null=Invoke-MigrationTest migratePlan @{core='Vanilla';version='1.20.6';build='1.20.6'} 'понижени'
 $testPlan=Invoke-MigrationTest migratePlan $to
 $null=Invoke-MigrationTest migrateApply ($to+@{confirm='CHANGE';proof='wrong'}) 'измен'
 $result=Invoke-MigrationTest migrateApply ($to+@{confirm='CHANGE';proof=$testPlan.proof;session=$status.session})
 $next=(Invoke-MigrationTest library).entries[0]
 if($next.version -ne $to.version -or $next.path -eq $folder -or $next.running -or !(Test-Path -LiteralPath "$($next.path)\qa\level.dat")){throw 'Migration incomplete'}
 if((Get-FileHash -LiteralPath "$folder\server.jar").Hash -ne $initial){throw 'Old bundle changed'}
 if(!(Select-String -LiteralPath "$($next.path)\server.properties" -Pattern "^server-port=$port$" -Quiet)){throw 'Port changed'}
 $info=Invoke-MigrationTest migrateInfo
 if(!$info.rollback){throw 'Missing rollback'}
 $null=Invoke-MigrationTest migrateUndo @{confirm='UNDO';proof=$info.rollback.proof}
 $prev=(Invoke-MigrationTest library).entries[0]
 if($prev.version -ne '1.21.1' -or $prev.path -ne $folder){throw 'Rollback failed'}
 $list=Invoke-MigrationTest wizardBuilds @{core='Fabric';version='1.21.1';catalog=$true}
 $change=@{core='Fabric';version='1.21.1';build=$list.builds[0].build}
 $testPlan=Invoke-MigrationTest migratePlan $change
 $null=Invoke-MigrationTest migrateApply ($change+@{confirm='CHANGE';proof=$testPlan.proof})
 $updated=(Invoke-MigrationTest library).entries[0]
 if($updated.core -ne 'Fabric' -or $updated.version -ne '1.21.1'){throw 'Core did not change'}
 $null=Invoke-MigrationTest start
 $s=Invoke-MigrationTest state
 if(!$s.ready -or $s.core -ne 'Fabric'){throw 'Migrated server failed to start'}
 $null=Invoke-MigrationTest stop @{confirm=$s.session}
 $info=Invoke-MigrationTest migrateInfo
 $null=Invoke-MigrationTest migrateUndo @{confirm='UNDO';proof=$info.rollback.proof}
 Write-Host 'Real game upgrade, live graceful stop, core migration and two rollbacks passed.'
} finally {
 $s=Invoke-MigrationTest state
 if($s.running){$null=Invoke-MigrationTest stop @{confirm=$s.session}}
}
