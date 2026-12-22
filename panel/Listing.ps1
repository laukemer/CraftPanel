# The remote listing (server.properties and server-icon.png) and the local
# client label are deliberately independent. No path is supplied by the UI.
function Convert-ListingPng([byte[]]$bytes) {
    if($bytes.Length -lt 45 -or $bytes.Length -gt 65536 -or
       [BitConverter]::ToString($bytes,0,24) -cne '89-50-4E-47-0D-0A-1A-0A-00-00-00-0D-49-48-44-52-00-00-00-40-00-00-00-40'){
        throw 'Для значка нужен PNG 64 × 64.'
    }
    Add-Type -AssemblyName System.Drawing
    $src=[IO.MemoryStream]::new($bytes,$false)
    $out=[IO.MemoryStream]::new()
    $image=$null;$bitmap=$null
    try {
        $image=[Drawing.Image]::FromStream($src,$false,$true)
        if($image.Width -ne 64 -or $image.Height -ne 64 -or $image.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid){throw 'PNG'}
        # Flatten to one bitmap so untrusted metadata is never served to players.
        $bitmap=[Drawing.Bitmap]::new($image,64,64)
        $bitmap.Save($out,[Drawing.Imaging.ImageFormat]::Png)
        return ,$out.ToArray()
    } catch {throw 'Не удалось прочитать PNG. Выберите другое изображение.'}
    finally {
        if($bitmap){$bitmap.Dispose()}
        if($image){$image.Dispose()}
        $src.Dispose();$out.Dispose()
    }
}
function Get-ListingInfo {
    $path="$Root\server-icon.png"
    $props=Read-MetaText "$Root\server.properties"
    $icon='';$invalid=$false;$hash='-'
    $exists=[IO.File]::Exists($path)
    if([IO.Directory]::Exists($path)){throw 'Вместо server-icon.png найдена папка.'}
    if($exists){
        $file=[IO.FileInfo]::new($path)
        if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Ссылка вместо server-icon.png.'}
        if($file.Length -gt 10MB){throw 'Файл server-icon.png превышает 10 МБ. Проверьте его в папке сервера.'}
        $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if($file.Length -gt 65536){$invalid=$true}
        else {
            try { $icon='data:image/png;base64,'+[Convert]::ToBase64String((Convert-ListingPng ([IO.File]::ReadAllBytes($path)))) }
            catch { $invalid=$true }
        }
    }
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $proof=[Convert]::ToBase64String($sha.ComputeHash($Utf.GetBytes("$($Server.id)|$Version|$Core|$hash|$props"))) }
    finally { $sha.Dispose() }
    $motd=[string](Get-PanelProperties).motd
    return @{proof=$proof;icon=$icon;hasIcon=$exists;invalid=$invalid;motd=$motd;enabled=$UseStatus;canIcon=((Get-GameBaseline $Version) -ge [version]'1.7')}
}
function Save-Listing($req) {
    if($req.confirm -isnot [string] -or $req.confirm -cne 'LISTING' -or $req.motd -isnot [string] -or $req.proof -isnot [string]){throw 'Подтвердите изменения списка серверов.'}
    Test-PanelValue 'motd' $req.motd
    $changeIcon=$null -ne $req.icon
    if($changeIcon -and $req.icon -isnot [string]){throw 'Недопустимый значок.'}
    $bytes=$null
    if($changeIcon -and $req.icon.Length){
        if($req.icon.Length -gt 90000 -or !$req.icon.StartsWith('data:image/png;base64,',[StringComparison]::Ordinal)){throw 'Выберите изображение PNG 64 × 64.'}
        try {$raw=[Convert]::FromBase64String($req.icon.Substring(22))} catch {throw 'Некорректное изображение.'}
        $bytes=Convert-ListingPng $raw
    }
    $guard=Enter-McLock
    try {
        if([IO.File]::Exists("$State\update.pending")){throw 'Сначала завершите обслуживание.'}
        $info=Get-ListingInfo
        if($info.proof -cne $req.proof){throw 'Настройки изменились. Обновите страницу и повторите.'}
        if($changeIcon -and !$info.canIcon){throw 'Для значка нужен Minecraft Java 1.7 или новее.'}
        $file="$Root\server-icon.png"
        $stamp=[guid]::NewGuid().ToString('N')
        $backup="$Root\backups\server-icon-$stamp.png"
        $tmp="$Root\.$stamp.png"
        $switched=$false
        try {
            if($bytes){
                $stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
                try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
                if($info.hasIcon){ [IO.File]::Replace($tmp,$file,$backup) }
                else { [IO.File]::Move($tmp,$file) }
                $switched=$true
            }elseif($changeIcon -and $info.hasIcon){
                [IO.File]::Move($file,$backup)
                $switched=$true
            }
            if($req.motd -cne $info.motd){
                $null=Save-PanelOptionsLocked @{op='settings';values=[pscustomobject]@{motd=$req.motd};before=@{motd=$info.motd}}
            }
        } catch {
            if($switched){
                if(!$info.hasIcon){[IO.File]::Delete($file)}
                elseif($bytes){[IO.File]::Replace($backup,$file,[System.Management.Automation.Language.NullString]::Value)}
                else{[IO.File]::Move($backup,$file)}
            }
            throw
        } finally { if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)} }
        return 'Оформление сохранено. Запустите сервер и обновите список в Minecraft.'
    } finally { $guard.Dispose() }
}
function Invoke-ListingOperation($req){
    if($Core -in 'Bedrock','PocketMine-MP','PowerNukkitX','Velocity','BungeeCord','Waterfall'){throw 'Нужен сервер Minecraft Java Edition.'}
    switch -Exact ($req.op){
        'listingInfo' { return Get-ListingInfo }
        'listingSave' { return Save-Listing $req }
        'localTitleInfo' {
            $type=[Reflection.Assembly]::LoadFrom("$PSScriptRoot\CraftPanel.exe").GetType('CraftLocalTitle',$true)
            return ($type::Read([string]$req.profile)|ConvertFrom-Json)
        }
        'localTitleSave' {
            if($req.confirm -isnot [string] -or $req.confirm -cne 'LOCAL_TITLE' -or $req.index -isnot [int] -or $req.name -isnot [string] -or $req.proof -isnot [string]){throw 'Подтвердите выбор записи Minecraft.'}
            $type=[Reflection.Assembly]::LoadFrom("$PSScriptRoot\CraftPanel.exe").GetType('CraftLocalTitle',$true)
            $null=$type::Rename([string]$req.profile,$req.index,$req.proof,$req.name)
            return 'Название изменено в Minecraft на этом компьютере.'
        }
    }
    throw 'Неизвестная операция оформления.'
}
