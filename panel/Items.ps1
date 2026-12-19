# Catalog sources are read-only. The cache contains no commands, credentials or user worlds.
function New-ItemCatalogDirectory([string]$Path) {
    $target=[IO.Directory]::CreateDirectory($Path)
    if ($target.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Недопустимая ссылка в папке каталога.'}
}
function Read-ItemDownload([string]$Address,[string]$Hash,[int]$Limit) {
    $uri=[Uri]$Address
    if ($uri.Scheme -ne 'https' -or !$uri.IsDefaultPort -or $uri.UserInfo -or
        $uri.Host -notin 'piston-meta.mojang.com','piston-data.mojang.com','launcher.mojang.com','launchermeta.mojang.com','resources.download.minecraft.net' -or
        ($Hash -notmatch '^[a-f0-9]{40}\z' -and $Address -ne 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json')) {throw 'Неверный источник данных Mojang.'}
    $h=[Net.Http.HttpClientHandler]::new()
    $h.AllowAutoRedirect=$false
    $http=[Net.Http.HttpClient]::new($h)
    try {
        $http.MaxResponseContentBufferSize=$Limit
        $http.Timeout=[timespan]::FromSeconds(100)
        $buffer=$http.GetByteArrayAsync($uri).GetAwaiter().GetResult()
        if ($Hash) {
            $sha=[Security.Cryptography.SHA1]::Create()
            try { $actual=[BitConverter]::ToString($sha.ComputeHash($buffer)).Replace('-','') } finally { $sha.Dispose() }
            if ($actual -ne $Hash) { throw 'Проверка SHA-1 по манифесту Mojang не пройдена.' }
        }
        return ,$buffer
    } finally { $http.Dispose() }
}
function Find-ItemLangHash([string]$Index) {
    if ($Index -match '"minecraft/lang/ru_ru.json"\s*:\s*\{[^{}]{0,300}?"hash"\s*:\s*"([a-f0-9]{40})"') { return $Matches[1] }
    return ''
}
function Save-ItemResource([string]$Path,[byte[]]$Buffer) {
    $tmp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.part'
    [IO.File]::WriteAllBytes($tmp,$Buffer)
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($tmp,$Path) }
}
function Get-ItemResources([string]$Ver,[string]$Target) {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $manifest=[Text.Encoding]::UTF8.GetString((Read-ItemDownload 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json' '' 6MB)) | ConvertFrom-Json
    $v=$manifest.versions | Where-Object id -ceq $Ver | Select-Object -First 1
    if (!$v) {throw 'Версия не найдена в официальном каталоге Minecraft.'}
    $info=[Text.Encoding]::UTF8.GetString((Read-ItemDownload $v.url $v.sha1 6MB)) | ConvertFrom-Json
    $index=[Text.Encoding]::UTF8.GetString((Read-ItemDownload $info.assetIndex.url $info.assetIndex.sha1 10MB))
    $hash=Find-ItemLangHash $index
    if ($hash) {Save-ItemResource "$Target\ru.json" (Read-ItemDownload "https://resources.download.minecraft.net/$($hash.Substring(0,2))/$hash" $hash 4MB)}
    Save-ItemResource "$Target\$Ver.jar" (Read-ItemDownload $info.downloads.client.url $info.downloads.client.sha1 120MB)
}
function Find-ItemResources([string]$Ver,[string]$Target) {
    $jar="$Target\$Ver.jar"
    if ([IO.File]::Exists($jar) -and [ItemIndex]::Matches($jar,$Ver)) {
        $lang=''
        if ([IO.File]::Exists("$Target\ru.json")) {$lang="$Target\ru.json"}
        return @{jar=$jar;lang=$lang}
    }
    foreach ($game in "$env:APPDATA\.minecraft","$env:APPDATA\.tlauncher\legacy\Minecraft\game","$env:APPDATA\.tlauncher\legacy\Minecraft") {
        $dir="$game\versions"
        if (![IO.Directory]::Exists($dir)) {continue}
        foreach ($d in Get-ChildItem -LiteralPath $dir -Directory -Filter "*$Ver*") {
            if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $jar=Join-Path $d.FullName ($d.Name+'.jar')
            if (![IO.File]::Exists($jar) -or ![ItemIndex]::Matches($jar,$Ver)) {continue}
            $lang=''
            $meta=[IO.Path]::ChangeExtension($jar,'json')
            if ([IO.File]::Exists($meta)) {
                $m=[IO.File]::ReadAllText($meta)
                if ($m -match '"assets"\s*:\s*"([a-z0-9._-]{1,60})"' -or $m -match '"assetIndex"\s*:\s*\{[^}]*?"id"\s*:\s*"([a-z0-9._-]{1,60})"') {
                    $index="$game\assets\indexes\$($Matches[1]).json"
                    if ([IO.File]::Exists($index)) {
                        $hash=Find-ItemLangHash ([IO.File]::ReadAllText($index))
                        if ($hash) {
                            $candidate="$game\assets\objects\$($hash.Substring(0,2))\$hash"
                            if ([IO.File]::Exists($candidate) -and (Get-FileHash -LiteralPath $candidate -Algorithm SHA1).Hash -eq $hash) { $lang=$candidate }
                        }
                    }
                }
            }
            return @{jar=$jar;lang=$lang}
        }
    }
}
function Invoke-ItemOperation($req) {
    if ($req.op -cne 'itemsCatalog') {throw 'Неизвестный запрос каталога.'}
    $ver=[string]$Version
    if ($ver -notmatch '^(?:1\.(?:1[3-9]|[2-9][0-9])|[2-9]\d\.\d{1,2})(?:\.\d{1,3})?\z') {throw 'Каталог поддерживает стабильные версии Java Edition с 1.13.'}
    if (!('ItemIndex' -as [type])) {
        Add-Type -Path "$PSScriptRoot\ItemAssets.cs" -ReferencedAssemblies System.Web.Extensions,System.Drawing,System.IO.Compression,System.IO.Compression.FileSystem
    }
    $base=Join-Path $env:LOCALAPPDATA 'CraftPanel'
    $local="$base\ItemSources\$ver"
    $icons="$base\Items"
    foreach ($path in $base,"$base\ItemSources",$local,$icons) {New-ItemCatalogDirectory $path}
    if ($req.download -eq $true -and $req.confirm -ceq $ver) { Get-ItemResources $ver $local }
    $source=Find-ItemResources $ver $local
    if (!$source) {return @{missing=$true;version=$ver}}
    $mods=@()
    if ([IO.Directory]::Exists("$Root\mods") -and $Core -notin 'Vanilla','Paper','Purpur','Spigot') {
        $mods=@(Get-ChildItem -LiteralPath "$Root\mods" -Filter '*.jar' -File | Where-Object { !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | Sort-Object Name | ForEach-Object {$_.FullName})
    }
    $parts=@('item-index-v3',$ver)
    foreach ($f in (@($source.jar,$source.lang,"$PSScriptRoot\ItemAssets.cs")+$mods)) {
        if ($f) {
            $entry=[IO.FileInfo]::new($f)
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Ссылка вместо ресурса Minecraft.'}
            $parts+=@($entry.FullName,$entry.Length,$entry.LastWriteTimeUtc.Ticks)
        }
    }
    $hash=[Security.Cryptography.SHA256]::Create()
    try { $key=[BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes(($parts -join '|')))).Replace('-','').Substring(0,22).ToLowerInvariant() } finally { $hash.Dispose() }
    $dest="$icons\$key"
    New-ItemCatalogDirectory $dest
    if (![IO.File]::Exists("$dest\index.json")) {
        if (@(Get-ChildItem -LiteralPath $dest -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count) { throw 'Проверьте папку кэша предметов.' }
        [ItemIndex]::Build($dest,$source.jar,$source.lang,[string[]]$mods)
    }
    return @{key=$key;version=$ver;russian=[bool]$source.lang;catalog=[IO.File]::ReadAllText("$dest\index.json");facts=[IO.File]::ReadAllText("$PSScriptRoot\ItemFacts.json")}
}
