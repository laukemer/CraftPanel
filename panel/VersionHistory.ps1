# Shared by the library, the installation wizard and the managed launcher (PowerShell 5.1).
# The manifest is the authority for installable IDs. This syntax guard is also used offline.
$script:EngineGameId='^(?:\d{1,2}\.\d{1,3}(?:\.\d{1,3})?(?:-(?:snapshot|pre|rc)-?\d{1,3}| Pre-Release \d{1,2})?|\d{2}w\d{2}[a-z][a-z0-9_]{0,24}|3D Shareware v1\.34|1\.RV-Pre1)\z'
$script:StableGameId='^\d{1,2}\.\d{1,3}(?:\.\d{1,3})?\z'
$script:GameManifest='https://piston-meta.mojang.com/mc/game/version_manifest_v2.json'
function Get-GameBaseline([string]$Version){
    # For feature gates only. Never infer build existence or the Java runtime from a weekly number.
    if($Version -cmatch '^(\d{1,2}\.\d{1,3}(?:\.\d{1,3})?)(?:-| |$)'){return [version]$Matches[1]}
    if($Version -ceq '3D Shareware v1.34'){return [version]'1.14'}
    if($Version -ceq '1.RV-Pre1'){return [version]'1.9'}
    if($Version -cmatch '^(\d{2})w(\d{2})[a-z]'){
        $week=[int]($Matches[1]+$Matches[2])
        # Snapshot series and feature boundaries, ordered newest first.
        foreach($row in @(
            '2614 26.1','2541 1.21.11','2531 1.21.9','2514 1.21.6','2502 1.21.5',
            '2444 1.21.4','2433 1.21.2','2418 1.21','2414 1.20.5','2340 1.20.3',
            '2331 1.20.2','2312 1.20','2303 1.19.4','2242 1.19.3','2224 1.19.1',
            '2211 1.19','2203 1.18.2','2144 1.18','2045 1.17','2027 1.16.2',
            '2006 1.16','1934 1.15','1843 1.14','1830 1.13.1','1743 1.13',
            '1731 1.12.1','1706 1.12','1650 1.11.1','1632 1.11','1620 1.10',
            '1531 1.9','1402 1.8','1336 1.7','1316 1.6'
        )){
            if($week -ge [int]$row.Substring(0,4)){return [version]$row.Substring(5)}
        }
    }
    return [version]'0.0'
}
function Get-GameCategory($Entry){
    switch($Entry.type){
        'old_alpha'{return 'Alpha'}
        'old_beta'{return 'Beta'}
        'release'{return 'Release'}
        'snapshot'{
            if($Entry.id -match '(?:-pre-?| Pre-Release )\d+$' -or $Entry.id -match $script:StableGameId){return 'Pre-release'}
            if($Entry.id -match '-rc-?\d+$'){return 'Release Candidate'}
            return 'Snapshot'
        }
    }
    return 'Other'
}
function Get-GameLogFix([string]$Version,[string]$Core){
    # Mojang's official server mitigations for the legacy Log4j releases.
    # https://www.minecraft.net/en-us/article/important-message--security-vulnerability-java-edition
    if($Core -notin 'Vanilla','Paper'){return}
    $base=Get-GameBaseline $Version
    if($base -lt [version]'1.7' -or $base -ge [version]'1.18.1'){return}
    if($base -ge [version]'1.17' -and $Version -notmatch '^(20w|21w(?:0\d|1[0-8]))'){return @{flag=' -Dlog4j2.formatMsgNoLookups=true '}}
    if($base -ge [version]'1.12'){
        return @{file='log4j2_112-116.xml';sha1='02937d122c86ce73319ef9975b58896fc1b491d1'}
    }
    return @{file='log4j2_17-111.xml';sha1='4bb89a97a66f350bc9f73b3ca8509632682aea2e'}
}
function Get-GameLogOptions([string]$Root,[string]$Version,[string]$Core,$Engine){
    $fix=Get-GameLogFix $Version $Core
    if(!$fix){return ''}
    if($fix.flag){return $fix.flag}
    if(!$Engine.mojangLog){return ''} # Imported servers keep their own logging configuration.
    $name='.craftpanel/'+$fix.file
    $path=Join-Path $Root $name
    if(![IO.File]::Exists($path) -or ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -or
       (Get-FileHash -LiteralPath $path -Algorithm SHA1).Hash -ne $fix.sha1){
        throw 'Не удалось проверить защитную конфигурацию Log4j от Mojang. Восстановите файл перед запуском.'
    }
    return " -Dlog4j.configurationFile=$name "
}

function Read-GameVersion($Entry){
    if(!$Entry -or $Entry.sha1 -notmatch '^[a-f0-9]{40}\z' -or
       $Entry.url -notmatch '^https://piston-meta\.mojang\.com/v1/packages/([a-f0-9]{40})/' -or $Matches[1] -ne $Entry.sha1){
        throw 'Не удалось проверить источник данных версии Minecraft.'
    }
    $data=Get-EngineMeta $Entry.url -Sha1 $Entry.sha1
    if($data.id -cne $Entry.id){throw 'Манифест и описание Minecraft относятся к разным версиям.'}
    return $data
}
function Test-GameServer($ServerFile){
    return ($ServerFile.sha1 -match '^[a-f0-9]{40}\z' -and
        $ServerFile.url -match '^https://(?:piston-data|launcher)\.mojang\.com/v1/objects/([a-f0-9]{40})/server\.jar\z' -and
        $Matches[1] -eq $ServerFile.sha1)
}
function Get-GameHistory($Request){
    $manifest=Get-EngineMeta $script:GameManifest
    if(!$manifest.versions){throw 'Пустой каталог версий Minecraft.'}
    $target=[string]$Request.version
    if($target){
        $entry=$manifest.versions|Where-Object id -CEQ $target|Select-Object -First 1
        if(!$entry){throw 'Такой версии нет в манифесте Mojang.'}
        $data=Read-GameVersion $entry
        $result=@{version=$target;offline=$EngineCatalogState.offline;available=$false;major=0;reason=''}
        if(!$data.downloads.server){$result.reason='missing'}
        elseif(!(Test-GameServer $data.downloads.server)){$result.reason='unverified'}
        elseif($target -cnotmatch $script:EngineGameId -or $entry.type -notin 'release','snapshot' -or
               (Get-GameBaseline $target) -lt [version]'1.2.5'){$result.reason='format'}
        elseif($data.javaVersion.majorVersion -notin 8..99){$result.reason='java'}
        else{
            $result.major=[int]$data.javaVersion.majorVersion
            $result.available=$true
            $result.candidates=@(Get-GameProviders $target $entry.type)
        }
        return $result
    }
    $rows=@(foreach($v in $manifest.versions){
        if(!$v.id -or $v.id.Length -gt 80 -or !$v.releaseTime){continue}
        $date=([datetimeoffset]$v.releaseTime).UtcDateTime.ToString('yyyy-MM-dd',[cultureinfo]::InvariantCulture)
        @{id=[string]$v.id;date=$date;category=(Get-GameCategory $v);recommended=($v.type -eq 'release' -and $v.id -ceq $manifest.latest.release)}
    })
    return @{history=$rows;offline=$EngineCatalogState.offline}
}
function Get-GameProviders([string]$Game,[string]$Type){
    # Bound the work to the supported families. Availability still requires a provider build.
    $archive=(Get-GameBaseline $Game) -lt [version]'1.18.2'
    foreach($kind in $script:WizardCores){
        if($kind -in ($script:EngineUDP+$script:EngineProxy+@('Magma'))){continue}
        if($archive -and $kind -notin 'Vanilla','Paper'){continue}
        if($Type -ne 'release' -and $kind -notin 'Vanilla','Fabric','Quilt','Paper','Folia'){continue}
        $kind
    }
}
function Get-HistoryEngine($Request){
    # One provider per read-only lookup, so a failed provider cannot hide the others.
    $kind=[string]$Request.core
    $game=[string]$Request.version
    $contact=[string]$Request.contact
    $EngineCatalogState=@{force=($Request.force -eq $true);seen=@{};offline=$false;beta=@{}}
    if($kind -cnotin $script:WizardCores -or $kind -in ($script:EngineUDP+$script:EngineProxy+@('Magma')) -or
       $game -cnotmatch $script:EngineGameId){throw 'Проверьте версию Minecraft Java и ядро.'}
    $entry=Get-WizardVersions -Archive -Experimental|Where-Object id -CEQ $game|Select-Object -First 1
    $preview=$entry.type -cne 'release'
    if(!$entry -or ($preview -and $Request.stableOnly -eq $true) -or $kind -cnotin @(Get-GameProviders $game $entry.type)){return @{supported=$false}}
    if($game -cnotin @(Get-EngineGames $kind $contact -Experimental:$preview)){return @{supported=$false}}
    if($Request.template){
        $tpl=Get-WizardTemplates|Where-Object id -CEQ $Request.template|Select-Object -First 1
        if(!$tpl -or ($tpl.id -ne 'custom' -and $tpl.core -cne $kind) -or ($tpl.versions -and $game -cnotin $tpl.versions)){return @{supported=$false}}
        foreach($project in $tpl.projects){
            if($game -cnotin (Get-EngineMeta "https://api.modrinth.com/v2/project/$project").game_versions){return @{supported=$false}}
        }
    }
    $rows=@(Get-EngineRows $kind $game $contact |Where-Object {!$_.game -or $_.game -ceq $game})
    if(!$rows.Count){return @{supported=$false}}
    $beta=($preview -or !($rows|Where-Object {!$_.beta}|Select-Object -First 1))
    if($Request.stableOnly -eq $true -and $beta){return @{supported=$false}}
    $meta=Read-GameVersion $entry
    if(!(Test-GameServer $meta.downloads.server)){return @{supported=$false}}
    $major=Get-EngineMajor $kind (Get-GameBaseline $game) $meta.javaVersion.majorVersion
    return @{supported=$true;version=$game;core=$kind;major=$major;beta=$beta;offline=$EngineCatalogState.offline}
}
function Get-GameFeatures([string]$Game){
    $mc=Get-GameBaseline $Game
    return @{simulation=($mc -ge [version]'1.18');spectator=($mc -ge [version]'1.8');adventure=($mc -ge [version]'1.3');
        amplified=($mc -ge [version]'1.7');large_biomes=($mc -ge [version]'1.3');forceMode=($mc -ge [version]'1.3');
        opLevel=($mc -ge [version]'1.7');spawn=($mc -ge [version]'1.5');idle=($mc -ge [version]'1.7');
        hidden=($mc -ge [version]'1.18');maxView=$(if($mc -lt [version]'1.8'){15}else{32})}
}
