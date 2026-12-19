param([switch]$Benchmark,[switch]$Baseline)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$panel=[IO.Path]::GetFullPath("$PSScriptRoot\..\panel")
$fixture=Join-Path $PSScriptRoot ("storage25-"+[guid]::NewGuid().ToString("N").Substring(0,10))
$oldLocal=$env:LOCALAPPDATA
$oldPath=$env:CRAFT_PATH
$oldMode=$env:CRAFT_MODE

function Assert-Storage($ok,[string]$message) {
    if (!$ok) { throw $message }
}
function Assert-Rejected([scriptblock]$action,[string]$pattern) {
    try { $null=& $action } catch { if ($_.Exception.Message -notmatch $pattern) {throw}; return }
    throw "Expected error matching $pattern"
}
function Measure-Storage([string]$Name,[scriptblock]$Action) {
    $null=& $Action
    $samples=foreach ($i in 1..7) {
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $start=[GC]::GetAllocatedBytesForCurrentThread()
        $null=& $Action
        $bytes=[GC]::GetAllocatedBytesForCurrentThread()-$start
        $watch.Stop()
        @{ms=$watch.Elapsed.TotalMilliseconds;bytes=$bytes}
    }
    $ms=[math]::Round(($samples.ms|Sort-Object)[3],3)
    $allocated=($samples.bytes|Sort-Object)[3]
    "$Name median_ms=$ms median_thread_bytes=$allocated samples=7"
}

try {
    $env:LOCALAPPDATA="$fixture\local"
    $env:CRAFT_PATH="$fixture\server"
    $env:CRAFT_MODE='managed'
    $Server=@{legacy=$false}
    $LevelName='world';$Core='Fabric';$Version='26.4'
    $null=[IO.Directory]::CreateDirectory($env:CRAFT_PATH)
    . "$panel\Library.ps1"
    . "$panel\native\Common.ps1"
    . "$panel\native\Archive.ps1"
    . "$panel\Content.ps1"
    . "$panel\Files.ps1"
    function Get-ContentHttp { throw 'No network allowed in this test' }
    function Get-ContentReleases {
        $script:scanCount=$cp.inventory.Count
        return @{rel='installed'}
    }
    function Enter-McLock { [IO.File]::Open("$State\qa.lock",'OpenOrCreate','ReadWrite','None') }
    foreach ($sub in 'mods','.craftpanel','.craftpanel-content','world\region') {
        $null=[IO.Directory]::CreateDirectory("$Root\$sub")
    }
    [IO.File]::WriteAllText("$Root\server.properties",'level-name=world')
    [IO.File]::WriteAllText("$Root\world\level.dat",'fixture')
    [IO.File]::WriteAllText("$Root\world\session.lock",'lock')
    for ($i=0;$i -lt 400;$i++) {
        $dir="$Root\world\region\$($i % 10)"
        if ($i -lt 10) { $null=[IO.Directory]::CreateDirectory($dir) }
        [IO.File]::WriteAllText("$dir\$i.mca","region-$i")
    }
    [IO.File]::SetAttributes("$Root\world\region\0\0.mca",[IO.FileAttributes]::Hidden)
    for ($i=0;$i -lt 40;$i++) {
        $name="m$i.jar"
        if ($i -eq 39) { $name+='.disabled' }
        $json='{"id":"m'+$i+'","version":"1","name":"Мод","depends":{"m0":"*"}}'
        $zip=[IO.Compression.ZipFile]::Open("$Root\mods\$name",'Create')
        try {
            $writer=[IO.StreamWriter]::new($zip.CreateEntry('fabric.mod.json').Open(),$Utf)
            try { $writer.Write($json) } finally { $writer.Dispose() }
        } finally { $zip.Dispose() }
    }
    [IO.File]::WriteAllText("$Root\.craftpanel-content\files.json",'{"files":[{"file":"mods/m0.jar","source":"modrinth","project":"fixture","rel":"installed"}]}')
    $check=@{op='contentCheck';file='mods/m0.jar'}
    $zip=[IO.Compression.ZipFile]::OpenRead("$Root\mods\m0.jar")
    try {
        $entry=$zip.GetEntry('fabric.mod.json')
        Assert-Storage ((Read-ContentEntry $entry $entry.Length) -match 'Мод') 'UTF8 or exact limit'
        Assert-Rejected {Read-ContentEntry $entry ($entry.Length-1)} 'слишком велик'
        Assert-Rejected {Read-ContentEntry $null} 'отсутствует'
        if (!$Baseline) {
            $bad=[pscustomobject]@{Length=1}
            $bad | Add-Member -MemberType ScriptMethod -Name Open -Value { [IO.MemoryStream]::new([byte[]](65,66)) }
            Assert-Rejected {Read-ContentEntry $bad} 'ограничение манифеста'
            $wide=[pscustomobject]@{Length=1}
            $wide | Add-Member -MemberType ScriptMethod -Name Open -Value { [IO.MemoryStream]::new([byte[]](208,144)) }
            Assert-Rejected {Read-ContentEntry $wide} 'ограничение манифеста'
            $wide.Length=3
            Assert-Rejected {Read-ContentEntry $wide} 'Неполный'
        }
        if ($Benchmark) {
            "PowerShell=$($PSVersionTable.PSVersion) entry_bytes=$($entry.Length) baseline=$Baseline"
            Measure-Storage 'manifest x100' { for ($j=0;$j -lt 100;$j++) { $null=Read-ContentEntry $entry } }
            Measure-Storage 'contentCheck 1 of 40 offline' { Invoke-ContentOperation $check }
            Measure-Storage 'contentList 40 JARs' { Invoke-ContentOperation @{op='contentList'} }
            Measure-Storage 'archive walk 401 files' { Get-McArchiveFile "$Root\world" }
            Measure-Storage 'verified ZIP 443 files' { New-McBackup 6>$null }
        }
    } finally { $zip.Dispose() }
    Assert-Storage (Invoke-ContentOperation $check).current 'Installed release not matched'
    if (!$Baseline) { Assert-Storage ($script:scanCount -eq 1) "Read $script:scanCount jars for one update" }
    Assert-Storage ((Invoke-ContentOperation @{op='contentList'}).items.Count -eq 40) 'Missing jars'
    Assert-Rejected {Invoke-ContentOperation @{op='contentManage';file=$check.file;action='off'}} 'зависимый компонент'
    foreach ($file in 'mods/m39.jar.disabled','mods/../mods/m0.jar','mods/*.jar','') {
        Assert-Rejected {Invoke-ContentOperation @{op='contentCheck';file=$file}} 'включённый компонент'
    }
    $files=@(Get-McArchiveFile "$Root\world")
    Assert-Storage ($files.Count -eq 401 -and '0.mca' -in $files.Name -and 'session.lock' -notin $files.Name) 'Wrong backup file selection'
    $link="$Root\world\junction"
    $null=New-Item -ItemType Junction -Path $link -Target "$Root\mods"
    try {
        Assert-Rejected { Get-McArchiveFile "$Root\world" } 'Ссылка'
        if (!$Baseline) {
            Assert-Rejected {Assert-McArchiveSource "$link\m0.jar" "$Root\world"} 'Ссылка'
            Assert-Rejected {Assert-McArchiveSource "$Root\world\..\server.properties" "$Root\world"} 'Недопустимый путь'
            Assert-Rejected {Assert-McArchiveSource "$Root\world\session.lock" "$Root\world"} 'Недопустимый путь'
        }
    } finally { [IO.Directory]::Delete($link) }
    $copy=New-McBackup 6>$null
    Assert-Storage ((Get-FileHash -LiteralPath $copy).Hash -eq [IO.File]::ReadAllText("$copy.sha256")) 'Backup hash mismatch'
    $zip=[IO.Compression.ZipFile]::OpenRead($copy)
    try {
        Assert-Storage ($zip.GetEntry('world/region/0/0.mca') -and !$zip.GetEntry('world/session.lock')) 'Wrong archive entries'
    } finally { $zip.Dispose() }
    $req=@{worldPath="$Root\world";label='copy'}
    $pin=[IO.File]::Open("$Root\world\session.lock",'Open','Read','None')
    try { Assert-Rejected {Import-PanelWorld $req} 'Закройте' } finally { $pin.Dispose() }
    $null=Import-PanelWorld $req
    Assert-Storage ([IO.File]::Exists("$Root\copy\level.dat") -and ![IO.File]::Exists("$Root\copy\session.lock")) 'Import failed'
    if (!$Baseline) {
        $null=[IO.Directory]::CreateDirectory("$Root\list\backups")
        for ($i=1;$i -le 501;$i++) {
            [IO.File]::WriteAllText("$Root\list\$i.txt",'')
            if ($i -lt 499) {continue}
            $list=Invoke-FileOperation @{op='fileList';relative='list'}
            Assert-Storage ($list.rows.Count -eq [math]::Min(500,$i) -and $list.limited -eq ($i -gt 500) -and 'backups' -notin $list.rows.name) "List limit $i"
        }
    }
    'PASS storage25'
} finally {
    $env:LOCALAPPDATA=$oldLocal
    $env:CRAFT_PATH=$oldPath
    $env:CRAFT_MODE=$oldMode
    if ([IO.Directory]::Exists($fixture)) {
        $resolved=(Resolve-Path -LiteralPath $fixture).ProviderPath
        if ($resolved -ne $fixture -or [IO.Path]::GetDirectoryName($resolved) -ne $PSScriptRoot -or [IO.File]::GetAttributes($resolved) -band [IO.FileAttributes]::ReparsePoint -or [IO.Directory]::Exists("$resolved\server\world\junction")) { throw 'Unexpected fixture path' }
        [IO.Directory]::Delete($resolved,$true)
    }
}
