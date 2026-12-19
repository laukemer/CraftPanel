# Cache only the normalized public listings. Installers always resolve fresh API metadata by ID.
$script:PackCores=@{fabric='Fabric';quilt='Quilt';forge='Forge';neoforge='NeoForge'}
$script:PackIds=@{forge=1;fabric=4;quilt=5;neoforge=6}
$script:PackGames='^(?:1\.(?:18\.2|19|2[0-9])|2[6-9]\.\d+)(?:\.\d+)?$'
function Get-PackListing($r) {
    $source=[string]$r.source
    $term=([string]$r.query).Trim()
    $skip=[int]$r.offset
    $loader=([string]$r.loader).ToLowerInvariant()
    $game=[string]$r.version
    if($source -cnotin 'modrinth','curse' -or ($loader -and !$script:PackCores[$loader]) -or ($game -and $game -notmatch '^\d{1,2}\.\d{1,2}(?:\.\d{1,2})?$') -or $term.Length -gt 120 -or $skip -lt 0 -or $skip -gt 9999){throw 'Проверьте фильтры сборок.'}
    if($source -eq 'curse' -and !$env:CURSEFORGE_API_KEY){throw 'Для CurseForge задайте переменную CURSEFORGE_API_KEY и перезапустите CraftPanel.'}
    if($r.op -eq 'packVersions'){$project=Get-ContentId $r.project $source}
    $key=ConvertTo-Json -Compress -InputObject @($r.op,$source,$term,$skip,$loader,$game,$project,$r.sort,$r.serverOnly)
    $hash=[Security.Cryptography.SHA256]::Create()
    try{$id=[BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($key))).Replace('-','')}finally{$hash.Dispose()}
    $path=$null
    try {
        $cp=New-ContentContext $ServiceHome '1' 'Fabric'
        $path=Get-ContentPath "PackCache/$id.json" -Parent
        if([IO.File]::Exists($path) -and [IO.File]::GetLastWriteTimeUtc($path) -gt [datetime]::UtcNow.AddMinutes(-10)) {
            return (Read-MetaText $path 2MB|ConvertFrom-Json)
        }
    } catch { $path=$null }
    $term=[uri]::EscapeDataString($term)
    $filters=''
    if($source -eq 'curse'){
        if($game){$filters+="&gameVersion=$game"}
        if($loader){$filters+="&modLoaderType=$($script:PackIds[$loader])"}
    }
    $answer=if($r.op -eq 'packVersions'){Get-PackVersions}else{Find-PackProjects $r.sort}
    if($path) {
        $scratch=$path+'.'+[guid]::NewGuid().ToString('N')
        try {
            [IO.File]::WriteAllText($scratch,($answer|ConvertTo-Json -Depth 9 -Compress))
            if([IO.File]::Exists($path)){[IO.File]::Replace($scratch,$path,[System.Management.Automation.Language.NullString]::Value)}
            else{[IO.File]::Move($scratch,$path)}
        } catch [IO.IOException]{} finally{if([IO.File]::Exists($scratch)){[IO.File]::Delete($scratch)}}
    }
    return $answer
}
function Find-PackProjects([string]$Sort) {
    $take=18
    if($source -eq 'modrinth') {
        $order=switch($Sort){'downloads'{'downloads'}'updated'{'updated'}default{'follows'}}
        $facets=@('["project_type:modpack"]')
        if($r.serverOnly -eq $true){$facets+='["server_side:required","server_side:optional"]'}
        if($game){$facets+='["versions:'+$game+'"]'}
        if($loader){$facets+='["categories:'+$loader+'"]'}
        $filter=[uri]::EscapeDataString('['+($facets -join ',')+']')
        $result=Get-ContentHttp "https://api.modrinth.com/v2/search?query=$term&limit=$take&offset=$skip&index=$order&facets=$filter"
        $total=$result.total_hits
        $items=@(foreach($m in $result.hits){
            @{id=$m.project_id;source=$source;title=$m.title;desc=$m.description;author=$m.author
              icon=$m.icon_url;downloads=$m.downloads;categories=@($m.categories);versions=@($m.versions)
              server=$m.server_side;loaders=@($m.categories|Where-Object { $script:PackCores[$_] })}
        })
    } else {
        $order=switch($Sort){'downloads'{6}'updated'{3}default{2}}
        $result=Get-ContentHttp "https://api.curseforge.com/v1/mods/search?gameId=432&classId=4471&sortField=$order&sortOrder=desc&searchFilter=$term&pageSize=$take&index=$skip$filters"
        $total=[math]::Min(10000,[int]$result.pagination.totalCount)
        $items=@(foreach($m in $result.data){
            $used=@(foreach($k in $script:PackIds.Keys){if($script:PackIds[$k] -in $m.latestFilesIndexes.modLoader){$k}})
            @{id=[string]$m.id;source=$source;title=$m.name;desc=$m.summary;author=($m.authors.name -join ', ')
              icon=$m.logo.thumbnailUrl;downloads=$m.downloadCount;categories=@($m.categories.name);loaders=$used
              server=$(if($m.allowModDistribution -ne $true){'unsupported'}elseif($m.latestFiles.serverPackFileId){'required'}else{'unknown'})
              versions=@($m.latestFilesIndexes.gameVersion|Select-Object -Unique)}
        })
    }
    return @{items=$items;total=$total;next=$(if($items.Count -and $skip+$items.Count -lt $total){$skip+$items.Count}else{-1})}
}
function Get-PackVersions {
    $take=40
    if($source -eq 'modrinth') {
        if($loader){$filters+='&loaders='+[uri]::EscapeDataString('["'+$loader+'"]')}
        if($game){$filters+='&game_versions='+[uri]::EscapeDataString('["'+$game+'"]')}
        $m=Get-ContentHttp "https://api.modrinth.com/v2/project/$project"
        if($m.project_type -ne 'modpack'){throw 'Проект не является модпаком.'}
        $releases=Get-ContentHttp "https://api.modrinth.com/v2/project/$project/version?include_changelog=false$filters"
        $versions=@(foreach($v in $releases){
            $file=$v.files|Where-Object {$_.primary -and $_.filename -match '\.mrpack$'}|Select-Object -First 1
            if(!$file){continue}
            $g=$v.game_versions|Where-Object {$_ -match $script:PackGames -and (!$game -or $_ -eq $game)}|Select-Object -First 1
            $l=$v.loaders|Where-Object {$script:PackCores[$_] -and (!$loader -or $_ -eq $loader)}|Select-Object -First 1
            @{versionId=$v.id;label=$v.version_number;game=$(if($g){$g}else{$v.game_versions[0]});loader=$l;bytes=$file.size;date=$v.date_published
              server=$(if(!$g -or !$l){'unsupported'}else{$m.server_side})}
        })
        $total=$versions.Count
        $items=@($versions|Select-Object -Skip $skip -First $take)
    } else {
        $result=Get-ContentHttp "https://api.curseforge.com/v1/mods/$project/files?pageSize=$take&index=$skip$filters"
        $total=$result.pagination.totalCount
        $items=@(foreach($v in $result.data){
            $g=$v.gameVersions|Where-Object {$_ -match $script:PackGames}|Select-Object -First 1
            $l=$v.gameVersions|Where-Object {$script:PackCores[$_]}|Select-Object -First 1
            @{versionId=[string]$v.id;label=$v.displayName;game=$g;loader=$l;bytes=$v.fileLength;date=$v.fileDate
              server=$(if(!$g -or !$v.isAvailable -or !$v.downloadUrl -or (!$v.isServerPack -and !$v.serverPackFileId)){'unsupported'}else{'required'})}
        })
    }
    return @{items=$items;next=$(if($items.Count -and $skip+$items.Count -lt $total){$skip+$items.Count}else{-1})}
}
function Get-CurseFile([string]$Project,[string]$Release,[int]$Class=4471) {
    $id=Get-ContentId $Project curse
    $file=Get-ContentId $Release curse
    $m=(Get-ContentHttp "https://api.curseforge.com/v1/mods/$id").data
    if($m.gameId -ne 432 -or $m.classId -ne $Class -or $m.allowModDistribution -ne $true){throw "Проект $id не разрешает автоматическое распространение или имеет неподходящий тип."}
    $v=(Get-ContentHttp "https://api.curseforge.com/v1/mods/$id/files/$file").data
    $hash=($v.hashes|Where-Object algo -eq 1|Select-Object -First 1).value
    if([string]$v.modId -ne $id -or [string]$v.id -ne $file -or !$v.isAvailable -or $v.downloadUrl -notmatch '^https://(media|edge|mediafilez)\.forgecdn\.net/files/' -or $hash -notmatch '^[a-f0-9]{40}$'){throw "CurseForge не предоставляет проверяемый файл $id/$file."}
    return @{id=$id;source='curse';rel=$file;title=$m.name;label=$v.displayName;url=$v.downloadUrl;name=$v.fileName
      bytes=$v.fileLength;hash=$hash;deps=@();serverId=$v.serverPackFileId;isServer=$v.isServerPack;parent=$v.parentProjectFileId;games=$v.gameVersions}
}
function Get-PackRelease($p){
    $id=Get-ContentId $p.project $p.source
    $rel=Get-ContentId $p.versionId $p.source
    if($p.source -ceq 'curse') {
        $v=Get-CurseFile $id $rel
        if($v.isServer -and $v.parent){$v=Get-CurseFile $id $v.parent}
        if(!$v.serverId -or $v.name -notmatch '\.zip$'){throw 'У сборки нет доступного серверного ZIP с привязкой к основной версии.'}
        $v.server=Get-CurseFile $id $v.serverId
        if(!$v.server.isServer -or $v.server.name -notmatch '\.zip$'){throw 'CurseForge не подтвердил серверную сборку.'}
        return $v
    }
    if($p.source -cne 'modrinth' -or $rel -notmatch '^[a-z0-9]{1,32}$'){throw 'Неверный источник сборки.'}
    $m=Get-ContentHttp "https://api.modrinth.com/v2/project/$id"
    if($m.project_type -ne 'modpack' -or $m.server_side -eq 'unsupported'){throw 'Проект не поддерживает серверную установку.'}
    $v=Get-ContentHttp "https://api.modrinth.com/v2/version/$rel"
    $file=$v.files|Where-Object {$_.primary -and $_.filename -match '\.mrpack$'}|Select-Object -First 1
    if($v.project_id -cne $m.id -or $v.id -cne $rel -or $file.url -notmatch '^https://cdn\.modrinth\.com/data/[A-Za-z0-9]+/versions/[A-Za-z0-9]+/[^/?#]+$'){throw 'Не найден официальный MRPACK для выбранной версии.'}
    return @{id=$m.id;source='modrinth';rel=$rel;title=$m.title;label=$v.version_number;name=$file.filename;url=$file.url
      bytes=$file.size;hash=$file.hashes.sha512;deps=@();side=$m.server_side;games=$v.game_versions;loaders=$v.loaders}
}
