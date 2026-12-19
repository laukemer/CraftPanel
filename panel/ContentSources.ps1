# All public providers go through the same bounded HTTPS transport.
function Get-ContentHttp([string]$Url,[string]$Destination,[switch]$ServerArchive) {
    $allowed=@('api.modrinth.com','cdn.modrinth.com','hangar.papermc.io','hangarcdn.papermc.io',
        'api.github.com','github.com','release-assets.githubusercontent.com','objects.githubusercontent.com',
        'download.geysermc.org','api.spigotmc.org','api.curseforge.com','mediafilez.forgecdn.net','edge.forgecdn.net','media.forgecdn.net')
    $limit=if ($Destination -and $ServerArchive) { 3GB } elseif ($Destination) { 256MB } else { 24MB }
    $link=[uri]$Url
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::SystemDefault
    foreach ($attempt in 0..4) {
        if ($link.Scheme -ne 'https' -or $link.UserInfo -or !$link.IsDefaultPort -or $link.DnsSafeHost -notin $allowed) {
            throw 'Адрес не входит в список разрешённых источников.'
        }
        $web=[Net.HttpWebRequest]::CreateHttp($link)
        $web.UserAgent="CraftPanel/$PanelVersion (Windows Minecraft server manager)"
        $web.AllowAutoRedirect=$false
        $web.Timeout=25000; $web.ReadWriteTimeout=30000
        $web.AutomaticDecompression=[Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
        if ($link.DnsSafeHost -eq 'api.curseforge.com') {
            if (!$env:CURSEFORGE_API_KEY -or $attempt -gt 0 -or $Destination) { throw 'Для CurseForge задайте переменную CURSEFORGE_API_KEY и перезапустите CraftPanel.' }
            $web.Headers.Add('x-api-key',$env:CURSEFORGE_API_KEY)
        }
        try { $response=$web.GetResponse() } catch {
            $code=[int]$_.Exception.InnerException.Response.StatusCode
            if ($code -eq 429) { throw 'Исчерпан лимит запросов площадки. Повторите позже.' }
            throw "Источник $($link.Host) недоступен. HTTP $code. $($_.Exception.Message)"
        }
        try {
            if ([int]$response.StatusCode -in 301,302,303,307,308) {
                $link=[uri]::new($link,$response.Headers['Location'])
                continue
            }
            if ([int]$response.StatusCode -ne 200 -or $response.ContentLength -gt $limit) { throw 'Слишком большой файл или неверный ответ API.' }
            $stream=$response.GetResponseStream()
            $sink=if ($Destination) { [IO.File]::Open($Destination,'CreateNew','Write','None') } else { [IO.MemoryStream]::new() }
            try {
                $buffer=[byte[]]::new(65536)
                while (($read=$stream.Read($buffer,0,$buffer.Length)) -gt 0) {
                    if ($sink.Length+$read -gt $limit) { throw 'Превышено ограничение размера.' }
                    $sink.Write($buffer,0,$read)
                }
                if (!$Destination) {
                    $json=[Text.Encoding]::UTF8.GetString($sink.ToArray())
                    if ($json -notmatch '^\s*[\[\{]') {throw 'Неверный формат ответа площадки.'}
                    $json | ConvertFrom-Json
                }
                return
            } finally { $sink.Dispose(); $stream.Dispose() }
        } finally { $response.Dispose() }
    }
    throw 'Слишком много перенаправлений.'
}
function Get-ContentId([string]$Id,[string]$Source) {
    if ($Source -eq 'github') {
        if ($Id -notmatch '^[\w-]{1,39}/[\w-][\w.-]{0,99}$') { throw 'Укажите репозиторий в формате owner/repository.' }
    } elseif ($Source -in 'spigot','curse') {
        if ($Id -notmatch '^[1-9][0-9]{0,10}$') { throw 'Укажите числовой ID ресурса.' }
    } elseif ($Id -notmatch '^[a-z0-9_-][a-z0-9_.-]{0,127}$') { throw 'Некорректный ID проекта.' }
    return $Id
}
function Find-ContentProject($Request) {
    $q=([string]$Request.query).Trim()
    if ($q.Length -gt 120) { throw 'Слишком длинная строка поиска.' }
    $term=[Uri]::EscapeDataString($q)
    $skip=[int]$Request.offset
    if ($skip -lt 0 -or $skip -gt 2000) {throw 'Некорректная страница.'}
    $kind=if ($Request.kind -eq 'pack') {'modpack'} else {'mod'}
    $sort=if ($Request.sort -eq 'updated') {'updated'} elseif ($Request.sort -eq 'relevance') {'relevance'} else {'downloads'}
    $exact=$Request.compat -ne $false
    $source=[string]$Request.source
    switch ($source) {
        'modrinth' {
            $facets=@( ('["project_type:'+$kind+'"]'),'["server_side:required","server_side:optional","server_side:unknown"]')
            if ($exact) {
                $facets+='["versions:'+$cp.version+'"]'
                $facets+='["categories:'+($cp.loaders -join '","categories:')+'"]'
            }
            if ($Request.category -match '^[a-z-]{2,28}$') { $facets+='["categories:'+$Request.category+'"]' }
            $filter=[Uri]::EscapeDataString('['+($facets -join ',')+']')
            $hits=Get-ContentHttp "https://api.modrinth.com/v2/search?query=$term&limit=18&offset=$skip&index=$sort&facets=$filter"
            foreach ($m in $hits.hits) {
                @{id=$m.project_id;source=$source;title=$m.title;desc=$m.description;author=$m.author;downloads=$m.downloads;icon=$m.icon_url;license=$m.license
                  loaders=@($m.categories | Where-Object {$_ -in 'fabric','forge','neoforge','spigot','purpur','paper','bukkit','quilt','folia'});versions=$m.versions
                  kind=$m.project_type;shots=@($m.gallery | Select-Object -First 4)}
            }
        }
        'hangar' {
            $sortH=if ($sort -eq 'updated') {'-updated'} else {'-downloads'}
            $filter=if ($exact) { "&version=$($cp.version)" } else { '' }
            $hits=Get-ContentHttp "https://hangar.papermc.io/api/v1/projects?q=$term&limit=18&offset=$skip&platform=PAPER&sort=$sortH$filter"
            foreach ($m in $hits.result) {
                @{id=$m.namespace.slug;source=$source;title=$m.name;desc=$m.description;author=$m.namespace.owner;downloads=$m.stats.downloads;icon=$m.avatarUrl;license=$m.settings.license.name
                  loaders=@('paper');versions=$m.supportedPlatforms.PAPER;kind='plugin';shots=@()}
            }
        }
        'github' {
            $repo=Get-ContentId $q $source
            $m=Get-ContentHttp "https://api.github.com/repos/$repo"
            $releases=Get-ContentHttp "https://api.github.com/repos/$repo/releases?per_page=20"
            $dl=($releases.assets | Measure-Object -Property download_count -Sum).Sum
            @{id=$m.full_name;source=$source;title=$m.name;desc=$m.description;author=$m.owner.login;downloads=$dl;icon=$m.owner.avatar_url;license=$m.license.spdx_id
              loaders=@();versions=@();kind='jar';shots=@()}
        }
        'spigot' {
            $key=Get-ContentId $q $source
            $m=Get-ContentHttp "https://api.spigotmc.org/simple/0.2/index.php?action=getResource&id=$key"
            if (!$m.id) {throw 'Ресурс SpigotMC не найден.'}
            @{id=$m.id;source=$source;title=$m.title;desc=$m.tag;author=$m.author.username;downloads=$m.stats.downloads;icon=$m.icon_link;license='SpigotMC'
              loaders=@('spigot');versions=$m.supported_minecraft_versions;kind='plugin';shots=@();url="https://www.spigotmc.org/resources/$key/"}
        }
        'curse' {
            $filter=if ($exact) {"&gameVersion=$($cp.version)&modLoaderType=$($cp.curseLoader)"} else {''}
            $sortC=if ($sort -eq 'updated') {3} else {6}
            $hits=Get-ContentHttp "https://api.curseforge.com/v1/mods/search?gameId=432&classId=6&sortField=$sortC&sortOrder=desc&searchFilter=$term&pageSize=18&index=$skip$filter"
            foreach ($m in $hits.data) {
                @{id=[string]$m.id;source=$source;title=$m.name;desc=$m.summary;author=$m.authors.name -join ', ';downloads=$m.downloadCount;icon=$m.logo.thumbnailUrl;license='CurseForge';url=$m.links.websiteUrl
                  loaders=@($m.latestFilesIndexes.modLoader | Sort-Object -Unique | ForEach-Object { switch($_){1 {'Forge'} 4 {'Fabric'} 5 {'Quilt'} 6 {'NeoForge'}} });versions=@($m.latestFilesIndexes.gameVersion | Sort-Object -Unique);kind='mod';shots=@($m.screenshots.thumbnailUrl|Select-Object -First 4)}
            }
        }
        default { throw 'Неизвестный каталог.' }
    }
}
function Get-ContentReleases([string]$Source,[string]$Id) {
    $id=Get-ContentId $Id $Source
    $ver=$cp.version
    switch ($Source) {
        'modrinth' {
            $m=Get-ContentHttp "https://api.modrinth.com/v2/project/$id"
            if ($m.server_side -eq 'unsupported' -or $m.project_type -notin 'mod','plugin','modpack') {return}
            $vfilter=[uri]::EscapeDataString('["'+$ver+'"]')
            $lfilter=[uri]::EscapeDataString('["'+($cp.loaders -join '","')+'"]')
            $versions=Get-ContentHttp "https://api.modrinth.com/v2/project/$id/version?game_versions=$vfilter&loaders=$lfilter"
            foreach ($v in $versions) {
                if ($v.version_type -ne 'release' -or $ver -notin $v.game_versions -or !@($v.loaders|Where-Object {$_ -in $cp.loaders}).Count) {continue}
                $file=$v.files|Where-Object {$_.primary -and $_.filename -match '\.(jar|mrpack)$'}|Select-Object -First 1
                if (!$file -or $file.url -notmatch '^https://cdn\.modrinth\.com/data/') {continue}
                $deps=@(foreach($d in $v.dependencies){
                    if ($d.dependency_type -notin 'required','incompatible') {continue}
                    $depId=$d.project_id
                    if (!$depId -and $d.version_id -match '^[a-z0-9]+$') {$depId=(Get-ContentHttp "https://api.modrinth.com/v2/version/$($d.version_id)").project_id}
                    @{id=$depId;rel=$d.version_id;name=([string]$depId+' '+[string]$d.file_name).Trim();type=$d.dependency_type}
                })
                @{source='modrinth';id=$m.id;title=$m.title;name=$file.filename;rel=$v.id;label=$v.version_number;date=$v.date_published;notes=([string]$v.changelog).Substring(0,[Math]::Min(2500,([string]$v.changelog).Length));deps=$deps;bytes=$file.size;hash=$file.hashes.sha512;url=$file.url}
            }
        }
        'hangar' {
            if ($cp.core -notin 'paper','purpur') {return}
            $versions=Get-ContentHttp "https://hangar.papermc.io/api/v1/projects/$id/versions?limit=50&platform=PAPER&channel=Release"
            foreach ($v in $versions.result) {
                $d=$v.downloads.PAPER
                if ($v.channel.name -ne 'Release' -or !$d.fileInfo -or $ver -notin $v.platformDependencies.PAPER -or $d.downloadUrl -notmatch '^https://hangarcdn\.papermc\.io/plugins/') {continue}
                $deps=@(foreach ($dep in $v.pluginDependencies.PAPER) {if ($dep.required) {@{id=$dep.projectId;name=$dep.name;type='required'}}})
                @{source=$Source;id=$id;title=$id;name=$d.fileInfo.name;rel=$v.name;label=$v.name;date=$v.createdAt;deps=$deps;bytes=$d.fileInfo.sizeBytes;hash=$d.fileInfo.sha256Hash;url=$d.downloadUrl}
            }
        }
        'spigot' {
            $m=Get-ContentHttp "https://api.spigotmc.org/simple/0.2/index.php?action=getResource&id=$id"
            if ($cp.folder -ne 'plugins' -or $m.premium.price -notmatch '^0(?:\.0+)?$') {return}
            if ($m.external_download_url -match '^https://github\.com/([\w.-]+/[\w.-]+)/releases(?:/.*)?$') {
                Get-ContentReleases 'github' $Matches[1]
            }
        }
        'github' {
            $releases=Get-ContentHttp "https://api.github.com/repos/$id/releases?per_page=20"
            foreach ($v in $releases) {
                if ($v.prerelease -or $v.draft) {continue}
                foreach ($f in $v.assets) {
                    if ($f.name -notmatch '\.jar$' -or $f.name -match '(sources|javadoc|dev)\.jar$' -or $f.digest -notmatch '^sha256:[0-9a-f]{64}$') {continue}
                    if (!$f.browser_download_url.StartsWith("https://github.com/$id/releases/download/",[StringComparison]::OrdinalIgnoreCase)) {continue}
                    @{source='github';id=$id;title=$id;name=$f.name;rel=[string]$f.id;label=$v.tag_name;deps=@();bytes=$f.size;hash=$f.digest.Substring(7);url=$f.browser_download_url}
                }
            }
        }
        'curse' {
            if ($cp.folder -ne 'mods') {return}
            $m=(Get-ContentHttp "https://api.curseforge.com/v1/mods/$id").data
            if ($m.allowModDistribution -ne $true) {return}
            $versions=Get-ContentHttp "https://api.curseforge.com/v1/mods/$id/files?gameVersion=$ver&modLoaderType=$($cp.curseLoader)&pageSize=50"
            foreach ($v in $versions.data) {
                if ($v.releaseType -ne 1 -or !$v.isAvailable -or $ver -notin $v.gameVersions -or $v.downloadUrl -notmatch '^https://(media|edge|mediafilez)\.forgecdn\.net/files/') {continue}
                $hash=($v.hashes | Where-Object algo -eq 1 | Select-Object -First 1).value
                if ($hash -notmatch '^[a-f0-9]{40}$') {continue}
                $deps=@(foreach ($d in $v.dependencies) {if ($d.relationType -in 3,5) { @{id=[string]$d.modId;name=[string]$d.modId;type=$(if($d.relationType -eq 3){'required'}else{'incompatible'})} }})
                @{source='curse';id=$id;title=$m.name;name=$v.fileName;rel=[string]$v.id;label=$v.displayName;date=$v.fileDate;deps=$deps;bytes=$v.fileLength;hash=$hash;url=$v.downloadUrl}
            }
        }
        default { throw 'Неизвестный каталог.' }
    }
}
