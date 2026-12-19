function Get-WorkspaceFile([string]$relative){
    if(!$relative){return $Root}
    if($relative.Length -gt 180 -or $relative -match '(^|/)\.|[. ](/|$)|[\\:<>"|?*\x00-\x1f]|//|^/|/$|(^|/)(?:state|backups|logs|libraries|runtime|cache|restored-[^/]+|tools|crash-reports|usercache\.json|ops\.json|whitelist\.json|banned-.+json)(/|$)|password|secret|token|apikey|private|credentials|forwarding|authme|playit|floodgate|\.env'){throw 'Закрытый или служебный путь.'}
    $current=$Root
    foreach($part in $relative.Split('/')){
        $current=[IO.Path]::Combine($current,$part)
        if([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint){throw 'Переход по ссылке запрещён.'}
    }
    if(![IO.Path]::GetFullPath($current).StartsWith("$Root\",[StringComparison]::OrdinalIgnoreCase)){throw 'Выход за границы сервера.'}
    return $current
}
function Test-ConfigText($text){
    if($text -match '(?i)[\x00]|(?m)^\s*["'']?[^=\r\n:]{0,80}(secret|passw|private|api[_-]?key|token|authorization|webhook|forwarding|rcon|connection[-_]?string)|(?i)BEGIN .+ KEY|://[^/\s]+:[^/\s]+@'){throw 'Файл может содержать данные доступа. Откройте его локально.'}
}
function Import-PanelWorld($r){
    $source=Assert-PlainPath $r.worldPath
    $label=[string]$r.label
    if($Server.legacy -or $Core -in 'Bedrock','PocketMine-MP','PowerNukkitX','BungeeCord','Velocity','Waterfall'){throw 'Импорт доступен для самостоятельного сервера Java.'}
    if(!(Test-WorldName $label) -or $label.StartsWith('.') -or ![IO.File]::Exists("$source\level.dat") -or $source -eq $Root -or $Root.StartsWith("$source\",[StringComparison]::OrdinalIgnoreCase)){throw 'Выберите папку с level.dat и введите уникальное название.'}
    $dest=Join-Path $Root $label
    if(Test-Path -LiteralPath $dest){throw 'Такая папка уже есть.'}
    $lockPath="$source\session.lock"
    if([IO.File]::Exists($lockPath) -and ([IO.File]::GetAttributes($lockPath) -band [IO.FileAttributes]::ReparsePoint)){throw 'Ссылка вместо блокировки мира.'}
    $pin=$null
    try{
    if([IO.File]::Exists($lockPath)){
        try{$pin=[IO.File]::Open($lockPath,'Open','Read','None')}catch{throw 'Закройте исходный мир в игре и остановите его сервер.'}
    }
    $files=@(Get-McArchiveFile $source)
    if($files|Where-Object {$_.Extension -in '.jar','.exe','.bat','.cmd','.ps1','.dll','.vbs','.lnk','.url','.scr','.msi','.sh'}){throw 'В папке мира найден исполняемый файл.'}
    $temp=Join-Path $State ('new-world-'+[guid]::NewGuid().ToString('N'))
    if(($files|Measure-Object -Sum Length).Sum+1GB -gt (Get-McFree)){throw 'Недостаточно места.'}
    $null=[IO.Directory]::CreateDirectory($temp)
    foreach($f in $files){
        $p=Join-Path $temp $f.FullName.Substring($source.Length+1)
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p))
        Assert-McArchiveSource $f.FullName $source
        [IO.File]::Copy($f.FullName,$p,$false)
        $copyHash=(Get-FileHash -LiteralPath $p).Hash
        Assert-McArchiveSource $f.FullName $source
        if($copyHash -ne (Get-FileHash -LiteralPath $f.FullName).Hash){throw 'Мир менялся во время копирования.'}
    }
    if(!$pin -and [IO.File]::Exists($lockPath)){throw 'Исходный мир открыт. Импорт остановлен.'}
    [IO.Directory]::Move($temp,$dest)
    }finally{if($pin){$pin.Dispose()}}
    return 'Мир импортирован. Нажмите «Выбрать», чтобы активировать его.'
}
function Invoke-FileOperation($r){
    if($r.op -eq 'worldImport'){
        $g=Enter-McLock
        try{return Import-PanelWorld $r}finally{$g.Dispose()}
    }
    $rel=[string]$r.relative
    $path=Get-WorkspaceFile $rel
    if($r.op -eq 'fileList'){
        if(![IO.Directory]::Exists($path)){throw 'Папка не найдена.'}
        $listed=0
        $limited=$false
        $rows=@(foreach($child in (Get-ChildItem -LiteralPath $path |Sort-Object @{Expression='PSIsContainer';Descending=$true},Name)){
            try{$null=Get-WorkspaceFile ($child.FullName.Substring($Root.Length+1).Replace('\','/'))}catch{continue}
            if($listed -ge 500){$limited=$true;break}
            $listed++
            @{name=$child.Name;folder=$child.PSIsContainer;size=$child.Length;editable=(!$child.PSIsContainer -and $child.Length -le 96KB -and $child.Extension -in '.json','.yml','.yaml','.conf','.toml','.cfg','.properties','.json5','.txt' -and $child.Name -notin 'server.properties','eula.txt','user_jvm_args.txt','fabric-server-launcher.properties')}
        })
        return @{rows=$rows;limited=$limited}
    }
    if($rel -notmatch '\.(json|ya?ml|conf|toml|cfg|properties|json5|txt)$' -or [IO.Path]::GetFileName($rel) -in 'server.properties','eula.txt','user_jvm_args.txt','fabric-server-launcher.properties'){throw 'Этот файл редактируется отдельно.'}
    $handle=$null
    if($r.op -eq 'fileSave'){$handle=Enter-McLock}
    try{
        $data=Read-MetaText $path 96KB
        Test-ConfigText $data
        $digest=(Get-FileHash -LiteralPath $path).Hash
        if($r.op -eq 'fileRead'){return @{text=$data;hash=$digest}}
        if($r.op -ne 'fileSave' -or $r.hash -cne $digest){throw 'Файл был изменён. Обновите редактор.'}
        $value=[string]$r.text
        if($Utf.GetByteCount($value) -gt 96KB){throw 'Максимальный размер файла — 96 КБ.'}
        Test-ConfigText $value
        if($rel -like '*.json'){$null=ConvertFrom-Json -InputObject $value -ErrorAction Stop;if(!$value.Trim()){throw 'Пустой JSON.'}}
        $name="config-$(Get-Date -Format yyyyMMdd-HHmmss-fff)-"+[IO.Path]::GetFileName($path)
        [IO.File]::Copy($path,"$Root\backups\$name",$false)
        Save-McText $path $value
        return "Сохранено. Предыдущий файл — backups\$name"
    }finally{if($handle){$handle.Dispose()}}
}
