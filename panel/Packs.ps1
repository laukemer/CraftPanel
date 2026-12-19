. "$PSScriptRoot\Content.ps1"
. "$PSScriptRoot\PackCatalog.ps1"
. "$PSScriptRoot\PackFiles.ps1"

function Read-PanelPack {
    $text=Read-MetaText (Get-ContentPath '.craftpanel-content/pack.json') 1MB
    if($text){return ($text|ConvertFrom-Json)}
}
function Get-PackMeta([string]$sid){
    $installed=$null
    if($sid) {
        $entry=Get-Registered $sid
        if(!$entry.legacy -and $script:PackCores[$entry.core] -and [IO.Directory]::Exists($entry.path)){
            $cp=New-ContentContext (Assert-PlainPath $entry.path) $entry.version $entry.core
            $record=Read-PanelPack
            if($record){
                $installed=@{}
                foreach($field in 'source','project','versionId','title','label','version','core','build','skipped'){$installed[$field]=$record.$field}
            }
        }
    }
    return @{installed=$installed;curse=[bool]$env:CURSEFORGE_API_KEY}
}
function Test-ExistingPack($prior,$description) {
    $p=$description.pack
    if(!$prior -or $prior.source -cne $p.source -or $prior.project -cne $p.project){throw 'Эту сборку следует устанавливать на новый сервер.'}
    if($prior.digest -eq $p.digest){throw 'Эта версия сборки уже установлена.'}
    if(!$prior.files.Count -or $prior.files.Count -ne $cp.inventory.Count){throw 'Содержимое mods изменилось. Для сохранения дополнительных модов используйте отдельную установку.'}
    foreach($item in $prior.files){
        if($item.file -notmatch '^mods/[^\\/]+\.jar$' -or !$cp.inventory[$item.file] -or $item.hash -notmatch '^[a-f0-9]{64}$' -or
            $cp.metadata[$item.file].hash -ne $item.hash -or $cp.old.ContainsKey($item.file)){throw 'Папка mods не совпадает с исходной сборкой.'}
        Add-ContentRemoval $item.file
    }
    foreach($entry in $prior.configs){
        if($entry.file -like 'config/*' -and $entry.hash -match '^[a-f0-9]{64}$'){$cp.priorConfigs[$entry.file]=$entry.hash}
    }
    Add-ContentRemoval '.craftpanel-content/pack.json'
    $cp.inventory.Clear();$cp.ids.Clear();$cp.installed.Clear()
}
function Install-PackContent($zip,$description,$release,$destination,[bool]$update) {
    if($update){
        $engine=Read-MetaText "$destination\.craftpanel\engine.json"|ConvertFrom-Json
        $game=$Version;$loader=$Core;$build=$engine.build
        if(!$build -or $engine.custom -or $engine.game -ne $game -or $engine.core -ne $loader){throw 'Не удалось подтвердить установленное ядро.'}
    }else{
        $game=$request.version;$loader=$request.core;$build=$request.build
    }
    if(!$script:PackCores[$loader] -or $game -notmatch $script:PackGames -or ($description.core -and ($description.core -ne $loader -or $description.version -ne $game -or $description.pickedBuild -ne $build))){
        throw "Версия игры или загрузчика не подходит. Требуется $($description.core) $($description.pickedBuild) для Minecraft $($description.version)."
    }
    $cp=New-ContentContext $destination $game $loader
    $cp.priorConfigs=@{}
    $cp.pack=$true;$cp.packName=$description.name
    Read-ContentInventory
    if($update) {
        Test-ExistingPack (Read-PanelPack) $description
        $policy=Get-PanelPolicy
        $BackupRoot=Get-VaultFolder $policy
        $VaultCompression=$policy.compression
        $backup=New-McBackup 6>$null
        if(!$backup){throw 'Не удалось создать копию. Сборка не изменена.'}
    }elseif($cp.inventory.Count -or (Read-PanelPack)){throw 'Нужен новый сервер с пустой папкой mods.'}
    Start-ContentBatch
    try {
        $format=$description.format
        if($release.server){
            $serverFile=$release.server
            if($serverFile.bytes -le 0 -or $serverFile.bytes -gt 3GB){throw 'Серверный ZIP должен быть не больше 3 ГБ.'}
            $archive=New-ContentScratch
            Get-ContentHttp $serverFile.url $archive -ServerArchive
            if([IO.FileInfo]::new($archive).Length -ne $serverFile.bytes -or (Get-ContentHash $archive $serverFile.hash) -ne $serverFile.hash){throw 'Не совпадает размер или SHA-1 серверного ZIP.'}
            $serverZip=[IO.Compression.ZipFile]::OpenRead($archive)
            try{
                Test-PackArchive $serverZip
                Add-PackOverrides $serverZip 'zip' $true
            }finally{$serverZip.Dispose()}
        }else{
            if($format -eq 'mrpack'){Add-MrPackMods $zip}
            if($format -eq 'curse'){Add-CursePackMods $zip}
            Add-PackOverrides $zip $format $false
        }
        $files=@(foreach($name in $cp.new.Keys){if($name -like 'mods/*.jar'){@{file=$name;hash=$cp.new[$name].hash}}})
        if(!$files.Count){throw 'В архиве отсутствуют подходящие серверные моды. Клиентские дополнения исключены.'}
        $configs=@(foreach($name in $cp.new.Keys){if($name -like 'config/*'){@{file=$name;hash=$cp.new[$name].hash}}})
        $p=$description.pack
        $metadata=@{source=$p.source;project=$p.project;versionId=$p.versionId;digest=$p.digest;title=$description.name;label=$description.label
          core=$loader;version=$game;build=$build;files=$files;configs=$configs;skipped=$cp.skipped}
        $path=New-ContentScratch
        [IO.File]::WriteAllText($path,(ConvertTo-Json -InputObject $metadata -Depth 6 -Compress))
        Add-ContentWrite '.craftpanel-content/pack.json' $path $null
        if(!$update){Set-WizardProgress 'Сохранение модов и конфигурации' 90}
        Complete-ContentBatch
        $message="Установлено модов — $($files.Count). Пропущено файлов — $($cp.skipped)."
        if($update){$message+=" Ваши изменения в настройках сохранены. Копия — $([IO.Path]::GetFileName($backup))."}
        return $message
    }finally{Clear-ContentScratch}
}
function Invoke-PackSelection($request,[string]$destination='', [bool]$update=$false) {
    $p=$request.pack
    $release=$null
    if($destination -and !$update){Set-WizardProgress 'Получение и проверка манифеста сборки' 73}
    $cp=New-ContentContext $ServiceHome '1' 'Fabric'
    $cp.home='PackCache'
    $cp.temp=[Collections.Generic.List[string]]::new()
    $null=Get-ContentPath 'PackCache/manifest' -Parent
    try {
        if($p.source -ceq 'local') {
            $path=[string]$request.packPath
            if($path -cne [string]$p.path -or $path -notmatch '^[a-z]:\\[^:]+\.(mrpack|zip)$' -or [IO.Path]::GetFullPath($path) -cne $path){throw 'Выберите файл сборки через Проводник.'}
            $info=[IO.FileInfo]::new($path)
            if(!$info.Exists -or $info.Length -gt 3GB -or ($info.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Проверьте доступность и размер файла сборки.'}
            $dir=$info.Directory
            while($dir){if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Ссылка в пути сборки.'};$dir=$dir.Parent}
            $title=$info.Name
            $selection=@{source='local';path=$path;project='';versionId=''}
        }else{
            $release=Get-PackRelease $p
            $path=Save-ContentDownload $release
            $title=$release.name
            $selection=@{source=$release.source;project=$release.id;versionId=$release.rel}
        }
        $lock=[IO.File]::Open($path,'Open','Read','Read')
        try {
            $selection.digest=(Get-ContentDigest $path SHA256).Hash
            if($release.server){$selection.digest+='-'+$release.server.hash}
            if($destination -and $selection.digest -cne [string]$p.digest){throw 'Сборка изменилась после проверки. Выберите её ещё раз.'}
            $zip=[IO.Compression.ZipFile]::OpenRead($path)
            try{
                $description=Get-PackDescriptor $zip $release $title
                $description.pack=$selection
                if(!$destination){return $description}
                return Install-PackContent $zip $description $release $destination $update
            }finally{$zip.Dispose()}
        }finally{$lock.Dispose()}
    }finally{Clear-ContentScratch}
}
function Install-PanelPack($stage,$request){
    if($request.jarPath -or $request.theme -or $request.template -cne 'custom'){throw 'Не совмещайте модпак с другим шаблоном или собственным ядром.'}
    return Invoke-PackSelection $request $stage
}
function Invoke-PackOperation($request){
    switch($request.op){
        'packMeta'{return Get-PackMeta $request.sid}
        'packInspect'{return Invoke-PackSelection $request}
        'packSearch'{return Get-PackListing $request}
        'packVersions'{return Get-PackListing $request}
        'packUpdate'{
            if($request.confirm -cne 'UPDATE' -or $Server.legacy -or !$script:PackCores[$Core]){throw 'Подтвердите обновление сборки на управляемом сервере.'}
            $guard=Enter-McLock
            try{return Invoke-PackSelection $request $Root $true}finally{$guard.Dispose()}
        }
        default{throw 'Неизвестная операция сборки.'}
    }
}
