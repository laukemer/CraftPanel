# Cache metadata only. Selected release IDs are always resolved again locally.
$script:WizardSources+=@('ci.pufferfish.host','api.leavesmc.org','meta.quiltmc.org','maven.quiltmc.org','repo.spongepowered.org',
  'api.mohistmc.com','api.modrinth.com','mohistmc.com','net-secondary.web.minecraft-services.net','www.minecraft.net')
$script:WizardCores=@('Vanilla','CraftBukkit','Spigot','Paper','Purpur','Pufferfish','Folia','Leaves','Fabric','Quilt','Forge','NeoForge','Sponge','Mohist','Arclight','Magma','Banner','Velocity','BungeeCord','Waterfall','Bedrock','PocketMine-MP','PowerNukkitX')
$script:EngineProxy=@('BungeeCord','Velocity','Waterfall')
$script:EngineUDP=@('Bedrock','PocketMine-MP','PowerNukkitX')
$script:EngineNative=@('Bedrock','PocketMine-MP')
$script:EnginePaper=@('Paper','Folia','Velocity')
function Get-EngineMeta([string]$Url,[switch]$Xml,[string]$Sha1='') {
    # Catalog state belongs to one read-only request. Reuse just its fresh Mojang
    # manifest across provider, game and build lookups, never a stale fallback.
    $reuseManifest=$EngineCatalogState -and !$script:NoEngineCache -and !$Sha1 -and !$Xml -and $Url -ceq $script:GameManifest
    if($reuseManifest -and $EngineCatalogState.manifest){return $EngineCatalogState.manifest}
    $dir=Join-Path $script:WizardBase 'Engines'
    $null=[IO.Directory]::CreateDirectory($dir)
    Test-WizardPath $dir
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$id=[BitConverter]::ToString($sha.ComputeHash($script:WizardUtf.GetBytes($Url))).Replace('-','')}finally{$sha.Dispose()}
    $path=Join-Path $dir "$id.data"
    $cached=!$script:NoEngineCache -and [IO.File]::Exists($path) -and
      !([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -and ([IO.FileInfo]::new($path)).Length -le 10MB
    # Version descriptors have immutable, content-addressed URLs.
    if($cached -and $Sha1){
        $cached=(Get-FileHash -LiteralPath $path -Algorithm SHA1).Hash -eq $Sha1
        if($cached){return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path)) -ErrorAction Stop)}
    }
    $refresh=$EngineCatalogState.force -and !$EngineCatalogState.seen[$id]
    if($cached -and !$refresh -and [IO.File]::GetLastWriteTimeUtc($path) -gt [datetime]::UtcNow.AddMinutes(-12)){
        try {
            $body=[IO.File]::ReadAllText($path)
            if($Xml){return $body}
            $parsed=ConvertFrom-Json -InputObject $body -ErrorAction Stop
            if($reuseManifest){$EngineCatalogState.manifest=$parsed}
            return $parsed
        }catch{$cached=$false}
    }
    try{
        $body=if($Sha1){Get-WizardData $Url -Hash $Sha1 -Algorithm SHA1}else{Get-WizardData $Url}
        if(!$Xml){$parsed=ConvertFrom-Json -InputObject $body -ErrorAction Stop}
        elseif($Url.EndsWith('.xml') -and $body -notmatch '<version>'){throw 'Неверный формат каталога сборок.'}
        elseif($Url.EndsWith('/versions/') -and $body -notmatch 'href="\d+\.\d+'){throw 'Не удалось прочитать список сборок Spigot.'}
    }catch{
        # Stale data is allowed only for read-only lists. Installation revalidates the selected IDs.
        if(!$EngineCatalogState -or !$cached){throw}
        $EngineCatalogState.offline=$true
        $body=[IO.File]::ReadAllText($path)
        if($Xml){return $body}
        return (ConvertFrom-Json -InputObject $body -ErrorAction Stop)
    }
    if(!$script:NoEngineCache){
        if($EngineCatalogState){$EngineCatalogState.seen[$id]=$true}
        $tmp=Join-Path $dir ([guid]::NewGuid().ToString('N')+'.part')
        try{
            [IO.File]::WriteAllText($tmp,$body,$script:WizardUtf)
            if([IO.File]::Exists($path)){[IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)}
            else{[IO.File]::Move($tmp,$path)}
        }catch [IO.IOException]{}finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    }
    if($Xml){return $body}
    if($reuseManifest){$EngineCatalogState.manifest=$parsed}
    return $parsed
}
function Get-EngineAsset($Asset,[string]$Repo) {
    if ($Asset.digest -notmatch '^sha256:[a-f0-9]{64}$' -or
       !([string]$Asset.browser_download_url).StartsWith("https://github.com/$Repo/releases/download/",[StringComparison]::OrdinalIgnoreCase)){
        throw 'Релиз не содержит проверяемого файла GitHub.'
    }
    @{url=$Asset.browser_download_url; hash=$Asset.digest.Substring(7)}
}
function Get-EnginePaperData($Kind,$Contact) {
    if ($Contact.Length -gt 140 -or $Contact -notmatch '^(?:https://[a-z0-9.-]+\.[a-z]{2,}(?:/[\w./~-]*)?|[a-z0-9._+-]+@[a-z0-9.-]+\.[a-z]{2,})$') { throw 'PaperMC требует публичный контакт. Укажите адрес сайта или e-mail.' }
    $script:WizardPaperAgent="CraftPanel/$script:WizardVersion ($Contact)"
    "https://fill.papermc.io/v3/projects/$($Kind.ToLowerInvariant())"
}
function Get-EngineRows([string]$Kind,[string]$Game,[string]$Contact='') {
    if($Kind -cnotin $script:WizardCores -or ($Game -and $Game -cnotmatch $script:EngineGameId) -or
       (!$Game -and $Kind -notin ($script:EngineUDP+@('Pufferfish','Arclight')))){throw 'Неверная версия или ядро.'}
    switch($Kind){
        'Vanilla' {
            $entry=Get-WizardVersions -Archive -Experimental|Where-Object id -ceq $Game|Select-Object -First 1
            if($entry){@{build=$Game;date=$entry.releaseTime;beta=($entry.type -ne 'release')}}
        }
        'Fabric' {
            $loaders=Get-EngineMeta "https://meta.fabricmc.net/v2/versions/loader/$Game"
            $i=(Get-EngineMeta 'https://meta.fabricmc.net/v2/versions/installer'|Where-Object stable|Select-Object -First 1).version
            if($i -notmatch '^\d+\.\d+\.\d+$'){throw 'Нет стабильного установщика Fabric.'}
            foreach($item in $loaders){
                $l=$item.loader.version
                if($l -match '^\d+\.\d+\.\d+$'){
                    @{build=$l;beta=(!$item.loader.stable);jar='fabric-server-launch.jar';hash='';url="https://meta.fabricmc.net/v2/versions/loader/$Game/$l/$i/server/jar"}
                }
            }
        }
        'Quilt' {
            $install=@(Get-EngineMeta 'https://meta.quiltmc.org/v3/versions/installer')[0]
            if($install.url -notmatch '^https://maven\.quiltmc\.org/.+\.jar$' -or $install.hashes.sha256 -notmatch '^[a-f0-9]{64}$'){throw 'Нет установщика Quilt.'}
            $loaders=Get-EngineMeta "https://meta.quiltmc.org/v3/versions/loader/$Game"
            $tagged=@($loaders|Where-Object {$_.loader.version -match '^\d+\.\d+\.\d+(?:-(beta|alpha|rc)\.\d+)?$'})
            foreach($item in $tagged|Sort-Object @{expression={$_.loader.version -notmatch '-'};descending=$true},@{expression={[version]($_.loader.version.Split('-')[0])};descending=$true},@{expression={[int]$_.loader.build};descending=$true}){
                @{build=$item.loader.version;jar='quilt-server-launch.jar';url=$install.url;hash=$install.hashes.sha256;beta=($item.loader.version -match '-')}
            }
        }
        {$_ -in $script:EnginePaper} {
            $base=Get-EnginePaperData $Kind $Contact
            $key=$Game
            if($Kind -eq 'Velocity'){
                $v=(Get-EngineMeta $base).versions
                $key=$v.psobject.Properties | ForEach-Object {$_.Value}|Where-Object {$_ -match '^\d+\.\d+\.\d+(-SNAPSHOT)?$'} | Select-Object -First 1
                if(!$key){throw 'Версия Velocity недоступна.'}
            }
            $raw=Get-EngineMeta "$base/versions/$key/builds"
            foreach($entry in $raw|Sort-Object @{expression={$_.channel -eq 'STABLE'};descending=$true},@{expression={[int]$_.id};descending=$true}){
                $f=$entry.downloads.'server:default'
                if($f.url -match '^https://fill-data\.papermc\.io/' -and $f.checksums.sha256 -match '^[0-9a-f]{64}$'){
                    $v=if($Kind -eq 'Velocity'){"$key-$($entry.id)"}else{[string]$entry.id}
                    @{build=$v;url=$f.url;hash=$f.checksums.sha256;beta=($entry.channel -ne 'STABLE');date=$entry.time;changes=($entry.commits.message -join ' · ')}
                }
            }
        }
        'Purpur' {
            $raw=Get-EngineMeta "https://api.purpurmc.org/v2/purpur/$Game"
            $info=Get-EngineMeta "https://api.purpurmc.org/v2/purpur/$Game/$($raw.builds.latest)"
            foreach($n in $raw.builds.all |Where-Object {$_ -match '^\d+$'}|Sort-Object {[int]$_} -Descending){
                @{build=[string]$n;url="https://api.purpurmc.org/v2/purpur/$Game/$n/download";algorithm='MD5';beta=($info.metadata.type -in 'experimental','alpha','beta');date=$(if($n -eq $info.build -and $info.timestamp){[DateTimeOffset]::FromUnixTimeMilliseconds([long]$info.timestamp).UtcDateTime})}
            }
        }
        'Leaves' {
            $base="https://api.leavesmc.org/v2/projects/leaves/versions/$Game/builds"
            foreach($entry in (Get-EngineMeta $base).builds|Sort-Object {[int]$_.build} -Descending){
                $file=$entry.downloads.application
                if($file.sha256 -match '^[0-9a-f]{64}$' -and $file.name -match '^[\w.-]+\.jar$'){
                    @{build=[string]$entry.build;url="$base/$($entry.build)/downloads/$($file.name)";hash=$file.sha256;beta=($entry.channel -eq 'experimental');date=$entry.time;changes=($entry.changes.summary -join ' · ')}
                }
            }
        }
        'Pufferfish' {
            $hostUrl='https://ci.pufferfish.host'
            $jobs=(Get-EngineMeta "$hostUrl/api/json?tree=jobs[name]").jobs
            $groups=@($jobs.name|Where-Object {$_ -match '^Pufferfish-\d+\.\d+$' -and [version]$_.Substring(11) -ge [version]'1.18'}|Sort-Object {[version]$_.Substring(11)} -Descending)
            $group=if($Game){([version]$Game).ToString(2)}else{''}
            if("Pufferfish-$group" -in $groups){$groups=@("Pufferfish-$group")+@($groups|Where-Object {$_ -ne "Pufferfish-$group"})}
            foreach($job in $groups|Select-Object -First 6){
                $base="$hostUrl/job/$job"
                $ci=Get-EngineMeta "$base/api/json?tree=builds[number,artifacts[fileName,relativePath],result]{0,80}"
                foreach($entry in $ci.builds|Where-Object result -eq 'SUCCESS'){
                    foreach($artifact in $entry.artifacts){
                        if($artifact.relativePath -match '^[a-z0-9_/-]+/pufferfish-paperclip-(\d+\.\d+(?:\.\d+)?)-[\w.-]+\.jar$'){
                            $mc=$Matches[1]
                            if([version]$mc -ge [version]'1.18.2'){
                                $variant=if($artifact.fileName -like '*reobf.jar'){'-reobf'}else{''}
                                @{game=$mc;build=([string]$entry.number+$variant);url="$base/$($entry.number)/artifact/$($artifact.relativePath)";hash='';beta=$true}
                            }
                        }
                    }
                }
            }
        }
        {$_ -in 'Spigot','CraftBukkit'} {
            $git=Get-Command 'git.exe' -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
            if(!$git){throw "Для сборки $Kind нужен Git for Windows."}
            $tags=Get-EngineMeta "https://hub.spigotmc.org/versions/$Game.json"
            if(!$tags.refs.Spigot){throw "$Kind не поддерживает $Game."}
            $tool=(Get-EngineMeta 'https://api.github.com/repos/SpigotMC/BuildTools/releases/latest').assets|Where-Object name -ceq 'BuildTools.jar'|Select-Object -First 1
            $row=Get-EngineAsset $tool 'SpigotMC/BuildTools'
            $row.build=[string]$tags.name
            $row
        }
        'Forge' {
            $base='https://maven.minecraftforge.net/net/minecraftforge/forge'
            $meta=Get-EngineMeta "$base/maven-metadata.xml" -Xml
            $builds=[regex]::Matches($meta,('<version>'+[regex]::Escape($Game)+'-(\d+\.\d+\.\d+)</version>'))|ForEach-Object {$_.Groups[1].Value}|Sort-Object {[version]$_} -Descending
            foreach($v in $builds){
                @{build=$v;url="$base/$Game-$v/forge-$Game-$v-installer.jar";jar='';argFile="libraries/net/minecraftforge/forge/$Game-$v/win_args.txt"}
            }
        }
        'NeoForge' {
            $mc=[version]$Game
            if ($mc -lt [version]'1.20.2'){throw 'Для NeoForge выберите Minecraft 1.20.2 или новее.'}
            $prefix=Get-NeoPrefix $mc
            $base='https://maven.neoforged.net/releases/net/neoforged/neoforge'
            $meta=Get-EngineMeta "$base/maven-metadata.xml" -Xml
            $builds=[regex]::Matches($meta,('<version>('+[regex]::Escape($prefix)+'\.\d+(?:-beta)?)</version>'))|ForEach-Object {$_.Groups[1].Value}|Sort-Object @{expression={$_ -notlike '*-beta'};descending=$true},@{expression={[version]($_ -replace '-beta','')};descending=$true}
            foreach($v in $builds){
                @{build=$v;url="$base/$v/neoforge-$v-installer.jar";jar='';argFile="libraries/net/neoforged/neoforge/$v/win_args.txt";beta=($v -like '*-beta')}
            }
        }
        'Sponge' {
            $base='https://repo.spongepowered.org/repository/maven-releases/org/spongepowered/spongevanilla'
            $meta=Get-EngineMeta "$base/maven-metadata.xml" -Xml
            $builds=@([regex]::Matches($meta,('<version>('+[regex]::Escape($Game)+'-[a-zA-Z0-9.-]+)</version>'))|ForEach-Object {$_.Groups[1].Value})
            [array]::Reverse($builds)
            foreach($v in $builds){@{build=$v;url="$base/$v/spongevanilla-$v-universal.jar";beta=($v -match 'RC|SNAPSHOT')}}
        }
        {$_ -in 'Mohist','Banner'} {
            $base="https://api.mohistmc.com/project/$($Kind.ToLowerInvariant())/$Game/builds"
            foreach($entry in Get-EngineMeta $base){
                if($entry.file_sha256 -match '^[a-f0-9]{64}$' -and $entry.id -match '^\d+$'){
                    @{build=[string]$entry.id;url="$base/$($entry.id)/download";hash=$entry.file_sha256;loader=$entry.loader.fabric_version;beta=$true;date=$entry.build_date;changes=$entry.commit.changelog}
                }
            }
        }
        {$_ -in 'PowerNukkitX','PocketMine-MP','Arclight','BungeeCord'} {
            $repo=@{'PowerNukkitX'='PowerNukkitX/PowerNukkitX';'PocketMine-MP'='pmmp/PocketMine-MP';Arclight='IzzelAliz/Arclight';BungeeCord='SpigotMC/BungeeCord'}[$Kind]
            $releases=Get-EngineMeta "https://api.github.com/repos/$repo/releases?per_page=24"
            foreach($release in $releases){
                if($release.draft){continue}
                foreach($a in $release.assets){
                    if($a.digest -notmatch '^sha256:[a-f0-9]{64}$'){continue}
                    $row=@{build=([string]$release.tag_name -replace '^build/','');beta=[bool]$release.prerelease;date=$release.published_at;changes=$release.body}
                    if($Kind -eq 'PowerNukkitX' -and $a.name -eq 'powernukkitx.jar' -and $release.body -match 'Minecraft Version\*\*\s*\|\s*([\d.]+)'){
                        $row.game=$Matches[1]
                    }elseif($Kind -eq 'PocketMine-MP' -and $a.name -eq 'PocketMine-MP.phar' -and $release.body -match 'Bedrock Edition ([\d.]+)'){
                        $row.game=$Matches[1]
                        $row.jar='PocketMine-MP.phar'
                    }elseif($Kind -eq 'Arclight' -and $a.name -match '^arclight-(?:neoforge|forge|fabric)-([\d.]+)-[\w.-]+\.jar$'){
                        $row.game=$Matches[1];$row.build=$a.name.Substring(9,$a.name.Length-13)
                    }elseif($Kind -ne 'BungeeCord' -or $a.name -ne 'BungeeCord.jar'){continue}
                    if($row.build -match '^[\w.-]{1,100}$'){$row+(Get-EngineAsset $a $repo)}
                }
            }
        }
        'Bedrock' {
            $links=(Get-EngineMeta 'https://net-secondary.web.minecraft-services.net/api/v1.0/download/links').result.links
            foreach($entry in $links){
                if($entry.downloadType -ceq 'serverBedrockWindows' -and $entry.downloadUrl -match '^https://www\.minecraft\.net/bedrockdedicatedserver/bin-win/bedrock-server-((\d+\.\d+\.\d+)\.\d+)\.zip$'){
                    @{build=$Matches[1];game=$Matches[2];url=$entry.downloadUrl;hash='';jar='bedrock_server.exe'}
                }
            }
        }
        default{throw "Для $Kind доступна установка собственного JAR из доверенного источника."}
    }
}
# A catalog is a list of IDs, never a set of client-supplied URLs. Intersect the provider
# list with Mojang's signed-by-hash manifest entries in their actual release order.
function Get-EngineGames([string]$Kind,[string]$Contact='',[switch]$Experimental) {
    if($Kind -cnotin $script:WizardCores){throw 'Неизвестное ядро.'}
    if($Kind -in $script:EngineUDP -or $Kind -in 'Pufferfish','Arclight'){
        $available=if($null -ne $EngineGameRows){$EngineGameRows}else{Get-EngineRows $Kind '' $Contact}
        return ($available | ForEach-Object {$_.game} | Where-Object {$_ -match '^\d+\.\d+(\.\d+)?$'} | Sort-Object {[version]$_} -Unique -Descending)
    }
    $games=@(Get-WizardVersions -Experimental:$Experimental -Archive:($Kind -in 'Vanilla','Paper') | ForEach-Object {$_.id})
    $provider=switch($Kind){
        'Vanilla' {return $games}
        {$_ -in 'Magma','Waterfall'} {throw 'Для этого архивного ядра выберите «Своё ядро».'}
        {$_ -in $script:EngineProxy} {return ($games|Where-Object {$_ -cmatch $script:StableGameId})}
        'Fabric' {(Get-EngineMeta 'https://meta.fabricmc.net/v2/versions/game').version}
        'Quilt' {(Get-EngineMeta 'https://meta.quiltmc.org/v3/versions/game').version}
        {$_ -in 'Paper','Folia'} {
            $base=Get-EnginePaperData $Kind $Contact
            (Get-EngineMeta $base).versions.psobject.Properties | ForEach-Object {$_.Value}
        }
        'Purpur' {(Get-EngineMeta 'https://api.purpurmc.org/v2/purpur').versions}
        'Leaves' {(Get-EngineMeta 'https://api.leavesmc.org/v2/projects/leaves').versions}
        {$_ -in 'Mohist','Banner'} {(Get-EngineMeta "https://api.mohistmc.com/project/$($Kind.ToLowerInvariant())/versions").name}
        {$_ -in 'CraftBukkit','Spigot'} {
            $index=Get-EngineMeta 'https://hub.spigotmc.org/versions/' -Xml
            [regex]::Matches($index,'href="(\d+\.\d+(?:\.\d+)?)\.json"') | ForEach-Object {$_.Groups[1].Value}
        }
        {$_ -in 'Sponge','Forge'} {
            $base=if($Kind -eq 'Forge'){'https://maven.minecraftforge.net/net/minecraftforge/forge'}else{'https://repo.spongepowered.org/repository/maven-releases/org/spongepowered/spongevanilla'}
            $index=Get-EngineMeta "$base/maven-metadata.xml" -Xml
            $pattern=if($Kind -eq 'Forge'){'\d+\.\d+\.\d+'}else{'[a-zA-Z0-9.-]+'}
            [regex]::Matches($index,"<version>(\d+\.\d+(?:\.\d+)?)-$pattern</version>") | ForEach-Object {$_.Groups[1].Value}
        }
        'NeoForge' {
            $index=Get-EngineMeta 'https://maven.neoforged.net/releases/net/neoforged/neoforge/maven-metadata.xml' -Xml
            $builds=@{}
            foreach($m in [regex]::Matches($index,'<version>(\d+\.\d+(?:\.\d+)?)\.\d+(-beta)?</version>')){
                if(!$m.Groups[2].Success -or !$builds.ContainsKey($m.Groups[1].Value)){$builds[$m.Groups[1].Value]=$m.Groups[2].Success}
            }
            foreach($game in $games){
                if($game -cnotmatch $script:StableGameId -or [version]$game -lt [version]'1.20.2'){continue}
                $prefix=Get-NeoPrefix $game
                if($builds.ContainsKey($prefix)){
                    if($EngineCatalogState -and $builds[$prefix]){$EngineCatalogState.beta[$game]=$true}
                    $game
                }
            }
        }
        default{throw 'У ядра нет каталога игровых версий.'}
    }
    $known=@{}
    foreach($game in $provider){$known[[string]$game]=$true}
    $games|Where-Object {$known[$_]}
}
function Get-NeoPrefix([version]$Game) {
    $patch=[math]::Max($Game.Build,0)
    if($Game.Major -eq 1){return "$($Game.Minor).$patch"}
    return "$($Game.Major).$($Game.Minor).$patch"
}
function Get-EngineChoices($req) {
    $EngineCatalogState=@{force=($req.force -eq $true);seen=@{};offline=$false;beta=@{}}
    $kind=[string]$req.core
    $contact=[string]$req.contact
    $game=[string]$req.version
    $EngineGameRows=$null
    if($kind -in $script:EngineUDP -or $kind -in 'Pufferfish','Arclight'){
        $EngineGameRows=@(Get-EngineRows $kind '' $contact)
    }
    $versions=@(Get-EngineGames $kind $contact -Experimental:($req.experimental -eq $true -or ($game -and $game -cnotmatch $script:StableGameId)))
    if($req.template){
        $tpl=Get-WizardTemplates|Where-Object id -ceq $req.template|Select-Object -First 1
        if(!$tpl -or ($tpl.id -ne 'custom' -and $tpl.core -cne $kind)){throw 'Проверьте выбранный шаблон.'}
        if($tpl.versions){$versions=@($versions|Where-Object {$_ -in $tpl.versions})}
        if($tpl.projects){
            foreach($project in $tpl.projects){
                $projectVersions=(Get-EngineMeta "https://api.modrinth.com/v2/project/$project").game_versions
                $versions=@($versions|Where-Object {$_ -in $projectVersions})
            }
        }
    }
    $resolved=@{}
    if($kind -in 'Mohist','Banner'){
        # The provider also lists branches for which no binary was ever published.
        foreach($v in $versions){$resolved[$v]=@(Get-EngineRows $kind $v $contact)}
        $versions=@($versions|Where-Object {$resolved[$_].Count -gt 0})
    }
    if(!$versions.Count){throw "Нет совместимых версий Minecraft для $kind."}
    $beta=$EngineCatalogState.beta
    foreach($v in $versions){if($v -cnotmatch $script:StableGameId -or $kind -in 'Mohist','Banner'){$beta[$v]=$true}}
    if($null -ne $EngineGameRows){
        foreach($v in $versions){if(!($EngineGameRows|Where-Object {$_.game -eq $v -and !$_.beta}|Select-Object -First 1)){$beta[$v]=$true}}
    }
    if($kind -in 'Paper','Folia','Purpur','Leaves','Sponge'){
        # A newly released game can have only experimental server builds.
        foreach($v in @($versions|Where-Object {!$beta[$_]}|Select-Object -First 8)){
            try{$resolved[$v]=@(Get-EngineRows $kind $v $contact)}
            catch{if($v -eq $game -or !$game){throw};break}
            if($resolved[$v]|Where-Object {!$_.beta}|Select-Object -First 1){break}
            $beta[$v]=$true
        }
    }
    $latest=$versions | Where-Object {!$beta[$_]} | Select-Object -First 1
    if(!$game -or ($req.catalog -and ($game -notin $versions -or ($beta[$game] -and !$req.experimental -and $latest)))){
        $game=if($latest){$latest}else{$versions[0]}
    }
    if($game -cnotin $versions){throw "$kind не поддерживает Minecraft $game."}
    $rows=if($null -ne $EngineGameRows){$EngineGameRows|Where-Object game -eq $game}
          elseif($resolved.ContainsKey($game)){$resolved[$game]}
          else{Get-EngineRows $kind $game $contact}
    if(!$rows){throw "Нет доступной сборки $kind для Minecraft $game."}
    $releases=@(foreach($row in $rows){
        $date=if($row.date -is [datetime]){$row.date.ToUniversalTime().ToString('o')}else{[string]$row.date}
        $changes=[string]$row.changes
        if($changes.Length -gt 480){$changes=$changes.Substring(0,480)+'…'}
        @{build=[string]$row.build;beta=[bool]($row.beta -or $game -cnotmatch $script:StableGameId);date=$date;changes=$changes}
    })
    # Retain provider ordering within each channel and prefer a stable installer by default.
    $releases=@($releases|Where-Object {!$_.beta})+@($releases|Where-Object {$_.beta})
    if(!($releases|Where-Object {!$_.beta})){
        $beta[$game]=$true
        if($latest -eq $game){$latest=$null}
    }
    return @{versions=$versions;version=$game;latest=[string]$latest;experimental=@($versions|Where-Object {$beta[$_]});builds=$releases;offline=$EngineCatalogState.offline}
}
function Get-EngineMajor([string]$Kind,[version]$mc,[int]$Major) {
    if($Kind -eq 'Paper' -and $mc -lt [version]'1.18'){
        $Major=if($mc -lt [version]'1.12'){8}elseif($mc -lt [version]'1.16.5'){11}elseif($mc -lt [version]'1.17'){16}else{17}
    }
    if($Major -notin 8..99){throw 'Java для этой версии не поддерживается.'}
    if($Kind -in 'Paper','Purpur','Folia','Leaves','Pufferfish' -and $mc -ge [version]'1.20'){$Major=[math]::Max($Major,21)}
    if($Kind -in $script:EngineProxy){$Major=25}
    return $Major
}
function Resolve-EngineFile([string]$Game,[string]$Kind,[string]$Contact,[string]$Build,[string]$Custom) {
    if($Kind -cnotin $script:WizardCores -or $Game -cnotmatch $script:EngineGameId){throw 'Неверная версия или ядро.'}
    $pre=$Game -cnotmatch $script:StableGameId
    if($pre -and $Kind -notin 'Vanilla','Fabric','Quilt','Paper','Folia'){throw 'Предварительные релизы этого ядра не поддерживаются.'}
    $d=@{major=0;algorithm='SHA256';jar='server.jar';argFile='';beta=$false}
    if($Kind -notin $script:EngineUDP){
        $entry=Get-WizardVersions -Experimental -Archive:($Kind -in 'Vanilla','Paper') |Where-Object id -CEQ $Game|Select-Object -First 1
        if(!$entry){throw 'Выберите поддерживаемый релиз Minecraft.'}
        $pre=$entry.type -cne 'release'
        if($pre -and $Kind -notin 'Vanilla','Fabric','Quilt','Paper','Folia'){throw 'Это ядро не поддерживает предварительные версии.'}
        $meta=Read-GameVersion $entry
        $mc=Get-GameBaseline $Game
        $d.major=Get-EngineMajor $Kind $mc $meta.javaVersion.majorVersion
        $d.vanilla=$meta.downloads.server
        if(!(Test-GameServer $d.vanilla)){throw 'Не найден официальный сервер Minecraft.'}
    }elseif($Kind -eq 'PowerNukkitX'){$d.major=25}
    if($Custom){
        if($Kind -in $script:EngineNative -or $Custom -notmatch '^[A-Za-z]:\\[^:]+\.jar$' -or [IO.Path]::GetFullPath($Custom) -ne $Custom){throw 'Выберите локальный исполняемый JAR.'}
        Test-WizardPath ([IO.Path]::GetDirectoryName($Custom))
        $f=[IO.FileInfo]::new($Custom)
        if(!$f.Exists -or $f.Length -gt 500MB -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Файл недоступен или больше 500 МБ.'}
        Test-WizardJar $Custom
        $meta=Read-JarInfo $Custom
        if($meta.version -match '^\d+\.\d+(\.\d+)?$' -and $meta.version -ne $Game){throw "Файл рассчитан на Minecraft $($meta.version)."}
        $d.custom=$Custom;$d.hash=(Get-FileHash -LiteralPath $Custom).Hash;$d.build='jar-'+$d.hash.Substring(0,16)
        $d.beta=$true
        return $d
    }
    $rows=@(Get-EngineRows $Kind $Game $Contact|Where-Object { !$_.game -or $_.game -eq $Game })
    if(!$Build -and $Kind -eq 'Forge'){
        $recommended=(Get-EngineMeta 'https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json').promos."$Game-recommended"
        if($recommended -in $rows.build){$Build=$recommended}
    }
    if(!$Build){$Build=($rows|Where-Object {!$_.beta}|Select-Object -First 1).build}
    $row=$rows|Where-Object {!$Build -or $_.build -ceq $Build}|Select-Object -First 1
    if(!$row){throw "Для $Kind $Game нет этой сборки. Обновите список версий."}
    foreach($key in $row.Keys){$d[$key]=$row[$key]}
    if($pre){$d.beta=$true}
    switch($Kind){
        'Vanilla' {$d.hash=$d.vanilla.sha1;$d.url=$d.vanilla.url;$d.algorithm='SHA1'}
        'Purpur' {
            $p=Get-EngineMeta "https://api.purpurmc.org/v2/purpur/$Game/$($d.build)"
            if($p.result -ne 'SUCCESS' -or $p.md5 -notmatch '^[a-f0-9]{32}$'){throw 'Не получена контрольная сумма Purpur.'}
            $d.beta=($p.metadata.type -in 'experimental','alpha','beta')
            $d.hash=$p.md5
        }
        {$_ -in 'Forge','NeoForge','Sponge'} {
            $d.hash=(Get-WizardData ($d.url+'.sha256')).Trim()
            if($d.hash -notmatch '^[a-f0-9]{64}$'){throw "Не получена контрольная сумма $Kind."}
        }
        'Banner' {$d.jar='fabric-server-launch.jar';$d.base=Resolve-EngineFile $Game 'Fabric' '' $row.loader ''}
        'PocketMine-MP' {
            $v=Get-EngineMeta 'https://api.github.com/repos/pmmp/PHP-Binaries/releases/latest'
            $a=$v.assets|Where-Object name -match '^PHP-8\.\d+-Windows-x64-PM5\.zip$'|Select-Object -First 1
            $d.php=Get-EngineAsset $a 'pmmp/PHP-Binaries'
        }
    }
    return $d
}
function Expand-EngineArchive($Archive,$Folder) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    try{
        $size=0L
        if($zip.Entries.Count -gt 100000){throw 'Слишком много объектов в архиве.'}
        foreach($e in $zip.Entries){
            $size+=$e.Length
            $rel=$e.FullName.Replace('\','/')
            if($size -gt 2GB -or $rel -match '(^/|:|(^|/)\.\.?(/|$)|//|[. ](/|$)|(^|/)(con|aux|nul|prn|com\d|lpt\d)(\.|/|$))' -or $rel.Length -gt 215){throw 'Неверный архив сервера.'}
            $full=[IO.Path]::GetFullPath((Join-Path $Folder $rel))
            if(!$full.StartsWith($Folder+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Небезопасный путь архива.'}
            if(!$e.Name){$null=[IO.Directory]::CreateDirectory($full);continue}
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($full))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e,$full,$false)
        }
    }finally{$zip.Dispose()}
    [IO.File]::Delete($Archive)
}
function Install-EngineNative($Folder,$Kind,$Files){
    if($Kind -eq 'Bedrock'){
        Get-WizardData $Files.url "$Folder\bds.zip" '' SHA256 600 'Bedrock Dedicated Server' 35 65
        Expand-EngineArchive "$Folder\bds.zip" $Folder
        $sig=Get-AuthenticodeSignature -LiteralPath "$Folder\bedrock_server.exe"
        if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '^CN=Microsoft Corporation,'){throw 'Не удалось подтвердить подпись Microsoft.'}
    }else{
        Get-WizardData $Files.url "$Folder\PocketMine-MP.phar" $Files.hash SHA256 70 'PocketMine-MP' 35 49
        Get-WizardData $Files.php.url "$Folder\php.zip" $Files.php.hash SHA256 120 'PHP' 50 65
        Expand-EngineArchive "$Folder\php.zip" $Folder
        if(![IO.File]::Exists("$Folder\bin\php\php.exe")){throw 'PHP не найден в архиве.'}
    }
}
function Get-EngineRuntimes($Kind,$Major,[string]$Version=''){
    if(!$Major){return}
    [int]$Major
    if($Kind -eq 'Vanilla' -and (!$Version -or ($Version -cmatch $script:StableGameId -and (Get-GameBaseline $Version) -ge [version]'1.18.2'))){
        $lts=try{(Get-EngineMeta 'https://api.adoptium.net/v3/info/available_releases').available_lts_releases}catch{@(17,21,25)}
        $lts|Where-Object {$_ -in 17..99 -and [int]$_ -gt $Major}|ForEach-Object {[int]$_}|Sort-Object -Unique
    }
}
function Save-EngineDescriptor($Folder,$Req,$Files){
    $path=Join-Path $Folder '.craftpanel'
    $null=[IO.Directory]::CreateDirectory($path);Test-WizardPath $path
    $cfg=[ordered]@{build=$Files.build;game=$Req.version;core=$Req.core;major=[int]$Req.major;heap=[int]$Req.heap;
        minHeap=[int]$Req.minHeap;gc=[string]$Req.gc;cpu=[int]$Req.cpu;custom=[bool]$Files.custom;
        minimumJava=[int]$Files.major;mojangLog=[bool]$Files.mojangLog;experimental=[bool]$Files.beta}
    $cfg.sha256=(Get-FileHash -LiteralPath (Join-Path $Folder ($Files.jar+$Files.argFile))).Hash
    [IO.File]::WriteAllText("$path\engine.json",($cfg|ConvertTo-Json -Compress),$script:WizardUtf)
}
function Write-EngineSpecialConfig($Folder,$Req) {
    $core=$Req.core
    $port=[int]$Req.port
    $bind=if($Req.localOnly){'127.0.0.1'}else{'0.0.0.0'}
    $file="$Folder\server.properties"
    $cfg=@("server-ip=$bind","server-port=$port","max-players=$([int]$Req.players)",'online-mode=true','enable-rcon=false','enable-query=false')
    if($core -in $script:EngineProxy){
        $targets=@($Req.backends)
        if(!$Req.backends){$targets=@(25566)}
        if($targets.Count -gt 12){throw 'Максимум 12 внутренних серверов.'}
        $ports=@()
        foreach($target in $targets){
            $num=Get-WizardInteger $target 1024 65535 'Порт сервера'
            if($num -eq $port -or $num -in $ports){throw 'Порты прокси и серверов должны различаться.'}
            $ports+=$num
        }
        $i=0
        if($core -eq 'Velocity'){
            $lines=@('config-version = "2.7"',('bind = "'+$bind+':'+$port+'"'),'online-mode = true','player-info-forwarding-mode = "modern"','forwarding-secret-file = "forwarding.secret"',"show-max-players = $($Req.players)",'[servers]')
            foreach($num in $ports){$i++;$lines+="server$i = ""127.0.0.1:$num"""}
            $lines+='try = ["server1"]'
            [IO.File]::WriteAllLines("$Folder\velocity.toml",$lines,$script:WizardUtf)
            $bytes=New-Object 'byte[]' 32
            $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
            try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
            [IO.File]::WriteAllText("$Folder\forwarding.secret",[Convert]::ToBase64String($bytes),$script:WizardUtf)
        }else{
            $lines=@('online_mode: true','ip_forward: true','listeners:',"- host: $($bind):$port","  max_players: $($Req.players)",'  query_enabled: false','  priorities:','  - server1','servers:')
            foreach($num in $ports){$i++;$lines+=@("  server$($i):","    address: 127.0.0.1:$num",'    restricted: false','    motd: CraftPanel')}
            [IO.File]::WriteAllLines("$Folder\config.yml",$lines,$script:WizardUtf)
        }
    }else{
        $cfg+=@('level-name=world',('allow-list='+$Req.whitelist.ToString().ToLowerInvariant()),('white-list='+$Req.whitelist.ToString().ToLowerInvariant()),"gamemode=$($Req.game)","difficulty=$($Req.diff)","view-distance=$([int]$Req.view)",('level-seed='+$Req.seed))
        if($core -eq 'Bedrock'){
            if($Req.localOnly){throw 'Bedrock Dedicated Server не поддерживает локальную привязку. Выберите LAN или прямое подключение.'}
            $cfg+=@("server-name=$($Req.name)",'enable-lan-visibility=false',('tick-distance='+[math]::Min(12,[Math]::Max(4,[int]$Req.sim))))
        }
    }
    [IO.File]::WriteAllLines($file,$cfg,$script:WizardUtf)
}

function Invoke-EngineOperation($req){
    if($req.op -eq 'engineUpdate' -and ($Core -in 'Vanilla','Fabric','Quilt','Forge','NeoForge','CraftBukkit','Spigot','Paper','Purpur','Leaves','Pufferfish','Folia' -or [IO.File]::Exists("$Root\.craftpanel-content\pack.json"))){
        throw 'Используйте «Версия и ядро» либо обновите установленный модпак целиком.'
    }
    if($Server.legacy -or $Server.argFile -or $Server.core -in 'Bedrock','PocketMine-MP','Banner','Waterfall','Magma'){throw 'Используйте отдельную установку или обновление от поставщика этого ядра.'}
    if($Server.jar -notmatch '^[\p{L}\d_. +()-]+\.jar$'){throw 'Проверьте JAR сервера.'}
    $file=Join-Path $Root $Server.jar
    if([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint){throw 'Ожидается обычный файл.'}
    $sum=(Get-FileHash -LiteralPath $file).Hash
    $info=Read-MetaText "$Root\.craftpanel\engine.json"|ConvertFrom-Json
    if($req.op -eq 'engineCheck'){
        $check=Get-EngineChoices @{core=$Core;version=$Version;contact=$req.contact}
        return @{builds=$check.builds;current=$(if($info.build){$info.build}else{$sum.Substring(0,12)});sha=$sum}
    }
    if ($sum -cne $req.confirm){throw 'Файл изменился. Обновите список.'}
    $guard=Enter-McLock
    $tmp=Join-Path $Root ('.cp-'+[guid]::NewGuid().ToString('N').Substring(0,12))
    try{
        $script:NoEngineCache=$true
        $meta=Resolve-EngineFile $Version $Core $req.contact $req.build ''
        if($meta.major -gt $Server.major){throw 'Требуется более новая Java.'}
        $null=[IO.Directory]::CreateDirectory($tmp)
        Install-WizardCore $tmp $Core $Version $Java $meta
        $new=Join-Path $tmp $meta.jar
        Test-WizardJar $new
        if((Get-FileHash -LiteralPath $file).Hash -cne $sum){throw 'Содержимое JAR изменилось.'}
        $prev=Join-Path "$Root\backups" ('engine-'+(Get-Date -Format yyyyMMdd-HHmmss-fff)+'.jar')
        [IO.File]::Replace($new,$file,$prev)
        if($info){
            try{
                $info.build=$meta.build
                $info.sha256=(Get-FileHash -LiteralPath $file).Hash
                Save-McText "$Root\.craftpanel\engine.json" ($info|ConvertTo-Json)
            }catch{
                [IO.File]::Replace($prev,$file,[Management.Automation.Language.NullString]::Value)
                throw
            }
        }
        return "Ядро обновлено. Исходная версия в $prev"
    }finally{
        $guard.Dispose()
        if([IO.Directory]::Exists($tmp)){Remove-WizardStage $Root $tmp}
    }
}
