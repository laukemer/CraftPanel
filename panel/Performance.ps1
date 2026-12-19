# The launcher repeats JVM and legacy profile validation. No free-form argument
# from the UI or the registry goes into ProcessStartInfo.
function Get-TunedJvm($values,[int]$major,[int]$heap) {
    $min=[int]$values.Min
    $cpu=[int]$values.Cpu
    if($heap -lt 1 -or $heap -gt 128 -or $min -lt 0 -or $min -gt $heap){throw 'Стартовая память выше лимита или лимит вне диапазона 1–128 ГиБ.'}
    if($cpu -lt 0 -or $cpu -gt 128 -or ($cpu -and $major -lt 11)){throw 'Настройка числа процессоров доступна с Java 11.'}
    $opts=@('-Xms'+$(if($min){"$($min)G"}else{'512M'}),"-Xmx$($heap)G")
    switch -CaseSensitive ([string]$values.Gc) {
        'default' {}
        'g1' {$opts+='-XX:+UseG1GC'}
        'zgc' {if($major -lt 16){throw 'ZGC требует Java 16 или новее.'};$opts+='-XX:+UseZGC'}
        default {throw 'Выберите поддерживаемый сборщик мусора.'}
    }
    if($cpu){$opts+="-XX:ActiveProcessorCount=$cpu"}
    if($values.Flags -isnot [string] -or $values.Flags.Length -gt 256){throw 'Укажите аргументы JVM длиной до 256 символов.'}
    $seen=@{}
    foreach($part in ($values.Flags -split ' ')){
        if(!$part){continue}
        $key=($part -split '=')[0]
        if($seen[$key]){throw 'Удалите повторяющиеся аргументы JVM.'}
        $seen[$key]=$true
        if($part -cin '-XX:+AlwaysPreTouch','-XX:+DisableExplicitGC'){$opts+=$part;continue}
        if($values.Gc -eq 'g1'){
            if($part -cin '-XX:+ParallelRefProcEnabled','-XX:+UseStringDeduplication'){$opts+=$part;continue}
            if($part -cmatch '^-XX:MaxGCPauseMillis=([0-9]{2,4})\z' -and [int]$Matches[1] -in 50..1000){$opts+=$part;continue}
        }
        throw 'Аргумент JVM не входит в список или несовместим с выбранным сборщиком. Проверьте подсказку в Custom.'
    }
    return $opts -join ' '
}

function Get-ModeFields($entry) {
    $mc=Get-GameBaseline $entry.version
    $fields=[ordered]@{}
    if($entry.legacy){
        foreach($key in 'View','Sim','Heap','Cpu','Lod','Threads','Ratio','Rate','Speed','Total'){
            $fields[$key]=$ProfileLimits[$key]
        }
    }else{
        $fields.View=if($mc -lt [version]'1.8'){@(3,15)}else{@(3,32)}
        if($mc -ge [version]'1.18'){$fields.Sim=@(3,32)}
        if($mc -ge [version]'1.16.2'){$fields.Entity=@(10,1000)}
        $fields.Heap=@(1,128)
        if($entry.major -ge 11){$fields.Cpu=@(0,128)}
    }
    $fields.Min=@(0,128)
    $fields.Gc=@('default','g1')
    if($entry.major -ge 16){$fields.Gc+='zgc'}
    $fields.Flags=@('text')
    return $fields
}
function ConvertTo-ModeValues($source,$fields) {
    if($source -isnot [pscustomobject]){throw 'Проверьте значения режима.'}
    foreach($key in $source.PSObject.Properties.Name){
        if($key -cnotin $fields.Keys){throw 'Неподдерживаемый параметр режима.'}
    }
    $result=[ordered]@{}
    foreach($key in $fields.Keys){
        $value=[string]$source.$key
        $range=$fields[$key]
        if($key -eq 'Flags'){
            if($source.Flags -isnot [string]){throw 'Укажите строку аргументов JVM.'}
            $result.Flags=$source.Flags.Trim(' ')
        }elseif($key -eq 'Gc'){
            if($value -cnotin $range){throw 'Сборщик мусора несовместим с Java.'}
            $result.Gc=$value
        }else{
            if($value -cnotmatch '^[0-9]{1,6}(?:\.[0-9]{1,2})?\z' -or ($key -ne 'Ratio' -and $value.Contains('.')) -or
                [double]$value -lt $range[0] -or [double]$value -gt $range[1]){
                throw "Проверьте $key. Допустимо от $($range[0]) до $($range[1])."
            }
            $result[$key]=if($key -eq 'Ratio'){([double]$value).ToString('0.00',[cultureinfo]::InvariantCulture)}else{[int]$value}
        }
    }
    if($result.Sim -gt $result.View){throw 'Симуляция не должна превышать дальность прорисовки.'}
    if($result.Total -lt $result.Speed){throw 'Суммарная скорость ниже скорости на игрока.'}
    return $result
}
function Get-ModeProof([string]$profile,$hardware) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $parts=@($profile,$hardware.cores,$hardware.ram,(Read-MetaText (Get-ServerFile $Server.id)),(Read-MetaText "$Root\server.properties"))
        if($Server.legacy){$parts+=Read-MetaText $ProfilePath}
        else{$parts+=Read-MetaText "$Root\.craftpanel\engine.json"}
        return [Convert]::ToBase64String($sha.ComputeHash($Utf.GetBytes(($parts -join [char]0))))
    } finally {$sha.Dispose()}
}
function Get-PerformanceInfo([string]$profile) {
    if(!(Test-PanelModes)){throw 'Режимы доступны только для совместимых серверов Minecraft Java.'}
    $fields=Get-ModeFields $Server
    $os=Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize,FreePhysicalMemory
    $hardware=@{cores=[Environment]::ProcessorCount;ram=[math]::Round($os.TotalVisibleMemorySize/1MB,1);free=[math]::Round($os.FreePhysicalMemory/1MB,1)}
    if($Server.legacy){
        if($profile -eq 'TUNED' -and $Server.tuning){
            $values=ConvertTo-ModeValues $Server.tuning.values $fields
        }else{
            if(!$Profiles.ContainsKey($profile)){throw 'Выберите текущий профиль BAT.'}
            $values=$Profiles[$profile].Clone()
            $values.Min=2
            $values.Gc='zgc'
            $values.Flags=''
        }
    }else{
        $profile='MANAGED'
        $engine=Read-MetaText "$Root\.craftpanel\engine.json"|ConvertFrom-Json
        if($engine -and ($engine.core -cne $Core -or $engine.game -cne $Version)){throw 'Версия или ядро изменились. Проверьте параметры запуска.'}
        $props=Get-PanelProperties
        $launch=if($Server.tuning){$Server.tuning.values}else{$engine}
        $values=@{View=[int]$props.'view-distance';Heap=[int]$Server.heap;Flags=[string]$launch.Flags}
        $values.Min=if($Server.tuning){[int]$launch.Min}else{[int]$engine.minHeap}
        $values.Gc=if($launch.gc -in $fields.Gc){[string]$launch.gc}else{'default'}
        if($fields.Contains('Cpu')){$values.Cpu=[int]$launch.cpu}
        if($fields.Contains('Sim')){$values.Sim=[int]$props.'simulation-distance'}
        if($fields.Contains('Entity')){$values.Entity=if($props.'entity-broadcast-range-percentage'){[int]$props.'entity-broadcast-range-percentage'}else{100}}
    }
    $limited=$hardware.cores -lt 6 -or $hardware.ram -lt 8 -or $values.Heap -lt 4
    $presets=[ordered]@{}
    foreach($mode in 'performance','balanced','quality','vanilla','custom'){
        $next=@{}
        foreach($key in $fields.Keys){$next[$key]=$values[$key]}
        if($mode -ne 'custom'){
            # Keep the heap budget. Scale chunk work to the available processor
            # and memory budget, never silently change mob rules or the network.
            $limits=switch($mode){
                performance {if($limited){6,3,65}else{8,4,75}}
                balanced {if($limited){9,6,90}else{12,8,100}}
                quality {if($limited){12,8,100}else{20,12,100}}
                vanilla {10,10,100}
            }
            $next.View=[math]::Min([int]$fields.View[1],[int]$limits[0])
            if($fields.Contains('Sim')){$next.Sim=$limits[1]}
            if($fields.Contains('Entity')){$next.Entity=$limits[2]}
            if($mode -eq 'vanilla'){
                $next.Flags='';$next.Gc='default'
                if(!$Server.legacy -and $fields.Contains('Cpu')){$next.Cpu=0}
            }
            if($Server.legacy){
                $next.Threads=[math]::Min([int]$next.Cpu,$(if($mode -eq 'quality'){3}elseif($mode -eq 'balanced'){2}else{1}))
                $next.Ratio=if($mode -eq 'quality'){'0.70'}elseif($mode -eq 'balanced'){'0.60'}else{'0.40'}
                $next.Lod=if($mode -eq 'quality'){96}elseif($mode -eq 'balanced'){64}else{32}
                $next.Rate=if($mode -eq 'quality'){8}elseif($mode -eq 'balanced'){5}else{2}
            }
        }
        $presets[$mode]=$next
    }
    $active=if(!$Server.legacy -or $profile -eq 'TUNED'){$Server.tuning.name}
    return @{profile=$profile;current=$values;active=$active;presets=$presets;fields=$fields;hardware=$hardware;limited=$limited;proof=(Get-ModeProof $profile $hardware)}
}

function Save-Performance($req) {
    if($req.confirm -isnot [string] -or $req.confirm -cne 'MODE' -or $req.backup -isnot [bool]){throw 'Подтвердите смену режима запуска.'}
    $guard=Enter-McLock
    try {
        if(Test-Path -LiteralPath "$State\update.pending"){throw 'Сначала завершите обслуживание.'}
        $info=Get-PerformanceInfo $req.profile
        if($req.proof -isnot [string] -or $req.proof -cne $info.proof){throw 'Настройки изменились. Обновите предпросмотр.'}
        if($req.name -isnot [string] -or $req.name -cnotin $info.presets.Keys){throw 'Выберите режим запуска.'}
        $source=if($req.name -eq 'custom'){$req.values}else{[pscustomobject]$info.presets[$req.name]}
        $next=ConvertTo-ModeValues $source $info.fields
        $null=Get-TunedJvm $next $Server.major $next.Heap
        if($next.Heap -gt $info.hardware.ram){throw 'Лимит превышает установленную память. Уменьшите лимит в Custom.'}
        if($req.backup){$null=New-McBackup 6>$null}
        if((Get-ModeProof $info.profile $info.hardware) -cne $req.proof){throw 'Настройки изменились во время проверки. Обновите предпросмотр.'}
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        Save-McText "$Root\backups\launch-$stamp.json" (@{previous=$Server.tuning;profile=$info.profile;values=$info.current}|ConvertTo-Json -Depth 6)
        $descriptor="$Root\.craftpanel\engine.json"
        $path="$Root\server.properties"
        $changed=$false
        $engineChanged=$false
        try {
            if(!$Server.legacy){
                $old=Read-MetaText $descriptor
                $hadProps=[IO.File]::Exists($path)
                $props=Read-MetaText $path
                $current=Get-PanelProperties
                $map=@{View='view-distance';Sim='simulation-distance';Entity='entity-broadcast-range-percentage'}
                $diff=@{}
                foreach($key in $map.Keys){
                    if($next.Contains($key) -and $current[$map[$key]] -cne [string]$next[$key]){$diff[$map[$key]]=[string]$next[$key]}
                }
                if($diff.Count){
                    $null=Save-PanelOptionsLocked @{values=[pscustomobject]$diff;before=$current}
                    $changed=$true
                }
                if($old){
                    $engine=$old|ConvertFrom-Json
                    $fields=@{heap=$next.Heap;gc=$next.Gc;minHeap=$next.Min;cpu=[int]$next.Cpu}
                    foreach($key in $fields.Keys){$engine|Add-Member -NotePropertyName $key -NotePropertyValue $fields[$key] -Force}
                    Save-McText $descriptor ($engine|ConvertTo-Json -Depth 8 -Compress)
                    $engineChanged=$true
                }
                $Server.heap=$next.Heap
            }
            $tuning=@{name=$req.name;values=$next}
            $Server|Add-Member -NotePropertyName tuning -NotePropertyValue $tuning -Force
            Save-Registered $Server
        } catch {
            if($engineChanged){Save-McText $descriptor $old}
            if($changed){
                if($hadProps){Save-McText $path $props}
                else{[IO.File]::Delete($path)}
            }
            throw
        }
        return 'Режим сохранён. Изменения вступят в силу при следующем запуске. Прежние параметры находятся в backups.'
    } finally {$guard.Dispose()}
}
function Invoke-Performance($req) {
    switch($req.op){
        modeInfo {return Get-PerformanceInfo $req.profile}
        modeSave {return Save-Performance $req}
        default {throw 'Неизвестный режим запуска.'}
    }
}