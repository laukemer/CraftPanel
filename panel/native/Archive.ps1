param([switch]$DeferredContext)
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (!$DeferredContext) { $BackupRoot=Join-Path $Root 'backups' }
function Get-McArchiveFile([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    # Keep one enumerator per directory depth. Children already have attributes.
    $walk=[Collections.Generic.Stack[Collections.IEnumerator]]::new()
    try {
        while ($item) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Ссылка в составе копии $($item.FullName). Архивация приостановлена." }
            if ($item -is [IO.DirectoryInfo]) {
                $walk.Push($item.EnumerateFileSystemInfos().GetEnumerator())
            } elseif ($item.Name -ne 'session.lock') { $item }
            $item=$null
            while ($walk.Count) {
                if ($walk.Peek().MoveNext()) { $item=$walk.Peek().Current;break }
                $walk.Pop().Dispose()
            }
        }
    } finally { while ($walk.Count) { $walk.Pop().Dispose() } }
}
function Assert-McArchiveSource([string]$Path,[string]$Base) {
    # The inventory may be old by the time the backup or import reaches a file.
    if (!$Path.StartsWith("$Base\",[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFullPath($Path) -ne $Path -or [IO.Path]::GetFileName($Path) -eq 'session.lock') {throw "Недопустимый путь $Path"}
    $current=$Base
    foreach ($part in $Path.Substring($Base.Length).Split('\')) {
        if ($part) { $current=[IO.Path]::Combine($current,$part) }
        if ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint) {throw "Ссылка в составе копии $current. Архивация приостановлена."}
    }
}
function Get-McBackup {
    if(![IO.Directory]::Exists($BackupRoot)){return}
    Get-ChildItem -LiteralPath $BackupRoot -File -Filter 'MC264-*.zip' | Where-Object { $_.Name -match '^MC264-([\p{L}\d _.-]{1,100})\.zip$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | Sort-Object LastWriteTimeUtc -Descending
}
function Test-McArchive([string]$Path,[hashtable]$Originals) {
    $zip=[IO.Compression.ZipFile]::OpenRead($Path)
    try {
        if($zip.Entries.Count -gt 250000){throw 'В архиве слишком много файлов.'}
        $size=0L
        $seen=@{}
        foreach ($entry in $zip.Entries) {
            $name=$entry.FullName
            if ($name -match '(^/|\\|:|(^|/)\.\.?(/|$)|//|[. ](/|$))' -or $seen.ContainsKey($name)) { throw "Неверный путь ZIP $name" }
            if (!$name -or $name.Length -gt 235 -or $name -match '[\x00-\x1f<>|?*"]|(^|/)(?:con|nul|prn|aux|com[1-9]|lpt[1-9])(?:\.|/|$)' -or (($entry.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000){throw 'Недопустимый объект в ZIP.'}
            if($entry.Length -gt 32GB -or $size -gt (128GB-$entry.Length)){throw 'Превышен допустимый размер архива.'}
            $seen[$name]=$true
            if ($Originals) {
                if (!$Originals.ContainsKey($name)) { throw "Лишняя запись $name" }
                $inputStream=$entry.Open()
                try { $actual=(Get-FileHash -InputStream $inputStream -Algorithm SHA256).Hash }
                finally { $inputStream.Dispose() }
                if ($Originals[$name] -ne $actual) { throw "Ошибка данных $name" }
            }
            $size+=$entry.Length
        }
        $proxy=($seen.ContainsKey('velocity.toml') -or $seen.ContainsKey('config.yml')) -and @($seen.Keys | Where-Object {$_ -match '^[^/]+\.jar$'}).Count
        if ((!$seen.ContainsKey('server.properties') -and !$proxy) -or ($Originals -and $Originals.Count -ne $seen.Count)) {throw 'Неполный архив сервера.'}
        if ($Originals -and [IO.File]::Exists("$Root\$LevelName\level.dat") -and !$seen.ContainsKey("$LevelName/level.dat")){throw 'Активный мир отсутствует в архиве.'}
        if ($Server.legacy -and !$seen.ContainsKey('world/level.dat')){throw 'В архиве нет исходного мира Fabric.'}
        return $size
    } finally { $zip.Dispose() }
}
function New-McBackup {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$LiveSession='')
    if (!$PSCmdlet.ShouldProcess($BackupRoot,'Создать архив')) { throw 'Создание копии отменено.' }
    if(![IO.Directory]::Exists($BackupRoot)){$null=[IO.Directory]::CreateDirectory($BackupRoot)}
    if([IO.File]::GetAttributes($BackupRoot) -band [IO.FileAttributes]::ReparsePoint){throw 'Папка архивов не должна быть ссылкой.'}
    $compression=if($VaultCompression -in 'Fastest','Optimal','NoCompression'){$VaultCompression}else{'Fastest'}
    $sources=@('world','config','mods','libraries','tools','server.jar','fabric-server-launch.jar','fabric-server-launcher.properties','server.properties','server-icon.png','eula.txt','banned-ips.json','banned-players.json','ops.json','whitelist.json','usercache.json','STOP.ps1','README_RU.md')
    $sources+=@(Get-ChildItem -LiteralPath $Root -File -Filter '*.bat' | Select-Object -ExpandProperty Name)
    if (!$Server.legacy) {
        $sources=@(Get-ChildItem -LiteralPath $Root -Force | Where-Object { $_.Name -notin 'backups','logs','.craftpanel','cache','crash-reports','state','.playit','playit.toml' -and $_.Name -notlike 'restored-*' }| ForEach-Object {$_.Name})
    }
    if ($Server.legacy -and ![IO.File]::Exists("$Root\$LevelName\level.dat")) { throw 'Нет world\level.dat. Копия не создана.' }
    if(!$Server.legacy -and [IO.File]::Exists("$Root\.craftpanel\engine.json")){$sources+='.craftpanel\engine.json'}
    $items=@(foreach ($n in $sources) {
        $path=Join-Path $Root $n
        if (Test-Path -LiteralPath $path) { Get-McArchiveFile $path }
    })
    $total=($items | Measure-Object Length -Sum).Sum
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($BackupRoot)).AvailableFreeSpace -lt (1GB+$total*1.1)){throw 'Недостаточно места в хранилище.'}
    $file=Join-Path $BackupRoot ('MC264-'+$(if($ScheduledCopy){'auto-'}else{''})+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.zip')
    $temp="$file.partial"
    $hashes=@{}
    Write-Information -InformationAction Continue -MessageData "Сохраняю файлы ($($items.Count)) и настройки в ZIP..."
    try{
    $zip=[IO.Compression.ZipFile]::Open($temp,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($item in $items) {
            $rel=$item.FullName.Substring($Root.Length+1).Replace('\','/')
            Assert-McArchiveSource $item.FullName $Root
            $src=[IO.File]::Open($item.FullName,'Open','Read',([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            try{
                $hashes[$rel]=(Get-FileHash -InputStream $src -Algorithm SHA256).Hash
                $src.Position=0
                $entry=$zip.CreateEntry($rel,[IO.Compression.CompressionLevel]$compression)
                $stream=$entry.Open()
                try{$src.CopyTo($stream)}finally{$stream.Dispose()}
                if([IO.File]::GetLastWriteTimeUtc($item.FullName) -ne $item.LastWriteTimeUtc){throw "Файл изменился во время сохранения $rel. Повторите после остановки."}
            }finally{$src.Dispose()}
        }
    } finally { $zip.Dispose() }
    Write-Information -InformationAction Continue -MessageData 'Проверяю SHA-256 каждого файла после чтения из архива...'
    $null=Test-McArchive $temp $hashes
    $sum=(Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash
    if($LiveSession -and (Get-McSession).Id -cne $LiveSession){[IO.File]::Delete($temp);throw 'Сеанс сервера изменился. Архив отменён.'}
    [IO.File]::Move($temp,$file)
    Save-McText "$file.sha256" $sum
    Write-Information -InformationAction Continue -MessageData "Проверено $file"
    return $file
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
}
function Restore-McBackup([IO.FileInfo]$File) {
    $path=$File.FullName
    if ($File.DirectoryName -ne $BackupRoot -or $File.Name -notmatch '^MC264-[\p{L}\d _.-]{1,100}\.zip$') { throw 'Выберите собственную резервную копию.' }
    $expected=(Read-MetaText "$path.sha256" 256).Trim()
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $expected) { throw 'SHA-256 архива не совпадает. Восстановление отменено.' }
    $space=Test-McArchive $path $null
    if ((Get-McFree) -lt $space+13GB) { throw 'Мало места для восстановления.' }
    $target=Join-Path $Root ('restored-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    if (Test-Path -LiteralPath $target) { throw 'Папка уже занята.' }
    Expand-VaultZip $path $target
    if ($Server.legacy){Copy-Item -LiteralPath "$Root\runtime" -Destination $target -Recurse}
    Write-Information -InformationAction Continue -MessageData "Восстановлено в $target. Исходная папка осталась без изменений."
    Write-Information -InformationAction Continue -MessageData 'Подключите восстановленную папку, когда исходный сервер остановлен.'
    return $target
}
