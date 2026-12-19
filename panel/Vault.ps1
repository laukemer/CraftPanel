# Storage decisions live outside the server. Imported archives cannot install scheduled tasks.
function Get-PolicyPath {
    $id=[string]$Server.id
    if($id -cnotmatch '^[a-f0-9]{32}$'){throw 'Неизвестный сервер.'}
    return "$ServiceHome\policy-$id.json"
}
function Get-PanelPolicy {
    $text=Read-MetaText (Get-PolicyPath)
    if($text){return ($text | ConvertFrom-Json)}
    return [pscustomobject]@{folder='';compression='Fastest';protect=$true;keep=7;backupAt='';startAt='';commandAt='';command='';restart=$false;local=$true}
}
function Save-PanelPolicy($p){
    Save-McText (Get-PolicyPath) ($p|ConvertTo-Json -Compress)
}
function Get-VaultFolder($p){
    if(!$p.folder){return "$Root\backups"}
    $base=Assert-PlainPath $p.folder
    if($base -eq $Root -or $base.StartsWith("$Root\",[StringComparison]::OrdinalIgnoreCase)){throw 'Выберите папку вне сервера.'}
    $dest=Join-Path $base ('CraftPanel-'+$Server.id)
    if([IO.Directory]::Exists($dest)){$null=Assert-PlainPath $dest}
    return $dest
}
function Expand-VaultZip($source,$out){
    if([IO.Directory]::Exists($out) -and [IO.Directory]::GetFileSystemEntries($out).Count){throw 'Нужна новая пустая папка.'}
    $pin=[IO.File]::Open($source,'Open','Read','Read')
    try{
        $space=Test-McArchive $source $null
        if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($out)).AvailableFreeSpace -lt ($space+1GB)){throw 'Недостаточно места для распаковки.'}
        $null=[IO.Directory]::CreateDirectory($out)
        $null=Assert-PlainPath $out
        $zip=[IO.Compression.ZipFile]::OpenRead($source)
        try{
            $buf=[byte[]]::new(131072)
            foreach($e in $zip.Entries){
                $dest=[IO.Path]::GetFullPath([IO.Path]::Combine($out,$e.FullName))
                if(!$dest.StartsWith("$out\",[StringComparison]::OrdinalIgnoreCase)){throw 'Неверный путь ZIP.'}
                if(!$e.Name){continue}
                $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                $file=[IO.File]::Open($dest,'CreateNew','Write','None')
                try{
                    $src=$e.Open()
                    try{
                        $left=$e.Length
                        while(($n=$src.Read($buf,0,$buf.Length)) -gt 0){
                            $left-=$n
                            if($left -lt 0){throw 'Данные превышают размер в ZIP.'}
                            $file.Write($buf,0,$n)
                        }
                        if($left){throw 'Архив повреждён.'}
                    }finally{$src.Dispose()}
                }finally{$file.Dispose()}
            }
        }finally{$zip.Dispose()}
    }finally{$pin.Dispose()}
}
function Test-VaultPayload([string]$path){
    if(!('ArchiveIntegrity' -as [type])){Add-Type -Path "$PSScriptRoot\ArchiveIntegrity.cs"}
    $entryType=[IO.Compression.ZipArchiveEntry]
    $crc=$entryType.GetProperty('Crc32')
    if(!$crc){$crc=$entryType.GetField('_crc32',[Reflection.BindingFlags]'NonPublic,Instance')}
    if(!$crc){throw 'Эта версия .NET не поддерживает проверку CRC32 ZIP.'}
    $buf=[byte[]]::new(131072)
    $zip=[IO.Compression.ZipFile]::OpenRead($path)
    try{
        foreach($e in $zip.Entries){
            $stream=$e.Open()
            try{[ArchiveIntegrity]::Check($stream,$e.Length,$crc.GetValue($e),$buf)}
            catch{throw "Не удалось проверить CRC32 файла $($e.FullName). Архив повреждён."}
            finally{$stream.Dispose()}
        }
    }finally{$zip.Dispose()}
}
function Test-VaultFile([string]$path,[bool]$needHash=$true){
    if($path -notmatch '^[A-Za-z]:\\[^:]+\.zip$' -or [IO.Path]::GetFullPath($path) -ne $path -or ![IO.File]::Exists($path) -or ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)){throw 'Выберите локальный ZIP.'}
    $sum=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    $expected=(Read-MetaText "$path.sha256" 256).Trim()
    if(($needHash -or $expected) -and $expected -ne $sum){throw 'SHA-256 архива не совпадает.'}
    $null=Test-McArchive $path $null
    if(!$needHash){Test-VaultPayload $path}
    return $sum
}
function Get-SelectedArchive([string]$name){
    $item=Get-McBackup |Where-Object Name -ceq $name|Select-Object -First 1
    if(!$item){throw 'Архив не найден. Обновите список.'}
    return $item
}
function Remove-VaultFiles($item){
    Add-Type -AssemblyName Microsoft.VisualBasic
    if ($item.DirectoryName -ne $BackupRoot -or $item.Name -notlike 'MC264-*.zip'){throw 'Неверная папка.'}
    foreach($suffix in '','.sha256'){
        $path=$item.FullName+$suffix
        if(![IO.File]::Exists($path)){continue}
        if([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint){throw 'Проверьте ссылку.'}
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($path,'OnlyErrorDialogs','SendToRecycleBin','ThrowException')
    }
}
function Send-SaveCommand([string]$command,[string]$pattern,$session){
    $path="$Root\logs\console.log"
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Нет журнала для контроля сохранения. Остановите сервер.'}
    $stream=[IO.File]::Open($path,'Open','Read','ReadWrite')
    try{
        $null=$stream.Seek(0,[IO.SeekOrigin]::End)
        if((Get-McSession).Id -ne $session.Id){throw 'Сеанс изменился.'}
        $null=Send-McRequest "console $command"
        $reader=[IO.StreamReader]::new($stream,$Utf)
        try{
            for($i=0;$i -lt 180;$i++){
                while($null -ne ($line=$reader.ReadLine())){
                    if($line -match '^\[\d{2}:\d{2}:\d{2}\] (?:\[Server thread/INFO\]|\[INFO\]): (?:System chat: )?(.+)$' -and
                       $Matches[1] -match ('^(?:'+$pattern+')[.!]?$')){return}
                }
                Start-Sleep -Milliseconds 250
            }
        }finally{$reader.Dispose()}
    }finally{$stream.Dispose()}
    throw "Сервер не подтвердил $command. Повторите после остановки."
}
function New-PanelArchive($request){
    $s=Get-McSession
    if(!$s){
        $l=Enter-McLock
        try{return New-McBackup 6>$null}finally{$l.Dispose()}
    }
    if(!$s.Ready -or !$request.session -or $request.session -cne $s.Id -or $Core -in 'Bedrock','PocketMine-MP','PowerNukkitX','Velocity','BungeeCord','Waterfall'){throw 'Остановите сервер или проверьте сеанс.'}
    try{
        Send-SaveCommand 'save-off' '(?i)Automatic saving is now disabled|Saving is already turned off|Automatic saving is already disabled' $s
        Send-SaveCommand 'save-all flush' '(?i)Saved the game|Saved the world' $s
        $file=New-McBackup -LiveSession $s.Id 6>$null
        return $file
    }finally{
        if((Get-McSession).Id -eq $s.Id){
            try{Send-SaveCommand 'save-on' '(?i)Automatic saving is now enabled|Saving is already turned on|Automatic saving is already enabled' $s}
            catch{throw 'Не удалось подтвердить автосохранение. Сразу выполните save-on в консоли и проверьте ответ.'}
        }
    }
}
function Invoke-Vault($r){
    $policy=Get-PanelPolicy
    $BackupRoot=Get-VaultFolder $policy
    $VaultCompression=$policy.compression
    $ScheduledCopy=($r.op -ceq 'scheduledBackup')
    $lock=Get-PolicyPath
    $handle=[IO.File]::Open("$lock.busy",'OpenOrCreate','ReadWrite','None')
    try{
        if ($r.op -in 'backup','scheduledBackup'){
            $created=New-PanelArchive $r
            if($ScheduledCopy -and $policy.keep -gt 0){
                $old=@(Get-McBackup |Where-Object Name -Match '^MC264-auto-\d{8}-\d{6}-\d{3}\.zip$'|Select-Object -Skip $policy.keep)
                foreach($f in $old){if($f.FullName -ne $created){Remove-VaultFiles $f}}
            }
            return "Проверено и сохранено в $created"
        }
        if($r.op -eq 'vaultSettings'){
            if($r.compression -notin 'Fastest','Optimal','NoCompression' -or [int]$r.keep -notin 1..100 -or $r.protect -isnot [bool]){throw 'Проверьте параметры хранения.'}
            if($r.folder -ne $null){$policy.folder=[string]$r.folder}
            $policy.compression=$r.compression;$policy.protect=$r.protect;$policy.keep=[int]$r.keep
            $dest=Get-VaultFolder $policy
            $null=[IO.Directory]::CreateDirectory($dest)
            Save-PanelPolicy $policy
            return 'Настройки хранения сохранены. Уже созданные копии остались на своих местах.'
        }
        if($r.op -eq 'vaultImport'){
            $sum=Test-VaultFile $r.zipPath $false
            $null=[IO.Directory]::CreateDirectory($BackupRoot)
            $dest=Join-Path $BackupRoot ('MC264-import-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.zip')
            [IO.File]::Copy($r.zipPath,$dest,$false)
            if((Get-FileHash -LiteralPath $dest).Hash -ne $sum){throw 'Копия изменилась в ходе импорта.'}
            Save-McText "$dest.sha256" $sum
            return 'Архив импортирован. SHA-256 сохранён.'
        }
        if($r.op -eq 'vaultDelete'){
            if($r.confirm -cne 'DELETE' -or !@($r.names).Count){throw 'Подтвердите удаление.'}
            $chosen=@(foreach($name in $r.names){Get-SelectedArchive $name})
            foreach($f in $chosen){Remove-VaultFiles $f}
            return "В корзине архивов — $($chosen.Count)."
        }
        $file=Get-SelectedArchive $r.name
        $path=$file.FullName
        switch ($r.op){
            'vaultRename' {
                $label=([string]$r.label).Trim()
                if($label -notmatch '^[\p{L}\d _.-]{1,75}$' -or $label -match '^auto-|[. ]$'){throw 'Укажите новое имя без спецсимволов и префикса auto-.'}
                $dest=Join-Path $BackupRoot "MC264-$label.zip"
                if(Test-Path -LiteralPath "$dest.sha256"){throw 'Имя занято.'}
                [IO.File]::Move($path,$dest)
                try{if([IO.File]::Exists("$path.sha256")){[IO.File]::Move("$path.sha256","$dest.sha256")}}catch{[IO.File]::Move($dest,$path);throw}
                return 'Имя изменено. Копия защищена от автоочистки.'
            }
            'vaultExport' {
                $sum=Test-VaultFile $path
                $folder=Assert-PlainPath $r.exportPath
                $out=Join-Path $folder $file.Name
                if(Test-Path -LiteralPath "$out.sha256"){throw 'Файл SHA-256 уже существует.'}
                [IO.File]::Copy($path,$out,$false)
                if((Get-FileHash -LiteralPath $out).Hash -ne $sum){throw 'Ошибка экспорта.'}
                Save-McText "$out.sha256" $sum
                return "Архив и SHA-256 экспортированы в $folder"
            }
            'verify' {$null=Test-VaultFile $path;return 'SHA-256 и структура архива проверены.'}
            'restore' {
                if($r.confirm -cne $file.Name){throw 'Подтвердите выбранную копию.'}
                $guard=Enter-McLock
                try{
                    $null=Test-VaultFile $path
                    if($policy.protect){$null=New-McBackup 6>$null}
                    $target=Restore-McBackup $file 6>$null
                    return "Восстановлено в $target. Для подключения выберите эту папку в библиотеке. Исходный сервер сохранён."
                }finally{$guard.Dispose()}
            }
        }
        throw 'Неизвестная операция с архивом.'
    }finally{$handle.Dispose()}
}
