function Test-PackArchive($zip) {
    $paths=@{}
    $size=0L
    if(!$zip.Entries.Count -or $zip.Entries.Count -gt 12000){throw 'Проверьте число файлов в сборке.'}
    foreach($e in $zip.Entries){
        $n=$e.FullName
        if(!$n -or $n.Length -gt 240 -or $n -match '(^/|\\|:|(^|/)\.\.?(/|$)|//|[. ](/|$)|[\x00-\x1f<>|?*"]|(^|/)(?:con|nul|prn|aux|com[1-9]|lpt[1-9])(?:\.|/|$))' -or
             (($e.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000 -or $paths.ContainsKey($n)){throw 'Опасный путь, ссылка или повтор имени в архиве сборки.'}
        $paths[$n]=$true
        if($e.Length -gt 256MB -or $size -gt (4GB-$e.Length)){throw 'Содержимое сборки превышает допустимый размер.'}
        $size+=$e.Length
    }
}
function Get-PackDescriptor($zip,$release,[string]$fileName) {
    Test-PackArchive $zip
    $mr=$zip.GetEntry('modrinth.index.json')
    $cf=$zip.GetEntry('manifest.json')
    $name=[IO.Path]::GetFileNameWithoutExtension($fileName)
    $kind='zip';$build='';$game='';$core='';$label='';$count=0;$size=0L;$warnings=@()
    if($mr -and $cf){throw 'Архив содержит два манифеста сборки.'}
    if($mr){
        $kind='mrpack'
        $m=ConvertFrom-Json -InputObject (Read-ContentEntry $mr 4MB)
        if($m.game -cne 'minecraft' -or $m.formatVersion -ne 1){throw 'Неподдерживаемый формат MRPACK.'}
        $name=$m.name;$label=$m.versionId;$game=$m.dependencies.minecraft
        foreach($key in 'fabric-loader','quilt-loader','forge','neoforge'){
            if(!$m.dependencies.$key){continue}
            if($core){throw 'В сборке указано несколько загрузчиков.'}
            $core=$script:PackCores[$key.Replace('-loader','')]
            $build=$m.dependencies.$key
        }
        foreach($f in $m.files){
            if($f.path -notmatch '^mods/[^\\/]+\.jar$' -or $f.env.server -in 'unsupported','optional'){continue}
            if([long]$f.fileSize -le 0 -or [long]$f.fileSize -gt 256MB){throw 'Проверьте размер мода в MRPACK.'}
            $count++;$size+=[long]$f.fileSize
        }
    } elseif($cf) {
        $kind='curse'
        $m=ConvertFrom-Json -InputObject (Read-ContentEntry $cf 4MB)
        if($m.manifestType -ne 'minecraftModpack' -or $m.manifestVersion -ne 1 -or ($m.overrides -and $m.overrides -ne 'overrides')){throw 'Нужен стандартный манифест CurseForge.'}
        $name=$m.name;$label=$m.version;$game=$m.minecraft.version
        $primary=@($m.minecraft.modLoaders|Where-Object primary)
        if($primary.Count -ne 1 -or $primary[0].id -notmatch '^(forge|neoforge|fabric|quilt)-(.+)$'){throw 'Не определён основной загрузчик CurseForge.'}
        $core=$script:PackCores[$Matches[1]];$build=$Matches[2]
        $count=@($m.files|Where-Object {$_.required -ne $false}).Count
        if(!$release){
            if(!$env:CURSEFORGE_API_KEY -and $count){throw 'Для зависимостей манифеста нужен CURSEFORGE_API_KEY.'}
            if($count -and $core -in 'Forge','NeoForge'){throw 'У манифеста нет данных о серверной совместимости Forge. Выберите серверную версию в CurseForge.'}
            $warnings+='У манифеста нет отдельного серверного архива. Клиентские дополнения исключаются.'
        }
    } elseif($fileName -like '*.mrpack'){throw 'Нет modrinth.index.json.'}
    else{$warnings+='У ZIP нет манифеста. Укажите точную версию Minecraft и загрузчик. Импортируйте только доверенный серверный архив.'}
    if($kind -ne 'zip' -and (!$core -or $game -notmatch $script:PackGames -or $build -notmatch '^\d[\w.-]{0,60}$')){throw 'Нужна серверная сборка для поддерживаемого релиза Minecraft от 1.18.2 с точной версией загрузчика.'}
    if($release) {
        if(($release.source -eq 'modrinth' -and ($kind -ne 'mrpack' -or $core -notin $release.loaders)) -or
           ($release.source -eq 'curse' -and $kind -ne 'curse') -or $game -notin $release.games){throw 'Сведения в манифесте не совпадают с каталогом.'}
        if($release.side -eq 'unknown'){$warnings+='Автор не подтвердил совместимость с сервером.'}
        $name=$release.title;$label=$release.label
        if($release.server){$size=[long]$release.server.bytes}
    }
    $extraContent=$false
    foreach($e in $zip.Entries){
        if($e.FullName -match '^(?:[^/]+/)?(kubejs|scripts|defaultconfigs|datapacks|world|global_packs)/'){$extraContent=$true}
        if($e.FullName -match '^(?:[^/]+/)?mods/[^/]+\.jar$' -and $e.FullName -notlike 'client-overrides/*'){$count++;$size+=$e.Length}
    }
    if($extraContent -or $release.server){$warnings+='Автоустановка переносит серверные моды и текстовые файлы config. Проверьте у автора, требуются ли дополнительные сценарии, настройки или карты.'}
    if(($count -lt 1 -and !$release.server) -or $count -gt 1000 -or $size -gt 3GB){throw 'В сборке нет подходящих модов или превышен лимит в 1000 модов и 3 ГБ.'}
    $name=([string]$name -replace '[\x00-\x1f]',' ').Trim()
    if(!$name){$name='Minecraft'}
    if($name.Length -gt 60){$name=$name.Substring(0,60)}
    $ram=if($count -ge 250){10}elseif($count -ge 120){8}elseif($count -ge 40){6}else{4}
    return @{name=$name;core=$core;version=$game;pickedBuild=$build;heap=$ram;mods=$count;bytes=$size;label=$label;format=$kind;warning=$warnings -join ' '}
}
function Write-PackProgress([int]$index,[int]$count) {
    if(!$Update){Set-WizardProgress "Сборка · проверка файлов $index / $count" (74+[int](15*[math]::Min(1.0,$index/[math]::Max(1,$count))))}
}
function Add-PackJar($record,[string]$path,[bool]$server) {
    # Never infer Forge side from its displayTest (a network handshake option).
    $mod=[IO.Compression.ZipFile]::OpenRead($path)
    try{
        if($cp.core -in 'forge','neoforge'){
            if(!$server){throw "Нет подтверждения серверной совместимости $($record.name). Нужен серверный релиз."}
            foreach($toml in 'META-INF/neoforge.mods.toml','META-INF/mods.toml'){
                $entry=$mod.GetEntry($toml)
                if($entry -and (Read-ContentEntry $entry) -match '(?im)^\s*clientSideOnly\s*=\s*true'){$cp.skipped++;return}
            }
        }
        if($cp.core -eq 'quilt' -and $mod.GetEntry('quilt.mod.json')){
            $info=ConvertFrom-Json -InputObject (Read-ContentEntry $mod.GetEntry('quilt.mod.json'))
            if($info.minecraft.environment -eq 'client'){$cp.skipped++;return}
        }
        if($mod.GetEntry('fabric.mod.json') -and $cp.core -in 'fabric','quilt'){
            $info=ConvertFrom-Json -InputObject (Read-ContentEntry $mod.GetEntry('fabric.mod.json'))
            if($info.environment -eq 'client'){$cp.skipped++;return}
            if($info.environment -and $info.environment -notin '*','server'){throw "Неизвестная среда $($record.name)."}
            $mc=$info.depends.minecraft
            if($mc -is [string] -and $mc -match '^=?(\d+\.\d+(?:\.\d+)?)$' -and $Matches[1] -ne $cp.version){throw "Другая версия Minecraft в $($record.name)."}
        }
    }finally{$mod.Dispose()}
    if($cp.old.Count -and $cp.ids.Count){
        $id=(Read-ContentJar $path).id
        if($cp.ids.ContainsKey($id)){throw "Дубликат мода $id в новой версии."}
    }
    Add-ContentJar $record $path
}
function Add-MrPackMods($zip) {
    $m=ConvertFrom-Json -InputObject (Read-ContentEntry $zip.GetEntry('modrinth.index.json') 4MB)
    $jars=@(foreach($f in $m.files){
        if($f.env.server -in 'unsupported','optional' -or $f.path -notmatch '^mods/[^\\/]+\.jar$'){$cp.skipped++;continue}
        Test-ContentTarget $f.path
        $url=$f.downloads|Where-Object {$_ -match '^https://cdn\.modrinth\.com/data/[A-Za-z0-9]+/versions/[A-Za-z0-9]+/[^/?#]+$'}|Select-Object -First 1
        if(!$url){throw "Требуется Modrinth CDN для $($f.path)."}
        if($f.hashes.sha512 -notmatch '^[a-f0-9]{128}$'){throw "Для $($f.path) требуется SHA-512."}
        $parts=$url.Split('/')
        @{id=$parts[4];rel=$parts[6];source='modrinth';label=$m.versionId;title=$f.path.Substring(5);bytes=$f.fileSize
          hash=$f.hashes.sha512;name=$f.path.Substring(5);url=$url;deps=@();side=$f.env.server}
    })
    $sides=@{}
    for($i=0;$i -lt $jars.Count;$i+=50){
        $batch=@($jars[$i..([math]::Min($i+49,$jars.Count-1))]|ForEach-Object {$_.id})
        $filter=[uri]::EscapeDataString((ConvertTo-Json -InputObject $batch -Compress))
        foreach($proj in (Get-ContentHttp "https://api.modrinth.com/v2/projects?ids=$filter")){$sides[$proj.id]=$proj.server_side}
    }
    $i=0
    foreach($jar in $jars){
        $i++;Write-PackProgress $i $jars.Count
        if($sides[$jar.id] -eq 'unsupported'){$cp.skipped++;continue}
        $server=$sides[$jar.id] -in 'required','optional' -or $jar.side -eq 'required'
        Add-PackJar $jar (Save-ContentDownload $jar) $server
    }
}
function Add-CursePackMods($zip) {
    $m=ConvertFrom-Json -InputObject (Read-ContentEntry $zip.GetEntry('manifest.json') 4MB)
    $i=0
    foreach($item in $m.files){
        if($item.required -eq $false){$cp.skipped++;continue}
        $i++;Write-PackProgress $i $m.files.Count
        $v=Get-CurseFile $item.projectID $item.fileID 6
        if($v.name -notmatch '\.jar$' -or $cp.version -notin $v.games -or $cp.core -notin $v.games){throw "Не подтверждена версия Minecraft и загрузчика для $($v.name)."}
        Add-PackJar $v (Save-ContentDownload $v) $false
    }
}
function Add-PackOverrides($zip,[string]$kind,[bool]$server) {
    $entries=@{}
    foreach($entry in $zip.Entries){
        if(!$entry.Name -or $entry.FullName -in 'manifest.json','modrinth.index.json'){continue}
        if($kind -eq 'zip'){
            if($entry.FullName -notmatch '^(?:[^/]+/)?((?:mods|config)/.+)$'){$cp.skipped++;continue}
            $key=$Matches[1]
        }else{
            if($entry.FullName -notmatch '^(overrides|server-overrides)/((?:mods|config)/.+)$'){$cp.skipped++;continue}
            $key=$Matches[2]
            if($Matches[1] -eq 'overrides' -and $entries[$key]){continue}
        }
        if($key -notmatch '^(mods/[^/]+\.jar|config/.+\.(?:cfg|json|json5|toml|conf|properties|ya?ml))$'){$cp.skipped++;continue}
        Test-ContentTarget $key
        if($kind -eq 'zip' -and $entries[$key]){throw "Дублирование $key в сборке."}
        $entries[$key]=$entry
    }
    $index=0
    foreach($key in $entries.Keys){
        $index++
        if($kind -eq 'zip'){Write-PackProgress $index $entries.Count}
        $entry=$entries[$key]
        $cp.total+=$entry.Length
        if($cp.total -gt 4GB){throw 'Сборка превышает лимит распаковки.'}
        $path=New-ContentScratch
        if($key -like 'config/*'){
            $dest=Get-ContentPath $key
            if([IO.File]::Exists($dest)){
                $expected=$cp.priorConfigs[$key]
                if(!$expected -or (Get-ContentDigest $dest SHA256).Hash -ne $expected){$cp.skipped++;continue}
                Add-ContentRemoval $key
                if($cp.old[$key] -ne $expected){throw "Файл $key изменён во время обновления."}
            }
            [IO.File]::WriteAllText($path,(Read-ContentEntry $entry 2MB))
            Add-ContentWrite $key $path $null
            continue
        }
        $inputStream=$entry.Open()
        try{
            $outputStream=[IO.File]::Open($path,'CreateNew','Write','None')
            try{
                $buf=[byte[]]::new(65536)
                while(($n=$inputStream.Read($buf,0,$buf.Length)) -gt 0){
                    if($outputStream.Length+$n -gt $entry.Length){throw 'Размер распакованных данных неверен.'}
                    $outputStream.Write($buf,0,$n)
                }
                if($outputStream.Length -ne $entry.Length){throw 'JAR повреждён.'}
            }finally{$outputStream.Dispose()}
        }finally{$inputStream.Dispose()}
        $jar=@{source='local';id='';rel='';name=$entry.Name;title=$entry.Name;deps=@();hash=(Get-ContentDigest $path SHA256).Hash}
        Add-PackJar $jar $path ($server -or $entry.FullName -like 'server-overrides/*')
    }
}
