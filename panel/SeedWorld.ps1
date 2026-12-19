# Windows PowerShell 5.1. The selected engine generates a fresh world at its next start.
# Only server.properties and complete top-level world directories participate in the switch.
function Get-SeedWorldState($folder) {
    $metadata=[Text.StringBuilder]::new()
    $pending=[Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($folder)
    while($pending.Count){
        $dir=$pending.Pop()
        foreach($item in $dir.EnumerateFileSystemInfos()){
            if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'В папке мира обнаружена ссылка.'}
            if($item -is [IO.DirectoryInfo]){$pending.Push($item);continue}
            if($item.Name -eq 'session.lock'){
                try{[IO.File]::Open($item.FullName,'Open','Read','None').Dispose()}
                catch{throw 'Мир занят. Остановите его сервер и закройте игру.'}
            }
            $null=$metadata.AppendLine("$($item.FullName)|$($item.Length)|$($item.LastWriteTimeUtc.Ticks)")
        }
    }
    $dat=Join-Path $folder.FullName 'level.dat'
    if([IO.File]::Exists($dat)){$null=$metadata.AppendLine((Get-FileHash -LiteralPath $dat).Hash)}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [Convert]::ToBase64String($sha.ComputeHash($Utf.GetBytes($metadata.ToString())))}
    finally{$sha.Dispose()}
}

function Get-SeedPlan($r) {
    if($Core -notin 'Vanilla','Paper','Purpur','Spigot','Bukkit','CraftBukkit','Pufferfish','Folia','Leaves','Fabric','Forge','NeoForge','Quilt','Sponge','Mohist','Arclight','Magma','Banner'){
        throw 'Смена сида доступна только на игровом сервере Java.'
    }
    if($r.mode -isnot [string] -or $r.mode -cnotin 'new','replace'){throw 'Выберите новый мир или замену текущего.'}
    if($r.seed -isnot [string] -or $r.seed.Length -gt 128 -or $r.seed -match '[\x00-\x1f\x7f]' -or !$r.seed.Trim()){
        throw 'Введите число или текст сида до 128 символов без переносов строк.'
    }
    $seed=$r.seed.Trim()
    $number=0L
    if($seed -match '^[+-]?[0-9]+$' -and ![long]::TryParse($seed,[ref]$number)){
        throw 'Числовой сид должен быть в диапазоне от -9223372036854775808 до 9223372036854775807.'
    }
    $entry=Get-Registered $Server.id
    if($entry.id -cne $Server.id -or $entry.path -cne $Root -or $entry.legacy -ne $Server.legacy -or $entry.core -cne $Core -or $entry.version -cne $Version){
        throw 'Сервер изменился. Обновите страницу.'
    }
    $null=Assert-PlainPath $Root
    if((Test-Path -LiteralPath "$State\update.pending") -or (Get-McSession)){throw 'Сначала остановите сервер и завершите обслуживание.'}
    $raw=Read-MetaText "$Root\server.properties"
    if(!$raw -or $raw -match '\r(?!\n)' -or !$raw.Equals($properties,[StringComparison]::Ordinal)){throw 'Проверьте server.properties и повторите выбор мира.'}
    # Reject alternate separators, escapes in keys, continuations and duplicates.
    # Otherwise the Java properties reader could resolve a different world than the UI.
    $seen=@{}
    foreach($line in $raw -split '\r?\n'){
        if($line -match '^\s*([#!]|$)'){continue}
        if($line -cnotmatch '^([a-zA-Z0-9._-]+)=[^\r\n]*\z' -or $line -match '(?<!\\)(?:\\\\)*\\\z'){
            throw 'В server.properties ожидаются строки вида параметр=значение без продолжений.'
        }
        $key=$Matches[1]
        if($key -in 'level-name','level-type','level-seed','generate-structures','generator-settings','server-port' -and $key -cne $key.ToLowerInvariant()){
            throw "В server.properties запишите $key строчными буквами."
        }
        if($seen[$key]){throw "В server.properties параметр $key встречается дважды."}
        $seen[$key]=$true
    }
    $current=Get-LevelName $raw
    if($current -cne $LevelName -or $current -match '^\.|^(tools|versions)$|_(nether|the_end)$' -or
       $raw -match '(?m)^level-name=(?:\s|[^\r\n]*[ \t]\r?$|[^\r\n]*\\(?!u[0-9a-f]{4}))'){
        throw 'Проверьте имя текущего мира в server.properties.'
    }
    if($Server.legacy -and ($r.mode -ne 'replace' -or $raw -cnotmatch '(?m)^level-name=world\r?$')){
        throw 'Исходный сервер Fabric запускается только с папкой world. Выберите замену с сохранением старого мира.'
    }
    $target=$current
    if($r.mode -eq 'new'){
        $target=$r.name
        if($target -isnot [string] -or $target -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,62}\z' -or !(Test-WorldName $target) -or
           $target -match '^(tools|versions)$|_(nether|the_end)$' -or $target -eq $current){
            throw 'Укажите новое имя мира до 63 символов. Начните с латинской буквы или цифры, допустимы дефис и подчёркивание.'
        }
    }
    $warnings=@('Сервер создаст новый мир при следующем запуске.')
    $generation=ConvertFrom-PanelText (Get-ServerProperty $raw 'level-type' 'default')
    if($null -ne $r.catalogId -and $r.catalogId -isnot [string]){throw 'Проверьте идентификатор сида.'}
    if($r.catalogId){
        $record=Get-SeedRecord $r.catalogId
        if(!$record -or $record.historical -or $record.seed -isnot [string] -or $seed -cnotmatch '^-?[0-9]+\z' -or $record.seed -cne $seed -or $Version -cnotin $record.versions -or
           $record.generation -cnotin 'default','normal','amplified'){
            throw 'Сид или тип генерации не соответствует каталогу для этой версии Minecraft.'
        }
        $generation=$record.generation
        $warnings+='Будет включена генерация структур и применён тип мира из каталога. Моды и плагины могут изменить рельеф и постройки.'
    }
    $split=$Core -in 'Bukkit','CraftBukkit','Spigot','Paper','Purpur','Leaves','Pufferfish','Folia','Mohist','Arclight','Magma','Banner'
    if($split -and (Read-MetaText "$Root\bukkit.yml" 1MB) -match '(?m)^\s*world-container\s*:\s*[^#\s]'){
        throw 'Настроен отдельный каталог миров Bukkit. Сначала проверьте его расположение.'
    }
    $worlds=@()
    $stamps=@()
    $folders=[IO.DirectoryInfo]::new($Root).GetFileSystemInfos()
    foreach($suffix in '','_nether','_the_end'){
        if($r.mode -eq 'new' -and "$target$suffix" -in $folders.Name){throw 'Имя нового мира или его измерения уже занято.'}
        $folder=$folders | Where-Object Name -eq "$current$suffix"
        if(!$folder){continue}
        if($folder -isnot [IO.DirectoryInfo] -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Недопустимый путь мира или измерения.'}
        if($suffix -and !$split){throw 'Обнаружены отдельные папки измерений от другого ядра. Проверьте текущий мир.'}
        $worlds+=$folder.Name
        $stamps+=Get-SeedWorldState $folder
        if($r.mode -eq 'replace' -and ![IO.File]::Exists("$($folder.FullName)\level.dat")){throw "Нет level.dat в папке $($folder.Name). Замена отменена."}
    }
    $existing=($current -in $worlds -and [IO.File]::Exists("$Root\$current\level.dat"))
    if($existing){$warnings+='Инвентари, прогресс и правила старого мира останутся в прежней папке.'}
    if($r.mode -eq 'replace'){
        if(!$existing){throw 'Текущий мир ещё не создан. Выберите новый мир.'}
        $warnings+="После проверки ZIP прежние папки будут перенесены в backups ($($worlds -join ', '))."
    }elseif($existing){
        $warnings+='Текущий мир останется на месте, его можно выбрать снова в разделе миров.'
    }
    if([IO.Directory]::Exists("$Root\$current\datapacks") -and [IO.Directory]::GetFileSystemEntries("$Root\$current\datapacks").Length){
        $warnings+='Наборы данных старого мира останутся в его папке и не будут подключены к новому.'
    }
    $plan=[ordered]@{current=$current;target=$target;mode=$r.mode;seed=$seed;generation=$generation;worlds=$worlds;warnings=$warnings;backup=$true}
    $proofData=[ordered]@{plan=$plan;catalogId=$r.catalogId;server=$entry;properties=$raw;worlds=$stamps;vault=$BackupRoot}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$plan.proof=[BitConverter]::ToString($sha.ComputeHash($Utf.GetBytes(($proofData|ConvertTo-Json -Compress -Depth 10)))).Replace('-','')}
    finally{$sha.Dispose()}
    return $plan
}

function Get-SeedProperties($plan,$r){
    $updated=$properties
    $values=[ordered]@{'level-seed'=[regex]::Replace($plan.seed,'[^a-zA-Z0-9+_.-]',{param($m) '\u{0:x4}' -f [int][char]$m.Value})}
    if($plan.mode -eq 'new'){$values['level-name']=$plan.target}
    if($r.catalogId){
        $kind=if($plan.generation -eq 'amplified'){'amplified'}else{'normal'}
        if((Get-GameBaseline $Version) -ge [version]'1.18'){$kind="minecraft\:$kind"}
        elseif($kind -eq 'normal'){$kind='default'}
        $values['level-type']=$kind
        $values['generator-settings']='{}'
        $values['generate-structures']='true'
    }
    foreach($key in $values.Keys){
        $pattern='(?m)^'+[regex]::Escape($key)+'=[^\r\n]*'
        $replacement=$key+'='+$values[$key]
        if([regex]::IsMatch($updated,$pattern)){$updated=[regex]::Replace($updated,$pattern,$replacement)}
        else{$updated+=[Environment]::NewLine+$replacement+[Environment]::NewLine}
    }
    if($Utf.GetByteCount($updated) -gt 131072){throw 'Файл server.properties слишком большой.'}
    return $updated
}

function Set-SeedWorld($r,$plan) {
    if($r.confirm -isnot [string] -or !$r.confirm.Equals($plan.target,[StringComparison]::Ordinal)){throw 'Для подтверждения введите точное имя целевого мира.'}
    if($r.proof -isnot [string] -or !$r.proof.Equals($plan.proof,[StringComparison]::Ordinal)){throw 'Состав мира или настройки изменились. Проверьте план ещё раз.'}
    $updated=Get-SeedProperties $plan $r
    $archive=New-McBackup 6>$null
    if((Get-SeedPlan $r).proof -cne $plan.proof){throw 'Во время резервного копирования изменился мир. Переключение отменено.'}
    $retained="$Root\$($plan.current)"
    $flag="$State\update.pending"
    $moved=@()
    if($plan.mode -eq 'replace'){
        $retained=Join-Path "$Root\backups" ('seed-'+[IO.Path]::GetFileNameWithoutExtension($archive))
        if(Test-Path -LiteralPath $retained){throw 'Папка для прежнего мира уже занята.'}
        $null=[IO.Directory]::CreateDirectory($retained)
        Save-McText $flag (@{Action='SEED';Backup=$archive;Old=$retained;Worlds=$plan.worlds} | ConvertTo-Json)
    }
    try{
        if($plan.mode -eq 'replace'){
            foreach($name in $plan.worlds){
                [IO.Directory]::Move("$Root\$name","$retained\$name")
                $moved+=$name
            }
        }
        Save-McText "$Root\server.properties" $updated
    }catch{
        foreach($name in $moved){[IO.Directory]::Move("$retained\$name","$Root\$name")}
        if($plan.mode -eq 'replace'){[IO.File]::Delete($flag)}
        throw
    }
    if($plan.mode -eq 'replace'){[IO.File]::Delete($flag)}
    $message='Копия проверена. Новый мир будет создан при следующем запуске сервера.'
    if($Server.legacy){
        $message+=' Если запуск не удался, откройте «Мои серверы» → «Создать сервер» → «Из резервной копии» и разверните ZIP в пустую папку. Прежняя папка мира также сохранена.'
    }
    return @{current=$plan.current;target=$plan.target;mode=$plan.mode;seed=$plan.seed;generation=$plan.generation
        archive=$archive;retained=$retained;message=$message}
}

function Invoke-SeedWorld($r) {
    if($r.op -cnotin 'seedPlan','seedApply'){throw 'Неизвестная операция мира.'}
    $path=Get-PolicyPath
    $timer=[IO.File]::Open("$path.timer",'OpenOrCreate','ReadWrite','None')
    try{
        $busy=[IO.File]::Open("$path.busy",'OpenOrCreate','ReadWrite','None')
        try{
            $guard=Enter-McLock
            try{
                $policy=Get-PanelPolicy
                $BackupRoot=Get-VaultFolder $policy
                $VaultCompression=$policy.compression
                $plan=Get-SeedPlan $r
                if($r.op -ceq 'seedPlan'){return $plan}
                return Set-SeedWorld $r $plan
            }finally{$guard.Dispose()}
        }finally{$busy.Dispose()}
    }finally{$timer.Dispose()}
}
