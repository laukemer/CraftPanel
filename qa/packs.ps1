param([switch]$Online)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$base=Join-Path $PSScriptRoot ('pack-qa-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$Root="$base\server"
$oldData=$env:LOCALAPPDATA
$oldPath=$env:CRAFT_PATH
$oldMode=$env:CRAFT_MODE
$env:LOCALAPPDATA="$base\state"
$env:CRAFT_PATH=$Root
$env:CRAFT_MODE='managed'
$panel="$PSScriptRoot\..\panel"
$null=[IO.Directory]::CreateDirectory($Root)
$script:passed=0
function Check-Result([bool]$ok,[string]$name){
    if(!$ok){throw "FAILED $name"}
    Write-Output "OK $name";$script:passed++
}
function Expect-Failure([scriptblock]$action,[string]$pattern){
    $reason=''
    try{$null=& $action}catch{$reason=$_.Exception.Message}
    if($reason -notmatch $pattern){throw "Expected '$pattern', got '$reason'"}
    Check-Result $true $pattern
}
function Add-TestText($zip,$name,$text) {
    $stream=[IO.StreamWriter]::new($zip.CreateEntry($name).Open())
    try{$stream.Write($text)}finally{$stream.Dispose()}
}
function Add-TestJar($zip,$id,$version,$side,[string]$prefix=''){
    $jar=[IO.Compression.ZipArchive]::new($zip.CreateEntry("${prefix}mods/$id-$version.jar").Open(),'Create')
    try{
        $manifest=@{id=$id;schemaVersion=1;version=$version;environment=$side;depends=@{minecraft='1.21.1'}}
        Add-TestText $jar 'fabric.mod.json' ($manifest|ConvertTo-Json -Compress)
    }finally{$jar.Dispose()}
}
function New-TestPack($version,[switch]$unsafe,[switch]$client){
    $path="$base\test-$version.zip"
    $zip=[IO.Compression.ZipFile]::Open($path,'Create')
    try{
        if(!$client){Add-TestJar $zip 'dedicated' $version 'server'}
        Add-TestJar $zip 'gui' $version 'client'
        Add-TestText $zip 'config/local.json' ('{"version":"'+$version+'"}')
        Add-TestText $zip 'config/defaults.json' ('{"version":"'+$version+'"}')
        Add-TestText $zip 'launch.bat' 'REM ignored'
        if($unsafe){Add-TestText $zip '../outside.txt' 'invalid'}
    }finally{$zip.Dispose()}
    $desc=Invoke-PackOperation @{op='packInspect';pack=@{source='local';path=$path};packPath=$path}
    $desc.packPath=$path;$desc.template='custom';$desc.version='1.21.1';$desc.core='Fabric';$desc.build='0.16.0'
    return $desc
}
try{
    . "$panel\Library.ps1"
    . "$panel\Vault.ps1"
    . "$panel\Wizard.ps1"
    . "$panel\Packs.ps1"
    $Server=[pscustomobject]@{id=[guid]::NewGuid().ToString('N');path=$Root;legacy=$false;version='1.21.1';core='Fabric'}
    $Version=$Server.version;$Core=$Server.core;$ServerPort=25689;$LevelName='world'
    . "$panel\native\Common.ps1"
    . "$panel\native\Archive.ps1"
    Save-Registered $Server
    Initialize-McFolder
    Save-McText "$Root\server.properties" 'server-port=25689'
    Save-McText "$Root\.craftpanel\engine.json" '{"game":"1.21.1","core":"Fabric","build":"0.16.0"}'
    Expect-Failure {New-TestPack 0 -unsafe} 'Опасный путь'
    Check-Result (![IO.File]::Exists("$base\outside.txt")) 'No traversal write'
    $v1=New-TestPack 1
    Check-Result ($v1.mods -eq 2 -and $v1.format -eq 'zip') 'Local ZIP inspection'
    Expect-Failure {Invoke-PackOperation @{op='packInspect';pack=$v1.pack}} 'Проводник'
    $original=$v1.pack.digest
    $v1.pack.digest='wrong'
    Expect-Failure {Install-PanelPack $Root $v1} 'изменилась'
    $v1.pack.digest=$original
    $v1.version='1.21.2'
    Expect-Failure {Install-PanelPack $Root $v1} 'Другая версия'
    $v1.version='1.21.1'
    $invalid=New-TestPack 4 -client
    Expect-Failure {Install-PanelPack $Root $invalid} 'отсутствуют подходящие'
    $script:WizardProgressFile="$base\progress"
    [IO.File]::WriteAllText($script:WizardProgressFile+'.cancel','')
    Expect-Failure {Install-PanelPack $Root $v1} 'отменена'
    $script:WizardProgressFile=''
    $null=Install-PanelPack $Root $v1
    Check-Result ([IO.File]::Exists("$Root\mods\dedicated-1.jar") -and ![IO.File]::Exists("$Root\mods\gui-1.jar") -and ![IO.File]::Exists("$Root\launch.bat")) 'Server mod only'
    $meta=Invoke-PackOperation @{op='packMeta';sid=$Server.id}
    Check-Result ($meta.installed.core -eq 'Fabric' -and $meta.installed.build -eq '0.16.0') 'Installed state'
    Save-McText "$Root\config\local.json" '{"user":true}'
    $v2=New-TestPack 2
    $v2.op='packUpdate'
    Expect-Failure {Invoke-PackOperation $v2} 'Подтвердите'
    $v2.confirm='UPDATE'
    $guard=Enter-McLock
    try{Expect-Failure {Invoke-PackOperation $v2} 'уже работает'}finally{$guard.Dispose()}
    $null=Invoke-PackOperation $v2
    Check-Result ([IO.File]::Exists("$Root\mods\dedicated-2.jar") -and ![IO.File]::Exists("$Root\mods\dedicated-1.jar")) 'Managed mod replacement'
    $copy=@(Get-McBackup)[0]
    Check-Result ($copy.Exists -and (Get-ContentDigest $copy.FullName SHA256).Hash -eq (Read-MetaText ($copy.FullName+'.sha256'))) 'Pre-update backup digest'
    $zip=[IO.Compression.ZipFile]::OpenRead($copy.FullName)
    try{Check-Result ($null -ne $zip.GetEntry('mods/dedicated-1.jar') -and !$zip.GetEntry('mods/dedicated-2.jar')) 'Backup contains original mod'}finally{$zip.Dispose()}
    Check-Result ((Read-MetaText "$Root\config\local.json") -eq '{"user":true}') 'Existing configuration preserved'
    Check-Result ((Read-MetaText "$Root\config\defaults.json") -eq '{"version":"2"}') 'Pristine settings upgraded'
    Expect-Failure {Invoke-PackOperation $v2} 'уже установлена'
    $null=Invoke-ContentOperation @{op='contentRollback'}
    Check-Result ([IO.File]::Exists("$Root\mods\dedicated-1.jar") -and ![IO.File]::Exists("$Root\mods\dedicated-2.jar")) 'Atomic rollback'
    Check-Result ((Read-MetaText "$Root\config\defaults.json") -eq '{"version":"1"}') 'Default settings rolled back'
    [IO.File]::AppendAllText("$Root\mods\dedicated-1.jar",'modified')
    Expect-Failure {Invoke-PackOperation $v2} 'изменён извне'
    foreach($kind in 'curse','mrpack'){
        $ext=if($kind -eq 'curse'){'zip'}else{'mrpack'}
        $archive="$base\manifest.$ext"
        $zip=[IO.Compression.ZipFile]::Open($archive,'Create')
        try{
            if($kind -eq 'curse'){
                $manifest=@{name='Test';manifestType='minecraftModpack';manifestVersion=1;overrides='overrides';version='2';files=@()
                    minecraft=@{version='1.21.1';modLoaders=@(@{id='fabric-0.16.0';primary=$true})}}
                Add-TestText $zip 'manifest.json' ($manifest|ConvertTo-Json -Compress -Depth 6)
                Add-TestJar $zip 'servermod' '1' 'server' 'overrides/'
            }else{
                $manifest=@{name='MR';versionId='1';formatVersion=1;game='minecraft';dependencies=@{minecraft='1.21.1';'fabric-loader'='0.16.0'}
                    files=@(@{path='mods/client.jar';env=@{server='unsupported'};downloads=@()})}
                Add-TestText $zip 'modrinth.index.json' ($manifest|ConvertTo-Json -Compress -Depth 6)
                Add-TestJar $zip 'servermod' '1' 'server' 'server-overrides/'
                Add-TestText $zip 'overrides/config/pref.json' '{"side":"client"}'
                Add-TestText $zip 'server-overrides/config/pref.json' '{"side":"server"}'
            }
        }finally{$zip.Dispose()}
        $desc=Invoke-PackOperation @{op='packInspect';pack=@{source='local';path=$archive};packPath=$archive}
        Check-Result ($desc.format -eq $kind -and $desc.core -eq 'Fabric' -and $desc.pickedBuild -eq '0.16.0' -and $desc.version -eq '1.21.1') "$kind metadata"
        $desc.packPath=$archive;$desc.build='0.13.0';$desc.template='custom'
        $folder=[IO.Directory]::CreateDirectory("$base\$kind").FullName
        Expect-Failure {Install-PanelPack $folder $desc} 'Версия игры или загрузчика'
        $desc.build=$desc.pickedBuild
        $null=Install-PanelPack $folder $desc
        Check-Result ([IO.File]::Exists("$folder\mods\servermod-1.jar") -and [IO.Directory]::GetFiles("$folder\mods",'*.jar').Count -eq 1) "$kind override install"
        if($kind -eq 'mrpack'){Check-Result ((Read-MetaText "$folder\config\pref.json") -eq '{"side":"server"}') 'Server overrides take precedence'}
    }
    if($Online){
        $q=@{op='packSearch';source='modrinth';loader='fabric';query='Server Optimization';sort='downloads';version='26.3'}
        $hits=Invoke-PackOperation $q
        Check-Result ('2wkV8mHp' -in $hits.items.id) 'Modrinth search'
        $q.op='packVersions';$q.project='2wkV8mHp'
        $list=Invoke-PackOperation $q
        Check-Result ('dN9OOTOB' -in $list.items.versionId) 'Modrinth versions'
        $q.versionId='dN9OOTOB'
        $desc=Invoke-PackOperation @{op='packInspect';pack=$q}
        Check-Result ($desc.core -eq 'Fabric' -and $desc.version -eq '26.3' -and $desc.pickedBuild -eq '0.20.1') 'MRPACK loader and Minecraft'
        $desc.build=$desc.pickedBuild;$desc.template='custom'
        $folder=[IO.Directory]::CreateDirectory("$base\online").FullName
        $null=Install-PanelPack $folder $desc
        Check-Result ([IO.Directory]::GetFiles("$folder\mods",'*.jar').Count -eq 11) 'Verified 11 real server mods'
    }
    Write-Output "PASS $script:passed"
}finally{
    $env:LOCALAPPDATA=$oldData;$env:CRAFT_PATH=$oldPath;$env:CRAFT_MODE=$oldMode
    $dir=(Resolve-Path -LiteralPath $base).Path
    if([IO.Path]::GetDirectoryName($dir) -eq $PSScriptRoot -and [IO.Path]::GetFileName($dir) -match '^pack-qa-[a-f0-9]{8}$' -and !([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint)){
        Remove-Item -Recurse -LiteralPath $dir -Force
    }
}
