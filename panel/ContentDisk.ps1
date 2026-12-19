Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-ContentContext([string]$ServerRoot,[string]$GameVersion,[string]$ServerCore) {
    if ($GameVersion -notmatch '^[a-z0-9._-]{1,48}$') { throw 'Проверьте версию Minecraft.' }
    $base=[IO.Path]::GetFullPath($ServerRoot).TrimEnd('\')
    if (![IO.Directory]::Exists($base) -or $base.Length -lt 4 -or $base.StartsWith('\\') -or ([IO.File]::GetAttributes($base) -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Недоступная папка сервера.'
    }
    $core=$ServerCore.ToLowerInvariant()
    $loaders=@(switch ($core) {
        'purpur' {'purpur';'paper';'spigot';'bukkit'}
        'paper' {'paper';'spigot';'bukkit'}
        'spigot' {'spigot';'bukkit'}
        'quilt' {'quilt';'fabric'}
        default {$core}
    })
    $folder=if ($core -in 'paper','purpur','spigot','bukkit','folia') {'plugins'} elseif ($core -in 'fabric','forge','neoforge','quilt') {'mods'} else {''}
    return @{
        root=$base;version=$GameVersion;core=$core;folder=$folder;loaders=$loaders
        curseLoader=@{fabric=4;neoforge=6;forge=1;quilt=5}[$core]
        inventory=@{};installed=@{};new=@{};old=@{};ids=@{};resolved=@{};bad=@{};downloads=@{};total=0L
        skipped=0;pack=$false;packName='';metadata=@{}
    }
}
function Get-ContentPath([string]$Relative,[switch]$Parent) {
    $parts=$Relative.Replace('\','/').Split('/')
    $current=$cp.root
    for ($i=0;$i -lt $parts.Length;$i++) {
        $part=$parts[$i]
        if ($part -notmatch '^[\w. +@()#-]{1,190}$' -or $part -match '(^[ ]|[ .]$|^(con|aux|prn|nul|com\d|lpt\d)(\.|$))') {
            throw "Недопустимое имя файла $part"
        }
        $current=[IO.Path]::Combine($current,$part)
        try { $a=[IO.File]::GetAttributes($current) } catch [IO.FileNotFoundException],[IO.DirectoryNotFoundException] {
            if ($Parent -and $i -lt $parts.Length-1) { $null=[IO.Directory]::CreateDirectory($current) }
            continue
        }
        if ($a -band [IO.FileAttributes]::ReparsePoint) { throw "Ссылка в пути $part" }
    }
    return $current
}
function Test-ContentTarget([string]$Relative) {
    if ($Relative -notmatch '^(mods|plugins)/[^/\\]+\.jar(?:\.disabled)?$' -and
        $Relative -notmatch '^config/(?:[\w+ .-]+/){0,8}[\w. +()-]+\.(cfg|json|json5|toml|conf|properties|ya?ml)$' -and
        $Relative -notin '.craftpanel-content/files.json','.craftpanel-content/pack.json','plugins/Geyser-Spigot/config.yml') { throw "Запрещённый путь установки $Relative" }
    if ($Relative -match '^config/(panel-profiles.json|DistantHorizons.toml)$') { throw "Удалите конфликт настроек $Relative" }
    $null=Get-ContentPath $Relative
}
function Get-ContentDigest([string]$LiteralPath,[ValidateSet('SHA256','SHA512','SHA1')][string]$Algorithm) {
    $stream=[IO.File]::OpenRead($LiteralPath)
    try {
        $hash=[Security.Cryptography.HashAlgorithm]::Create($Algorithm)
        try {return @{Hash=[BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')}}
        finally {$hash.Dispose()}
    } finally {$stream.Dispose()}
}
function Get-ContentHash([string]$File,[string]$Hash) {
    $algo=switch ($Hash.Length) {40 {'SHA1'} 64 {'SHA256'} 128 {'SHA512'} default { throw 'Нет контрольной суммы.' }}
    return (Get-ContentDigest -LiteralPath $File -Algorithm $algo).Hash
}
function Read-ContentEntry($Entry,[int]$Limit=1MB) {
    if (!$Entry -or $Entry.Length -lt 0 -or $Entry.Length -gt $Limit) {throw 'Манифест отсутствует или слишком велик.'}
    # ZIP records bytes. Bound the raw read before decoding any BOM or multibyte text.
    $bytes=[byte[]]::new([int]$Entry.Length)
    $stream=$Entry.Open()
    try {
        $at=0
        while ($at -lt $bytes.Length) {
            $read=$stream.Read($bytes,$at,$bytes.Length-$at)
            if (!$read) {throw 'Неполный манифест.'}
            $at+=$read
        }
        if ($stream.ReadByte() -ne -1) {throw 'Превышено ограничение манифеста.'}
    } finally { $stream.Dispose() }
    $r=[IO.StreamReader]::new([IO.MemoryStream]::new($bytes),[Text.Encoding]::UTF8)
    try { return $r.ReadToEnd() } finally { $r.Dispose() }
}
function Read-ContentJar([string]$Path) {
    $z=[IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $name='';$versionName='';$deps=@();$blocks=@();$clientOnly=$false
        $type=switch ($cp.core) {
            'fabric' {'fabric.mod.json'}
            'quilt' {if ($z.GetEntry('quilt.mod.json')){'quilt.mod.json'}else{'fabric.mod.json'}}
            'neoforge' {if ($z.GetEntry('META-INF/neoforge.mods.toml')){'META-INF/neoforge.mods.toml'}else{'META-INF/mods.toml'}}
            'forge' {if ($z.GetEntry('META-INF/mods.toml')){'META-INF/mods.toml'}else{'mcmod.info'}}
            default {if ($cp.core -notin 'spigot','bukkit' -and $z.GetEntry('paper-plugin.yml')) {'paper-plugin.yml'} else {'plugin.yml'}}
        }
        $raw=Read-ContentEntry $z.GetEntry($type)
        switch ($type) {
            'fabric.mod.json' {
                $m=ConvertFrom-Json -InputObject $raw
                $name=$m.id;$versionName=$m.version;$clientOnly=$m.environment -eq 'client'
                if ($m.breaks) {$blocks=@($m.breaks.PSObject.Properties|Where-Object Value -eq '*' |ForEach-Object Name)}
                if ($m.depends) {$deps=@($m.depends.PSObject.Properties.Name)}
            }
            'quilt.mod.json' {
                $m=(ConvertFrom-Json -InputObject $raw).quilt_loader
                $name=$m.id;$versionName=$m.version
            }
            {$_ -like '*.yml'} {
                if ($raw -match '(?im)^\s*name\s*:\s*["'']?([\w.-]+)') {$name=$Matches[1]}
                if ($raw -match '(?im)^\s*version\s*:\s*["'']?([\w+.-]+)') {$versionName=$Matches[1]}
                if ($raw -match '(?im)^depend\s*:\s*\[([^\]]+)\]') {$deps=@($Matches[1] -split ','|ForEach-Object {$_.Trim(" '""")})}
            }
            default {
                if ($raw -match '(?im)^\s*"?modId"?\s*[=:]\s*["'']?([\w.-]+)') {$name=$Matches[1]}
            }
        }
        if (!$name -or $name -notmatch '^[\w.-]{1,100}$') {throw 'Не распознан идентификатор JAR.'}
        return @{id=$name;ver=$versionName;deps=$deps;breaks=$blocks;client=$clientOnly}
    } finally { $z.Dispose() }
}
function Read-ContentInventory([string]$OnlyFile='') {
    $meta=Get-ContentPath '.craftpanel-content/files.json'
    if ([IO.File]::Exists($meta)) {
        if ((Get-Item -LiteralPath $meta -Force).Length -gt 3MB) {throw 'Повреждён индекс контента.'}
        $entries=([IO.File]::ReadAllText($meta) | ConvertFrom-Json).files
        foreach ($entry in $entries) { if ($entry.file) { $cp.metadata[$entry.file]=$entry } }
    }
    if (!$cp.folder) {return}
    $dir=Get-ContentPath $cp.folder
    if (![IO.Directory]::Exists($dir)) {return}
    foreach ($f in [IO.Directory]::EnumerateFiles($dir)) {
        $leaf=[IO.Path]::GetFileName($f)
        if ($leaf -notmatch '\.jar(?:\.disabled)?$') {continue}
        $rel=$cp.folder+'/'+$leaf
        if ($OnlyFile -and !$rel.Equals($OnlyFile,[StringComparison]::OrdinalIgnoreCase)) {continue}
        $path=Get-ContentPath $rel
        $m=$cp.metadata[$rel]
        $jar=$null
        try { $jar=Read-ContentJar $path } catch { }
        $info=@{file=$rel;name=$leaf;title=$m.title;source=$m.source;project=$m.project;rel=$m.rel;label=$m.label;deps=$m.deps;
          enabled=$leaf -notmatch '\.disabled$';size=([IO.FileInfo]::new($path)).Length;jarId=$jar.id;requires=$jar.deps;conflicts=$jar.breaks;ver=$jar.ver}
        if ($m.project) { $cp.installed[$m.source+':'+$m.project]=$rel }
        if ($jar.id) { $cp.ids[$jar.id]=$rel }
        $cp.inventory[$rel]=$info
    }
}
function Start-ContentBatch {
    $cp.tx=[guid]::NewGuid().ToString('N')
    $cp.home='.craftpanel-content/history/'+$cp.tx
    $cp.work=Get-ContentPath ($cp.home+'/future') -Parent
    $cp.temp=[Collections.Generic.List[string]]::new()
}
function New-ContentScratch {
    $file=Get-ContentPath ($cp.home+'/'+[guid]::NewGuid().ToString('N')+'.part')
    $cp.temp.Add($file)
    return $file
}
function Clear-ContentScratch {
    foreach ($file in $cp.temp) {
        if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
    }
}
function Add-ContentRemoval([string]$Relative) {
    Test-ContentTarget $Relative
    $src=Get-ContentPath $Relative
    if (![IO.File]::Exists($src)) {throw "Файл уже изменён. Обновите список."}
    $digest=(Get-ContentDigest -LiteralPath $src -Algorithm SHA256).Hash
    if ($cp.metadata[$Relative].hash -and $cp.metadata[$Relative].hash -ne $digest) {throw 'Файл изменён извне. Обновление отменено.'}
    $cp.old[$Relative]=$digest
    $cp.metadata.Remove($Relative)
}
function Add-ContentWrite([string]$Relative,[string]$Path,$Record) {
    Test-ContentTarget $Relative
    if ($cp.new.ContainsKey($Relative) -or ([IO.File]::Exists((Get-ContentPath $Relative)) -and !$cp.old.ContainsKey($Relative))) {
        throw "Уже существует $Relative. Конфликт имён."
    }
    $sha=(Get-ContentDigest -LiteralPath $Path -Algorithm SHA256).Hash
    $cp.new[$Relative]=@{path=$Path;hash=$sha}
    if ($Record) {
        $cp.metadata[$Relative]=@{file=$Relative;source=$Record.source;project=$Record.id;rel=$Record.rel;title=$Record.title;label=$Record.label;hash=$sha;deps=@($Record.deps)}
    }
}
function Get-ContentPointer {
    $path=Get-ContentPath '.craftpanel-content/latest'
    if (![IO.File]::Exists($path)) {return ''}
    $value=[IO.File]::ReadAllText($path).Trim()
    if ($value -notmatch '^[0-9a-f]{32}$') {throw 'Повреждена ссылка на резервную копию.'}
    return $value
}
function Set-ContentPointer([string]$Value) {
    $path=Get-ContentPath '.craftpanel-content/latest'
    if (!$Value) { if ([IO.File]::Exists($path)){[IO.File]::Delete($path)}; return }
    if ($Value -notmatch '^[a-f0-9]{32}$') {throw 'Повреждён журнал изменений.'}
    $tmp=New-ContentScratch
    [IO.File]::WriteAllText($tmp,$Value)
    if ([IO.File]::Exists($path)) { [IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($tmp,$path) }
}
function Complete-ContentBatch([switch]$Undo,[string]$Previous) {
    if (!$Undo) {
        $Previous=Get-ContentPointer
        $index='.craftpanel-content/files.json'
        if ([IO.File]::Exists((Get-ContentPath $index))) { Add-ContentRemoval $index }
        $tmp=New-ContentScratch
        [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject @{files=@($cp.metadata.Values)} -Depth 9 -Compress))
        Add-ContentWrite $index $tmp $null
    }
    $changes=@(foreach($name in (@($cp.old.Keys)+@($cp.new.Keys) | Sort-Object -Unique)) {
        [pscustomobject]@{file=$name;before=$cp.old[$name];after=$cp.new[$name].hash}
    })
    foreach ($d in $changes) {
        if ($d.before) {
            $saved=Get-ContentPath ($cp.home+'/previous/'+$d.file) -Parent
            [IO.File]::Copy((Get-ContentPath $d.file),$saved)
            if ((Get-ContentDigest -LiteralPath $saved -Algorithm SHA256).Hash -ne $d.before) { throw 'Копия не прошла проверку.' }
        }
    }
    $journal=Get-ContentPath ($cp.home+'/changes.json')
    [IO.File]::WriteAllText($journal,(ConvertTo-Json -InputObject @{prior=$Previous;changes=$changes} -Depth 6 -Compress))
    $done=[Collections.Generic.List[object]]::new()
    try {
        foreach ($d in $changes) {
            $f=Get-ContentPath $d.file -Parent
            if ($d.before -and (Get-ContentDigest -LiteralPath $f -Algorithm SHA256).Hash -ne $d.before) {throw 'Файл изменён извне.'}
            if ($d.after -and $d.before) { [IO.File]::Replace($cp.new[$d.file].path,$f,[System.Management.Automation.Language.NullString]::Value) }
            elseif ($d.after) { [IO.File]::Move($cp.new[$d.file].path,$f) }
            else { [IO.File]::Delete($f) }
            $done.Add($d)
        }
        if ($Undo) { Set-ContentPointer $Previous } else { Set-ContentPointer $cp.tx }
    } catch {
        $err=$_.Exception.Message
        $failed=@()
        $done.Reverse()
        foreach ($d in $done) {
            try {
                $f=Get-ContentPath $d.file
                if ($d.after -and (Get-ContentDigest -LiteralPath $f -Algorithm SHA256).Hash -ne $d.after) {throw 'Файл изменён извне.'}
                if ($d.before) { [IO.File]::Copy((Get-ContentPath ($cp.home+'/previous/'+$d.file)),$f,[bool]$d.after) }
                else { [IO.File]::Delete($f) }
            } catch { $failed+=$d.file }
        }
        if ($failed.Count) { throw "$err Требуется ручное восстановление $failed из $($cp.home)." }
        throw "$err Изменения отменены."
    }
}
function Undo-ContentBatch {
    $previous=Get-ContentPointer
    if (!$previous) {throw 'Нет изменений для отмены.'}
    $homeDir='.craftpanel-content/history/'+$previous
    $doc=[IO.File]::ReadAllText((Get-ContentPath ($homeDir+'/changes.json'))) | ConvertFrom-Json
    foreach ($d in $doc.changes) {
        Test-ContentTarget $d.file
        if ($d.after) {
            Add-ContentRemoval $d.file
            if ($cp.old[$d.file] -ne $d.after) {throw 'Содержимое изменено вручную. Откат отменён.'}
        }
        if ($d.before) {
            $src=Get-ContentPath ($homeDir+'/previous/'+$d.file)
            $tmp=New-ContentScratch
            [IO.File]::Copy($src,$tmp)
            Add-ContentWrite $d.file $tmp $null
            if ($cp.new[$d.file].hash -ne $d.before) {throw 'Контрольная сумма резервной копии не совпадает.'}
        }
    }
    Complete-ContentBatch -Undo -Previous $doc.prior
    return 'Последняя операция отменена.'
}
