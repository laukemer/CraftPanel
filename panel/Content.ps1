. "$PSScriptRoot\ContentSources.ps1"
. "$PSScriptRoot\ContentDisk.ps1"

function Save-ContentDownload($Release) {
    $cp.total+=[long]$Release.bytes
    if ($Release.bytes -le 0 -or $Release.bytes -gt 256MB -or $cp.total -gt 3GB) {throw 'Превышен размер файла или сборки.'}
    if ($Release.hash -notmatch '^(?:[a-f0-9]{40}|[a-f0-9]{64}|[a-f0-9]{128})$') {throw 'Отсутствует контрольная сумма файла.'}
    $temp=New-ContentScratch
    Get-ContentHttp $Release.url $temp
    if (([IO.FileInfo]::new($temp)).Length -ne $Release.bytes -or (Get-ContentHash $temp $Release.hash) -ne $Release.hash) {
        throw "Ошибка размера или контрольной суммы $($Release.name)"
    }
    return $temp
}
function Add-ContentJar($Release,[string]$Path) {
    if ($Release.name -notmatch '^[\w. +@()#-]+\.jar$') {throw 'Недопустимое имя JAR.'}
    try { $jar=Read-ContentJar $Path }
    catch { throw "Не удалось проверить $($Release.name) для $($cp.core). $($_.Exception.Message)" }
    if ($jar.client) {
        if ($cp.pack) { $cp.skipped++; return }
        throw "Клиентский мод $($Release.name)."
    }
    $target=$cp.folder+'/'+$Release.name
    $existing=$cp.ids[$jar.id]
    if ($existing -and !$cp.old.ContainsKey($existing)) {
        if ($cp.inventory[$existing].enabled -and (Get-ContentHash (Get-ContentPath $existing) $Release.hash) -eq $Release.hash) {
            $cp.skipped++
            return
        }
        throw "Конфликт $($jar.id) с $existing. Удалите прежний файл или обновите его через библиотеку."
    }
    foreach ($other in $jar.breaks) {if ($cp.ids[$other]) {throw "Несовместимы $($jar.id) и $other."}}
    foreach ($entry in $cp.inventory.Values) {
        if ($entry.enabled -and $jar.id -in $entry.conflicts) {throw "Конфликт с $($entry.name)."}
    }
    Add-ContentWrite $target $Path $Release
    $cp.ids[$jar.id]=$target
}
function Add-ContentPack([string]$Archive,$Release) {
    if ($cp.folder -ne 'mods' -or $cp.inventory.Count -or $cp.new.Count) {throw 'Для сборки нужен чистый сервер с совместимым загрузчиком и пустой папкой mods.'}
    $cp.pack=$true
    $cp.packName=$Release.title
    $z=[IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $manifest=ConvertFrom-Json -InputObject (Read-ContentEntry $z.GetEntry('modrinth.index.json') 3MB)
        $loader=@{fabric='fabric-loader';forge='forge';neoforge='neoforge';quilt='quilt-loader'}[$cp.core]
        if ($manifest.game -ne 'minecraft' -or $manifest.formatVersion -ne 1 -or $manifest.dependencies.minecraft -ne $cp.version -or !$manifest.dependencies.$loader) {
            throw 'В сборке указана другая версия игры или загрузчика.'
        }
        if ($manifest.files.Count -gt 700 -or $z.Entries.Count -gt 5000) {throw 'Слишком большая сборка.'}
        $cp.packName+=' · '+$loader+' '+$manifest.dependencies.$loader
        foreach ($f in $manifest.files) {
            if ($f.env.server -in 'unsupported','optional' -or $f.path -notmatch '^mods/[^\\/]+\.jar$') { $cp.skipped++;continue }
            Test-ContentTarget $f.path
            $url=$f.downloads|Where-Object {$_ -match '^https://cdn\.modrinth\.com/data/[A-Za-z0-9]+/versions/[A-Za-z0-9]+/[^/?#]+$'}|Select-Object -First 1
            if (!$url) {throw "Недопустимый источник $($f.path). Требуется Modrinth CDN."}
            $parts=$url.Split('/')
            $jar=@{id=$parts[4];rel=$parts[6];source='modrinth';label=$manifest.versionId;title=$f.path.Substring(5);bytes=$f.fileSize;hash=$f.hashes.sha512;name=$f.path.Substring(5);url=$url;deps=@()}
            $temp=Save-ContentDownload $jar
            Add-ContentJar $jar $temp
        }
        if (!$cp.new.Count) {throw 'Сборка не содержит поддерживаемых серверных модов.'}
        $config=@{}
        foreach ($entry in $z.Entries) {
            if (!$entry.Name -or $entry.FullName -eq 'modrinth.index.json') {continue}
            if ($entry.FullName -notmatch '^(overrides|server-overrides)/(config/.+\.(?:cfg|json|json5|toml|conf|properties|ya?ml))$') { $cp.skipped++;continue }
            $section=$Matches[1];$key=$Matches[2]
            Test-ContentTarget $key
            if ($section -eq 'server-overrides' -or !$config.ContainsKey($key)) { $config[$key]=$entry }
        }
        foreach ($key in $config.Keys) {
            if ([IO.File]::Exists((Get-ContentPath $key))) { $cp.skipped++;continue }
            $cp.total+=$config[$key].Length
            if ($cp.total -gt 3GB) {throw 'Слишком большая сборка.'}
            $tmp=New-ContentScratch
            $text=Read-ContentEntry $config[$key] 2MB
            [IO.File]::WriteAllText($tmp,$text)
            Add-ContentWrite $key $tmp $null
        }
    } finally { $z.Dispose() }
}
function Resolve-ContentRelease([string]$Source,[string]$Id,[string]$Rel,[int]$Depth=0) {
    if ($Depth -gt 20 -or $cp.resolved.Count -gt 80) {throw 'Слишком много зависимостей.'}
    if (!$Id) {throw 'Обязательная зависимость не опубликована в каталоге.'}
    $requested=$Source+':'+$Id
    if ($cp.resolved[$requested]) {
        if ($Rel -and $cp.resolved[$requested] -ne $Rel) {throw "Конфликт версий $Id."}
        return
    }
    $installed=$cp.installed[$requested]
    if ($Depth -gt 0 -and $installed -and !$cp.old.ContainsKey($installed)) {
        if (!$cp.inventory[$installed].enabled) { throw "Включите зависимость $installed" }
        if ($Rel -and $cp.inventory[$installed].rel -ne $Rel) { throw "Нужна другая версия $installed" }
        return
    }
    $releases=@(Get-ContentReleases $Source $Id)
    $v=if ($Rel) { $releases | Where-Object rel -eq $Rel | Select-Object -First 1 } else { $releases | Select-Object -First 1 }
    if (!$v) {throw "Нет совместимого стабильного выпуска $Id для $($cp.core) $($cp.version)."}
    $key=$v.source+':'+$v.id
    if ($cp.resolved[$key]) {
        if ($cp.resolved[$key] -ne $v.rel) {throw "Конфликт версий $Id."}
        return
    }
    if ($cp.bad[$key]) {throw "Несовместимая зависимость $($v.title)"}
    $cp.resolved[$key]=$v.rel
    $existing=$cp.installed[$key]
    if ($existing -and !$cp.old.ContainsKey($existing)) {
        if (!$cp.inventory[$existing].enabled) {throw "Компонент отключён $existing"}
        if ($cp.inventory[$existing].rel -eq $v.rel) {$cp.skipped++;return}
        throw "Уже существует $existing. Обновите компонент через библиотеку."
    }
    foreach ($entry in $cp.inventory.Values) {
        if (!$entry.enabled -or $cp.old.ContainsKey($entry.file)) {continue}
        foreach ($d in $entry.deps) {
            if ($entry.source -eq $v.source -and $d.id -eq $v.id -and ($d.type -eq 'incompatible' -or ($d.rel -and $d.rel -ne $v.rel))) {throw "Несовместимость с $($entry.name)."}
        }
    }
    foreach ($d in $v.deps) {
        if ($d.type -eq 'incompatible') {
            $other=$v.source+':'+$d.id
            if ($cp.installed[$other] -or $cp.resolved[$other]) {throw "Конфликт $($v.title) с $($d.name)."}
            $cp.bad[$other]=$true
        } elseif ($d.type -eq 'required') {
            Resolve-ContentRelease $v.source $d.id $d.rel ($Depth+1)
        }
    }
    $temp=Save-ContentDownload $v
    if ($v.name -like '*.mrpack') { Add-ContentPack $temp $v }
    else { Add-ContentJar $v $temp }
}
function Complete-ContentInstall {
    if (!$cp.new.Count) {return 'Эта версия уже установлена.'}
    $n=$cp.new.Count
    Complete-ContentBatch
    $text="Установлено файлов — $n. Пропущено — $($cp.skipped)."
    if ($cp.pack) { $text+=" $($cp.packName). Проверьте версию загрузчика и настройки сборки перед запуском." }
    return $text
}
function Install-ContentBundle {
    param([string]$ServerRoot,[string]$GameVersion,[string]$ServerCore,[string[]]$Projects)
    if (!$Projects.Count) {return}
    $cp=New-ContentContext $ServerRoot $GameVersion $ServerCore
    if (!$cp.folder) {throw 'Ядро не поддерживает дополнения.'}
    Read-ContentInventory
    Start-ContentBatch
    try {
        foreach ($project in $Projects) {Resolve-ContentRelease 'modrinth' $project ''}
        Complete-ContentInstall
    } finally { Clear-ContentScratch }
}

function Get-ContentUpdate($Entry) {
    $id=$Entry.project; $source=$Entry.source; $rel=$Entry.rel
    if (!$id) {
        $path=Get-ContentPath $Entry.file
        $digest=(Get-ContentDigest -LiteralPath $path -Algorithm SHA512).Hash.ToLowerInvariant()
        try { $f=Get-ContentHttp "https://api.modrinth.com/v2/version_file/${digest}?algorithm=sha512" }
        catch {
            if ($_.Exception.Message -match 'HTTP 404') { throw 'Файл не найден на Modrinth. Проверьте обновления у автора.' }
            throw
        }
        $source='modrinth';$id=$f.project_id;$rel=$f.id
    }
    if (!$id -or !$source) {throw 'Файл не найден в каталоге.'}
    if ($source -eq 'github') {throw 'Для GitHub выберите выпуск вручную. Совместимость ядра требует проверки.'}
    $list=@(Get-ContentReleases $source $id)
    if (!$list.Count) {throw 'Подходящего выпуска нет.'}
    $v=$list[0]
    if ($v.rel -eq $rel -or (Get-ContentHash (Get-ContentPath $Entry.file) $v.hash) -eq $v.hash) {return @{current=$true}}
    return @{current=$false;date=$v.date;notes=$v.notes;title=$v.title;label=$v.label;name=$v.name;rel=$v.rel;source=$source;project=$id;deps=$v.deps}
}
function Update-ContentEntry($Entry,[string]$Action) {
    if ($Action -notin 'on','off','remove') { throw 'Неизвестная операция.' }
    if ($Action -eq 'off' -and !$Entry.enabled -or $Action -eq 'on' -and $Entry.enabled) { throw 'Состояние уже изменено. Обновите список.' }
    if ($Action -eq 'on') {
        $jar=Read-ContentJar (Get-ContentPath $Entry.file)
        if ($jar.client) {throw 'Мод предназначен только для клиента.'}
        foreach ($other in $cp.inventory.Values) {
            if ($other.enabled -and ($jar.id -in $other.conflicts -or $other.jarId -in $jar.breaks)) {throw "Конфликт с $($other.name)"}
        }
    }
    if ($Action -ne 'on') {
        foreach ($other in $cp.inventory.Values) {
            if (!$other.enabled -or $other.file -eq $Entry.file) {continue}
            if ($Entry.jarId -and $Entry.jarId -in $other.requires) {throw "Отключите зависимый компонент $($other.name)."}
            foreach ($d in $other.deps) {
                if ($d.type -eq 'required' -and $other.source -eq $Entry.source -and $Entry.project -and $d.id -eq $Entry.project) {
                    throw "Сначала отключите зависимый компонент $($other.name)."
                }
            }
        }
    } else {
        foreach ($d in $Entry.deps) {
            if ($d.type -eq 'required') {
                $rel=$cp.installed[$Entry.source+':'+$d.id]
                if ($rel -and !$cp.inventory[$rel].enabled) {throw "Сначала включите $rel."}
            }
        }
        foreach ($other in $cp.inventory.Values) {
            if ($other.enabled -and $Entry.jarId -and $Entry.jarId -eq $other.jarId) {throw "Конфликт с $($other.name)"}
        }
    }
    Add-ContentRemoval $Entry.file
    if ($Action -ne 'remove') {
        $next=if ($Entry.enabled) { $Entry.file+'.disabled' } else { $Entry.file -replace '\.disabled$','' }
        $tmp=New-ContentScratch
        [IO.File]::Copy((Get-ContentPath $Entry.file),$tmp)
        $record=$null
        if ($Entry.project) {$record=@{source=$Entry.source;id=$Entry.project;rel=$Entry.rel;title=$Entry.title;label=$Entry.label;deps=$Entry.deps}}
        Add-ContentWrite $next $tmp $record
    }
    Complete-ContentBatch
    return 'Изменения сохранены. Доступен откат.'
}
function Invoke-ContentOperation($Request) {
    $cp=New-ContentContext $Root $Version $Core
    if ($Request.op -eq 'contentList') {
        Read-ContentInventory
        return @{items=@($cp.inventory.Values | Sort-Object { $_.name });folder=$cp.folder;
            canUndo=[bool](Get-ContentPointer);curse=[bool]$env:CURSEFORGE_API_KEY;legacy=[IO.File]::Exists((Get-ContentPath 'tools/versions.json'))}
    }
    if (!$cp.folder) {throw 'Для дополнений нужен загрузчик модов или плагинов.'}
    if ($Request.op -eq 'contentSearch') {
        return @{items=@(Find-ContentProject $Request)}
    }
    if ($Request.op -eq 'contentDetails') {
        $list=@(Get-ContentReleases $Request.source $Request.project)
        if ($list.Count) {
            foreach ($d in $list[0].deps) {
                if ($Request.source -eq 'modrinth' -and $d.id -match '^[A-Za-z0-9]{8}$' -and $list[0].deps.Count -le 8) {
                    try { $d.name=(Get-ContentHttp "https://api.modrinth.com/v2/project/$($d.id)").title } catch {}
                }
            }
        }
        foreach ($r in $list) { $r.Remove('url') }
        return @{releases=$list}
    }
    if ($Request.op -eq 'contentCheck') {
        # Edits and dependency checks below still need the complete inventory.
        if (!$Request.file) {throw 'Нужен включённый компонент.'}
        Read-ContentInventory -OnlyFile $Request.file
        $entry=$cp.inventory[[string]$Request.file]
        if (!$entry -or !$entry.enabled) {throw 'Нужен включённый компонент.'}
        return Get-ContentUpdate $entry
    }
    if ($Request.op -notin 'contentInstall','contentManage','contentUpgrade','contentRollback') {throw 'Неизвестная операция.'}
    $guard=Enter-McLock
    try {
        Read-ContentInventory
        Start-ContentBatch
        try {
            if ($Request.op -eq 'contentInstall') {
                if ($Request.source -in 'github','spigot' -and !$Request.release) {throw 'Выберите файл релиза.'}
                Resolve-ContentRelease $Request.source $Request.project $Request.release
                return Complete-ContentInstall
            }
            if ($Request.op -eq 'contentRollback') {return Undo-ContentBatch}
            $entry=$cp.inventory[[string]$Request.file]
            if (!$entry) {throw 'Файл не найден. Обновите список.'}
            if ($Request.op -eq 'contentManage') {return Update-ContentEntry $entry $Request.action}
            if (!$entry.enabled) {throw 'Сначала включите компонент.'}
            $update=Get-ContentUpdate $entry
            if ($update.current) {return 'Установлена последняя версия.'}
            if (!$Request.release -or $Request.release -ne $update.rel) {throw 'Выпуск изменился. Повторите проверку.'}
            Add-ContentRemoval $entry.file
            Resolve-ContentRelease $update.source $update.project $update.rel
            if (!$cp.new.Count) {throw 'Нет файла для обновления.'}
            return Complete-ContentInstall
        } finally { Clear-ContentScratch }
    } finally { $guard.Dispose() }
}
