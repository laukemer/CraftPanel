# Reuse the migration proof and the installer's runtime policy. Only opaque
# runtime IDs travel back from the form, never a path for the launcher to run.
. "$PSScriptRoot\Migrate.ps1"

function Get-RuntimeProof {
    $record=Read-MetaText (Get-ServerFile $Server.id)
    $engine=Read-MetaText "$Root\.craftpanel\engine.json"
    Get-MigrationHash ($record+[char]0+$engine)
}
function Get-RuntimeOptions {
    if($Server.legacy){throw 'Исходный сервер использует комплектную Java 25. Память меняется в профилях.'}
    $engine=Read-MetaText "$Root\.craftpanel\engine.json"|ConvertFrom-Json
    if($engine -and ($engine.core -cne $Core -or $engine.game -cne $Version)){throw 'Сведения о версии изменились. Проверьте конфигурацию запуска.'}
    $minimum=if($Version -match '^\d+\.\d+(?:\.\d+)?$'){
        Get-EngineMajor $Core (Get-GameBaseline $Version) (Get-RequiredJava $Version)
    }elseif($engine.minimumJava){[int]$engine.minimumJava}
    elseif($engine.major){[int]$engine.major}
    else{[int]$Server.major}
    if($engine.custom){$minimum=[math]::Max($minimum,[int]$Server.major)}
    $choices=@(foreach($major in Get-EngineRuntimes $Core $minimum $Version){
        if($Server.tuning.values.Cpu -and $major -lt 11){continue}
        if(($engine.gc -eq 'zgc' -or $Server.tuning.values.Gc -eq 'zgc') -and $major -lt 16){continue}
        $paths=@(WizardGetJava -Major $major -List -Jdk:($Core -in 'Spigot','CraftBukkit')|Sort-Object -Unique)
        if(!$paths.Count){
            [pscustomobject]@{id="install-$major";major=$major;installed=$false;current=$false}
        }
        foreach($path in $paths){
            $versionInfo=[Diagnostics.FileVersionInfo]::GetVersionInfo($path)
            $label=($versionInfo.CompanyName+' '+$versionInfo.ProductVersion).Trim()
            [pscustomobject]@{id=(Get-MigrationHash $path);major=$major;installed=$true;current=($Server.java -eq $path -and $Server.major -eq $major);label=$label;path=$path}
        }
    })
    if(!$choices.Count){throw 'Проверьте совместимость сборщика мусора с Java.'}
    return @{proof=(Get-RuntimeProof);minimum=$minimum;runtimes=$choices;minHeap=[math]::Max([int]$Server.tuning.values.Min,[int]$engine.minHeap);heap=[int]$Server.heap}
}
function Save-ServerRuntime($req) {
    if($req.confirm -cne 'RUNTIME' -or [string]$req.heap -cnotmatch '^[1-9]\d{0,2}\z' -or [int]$req.heap -gt 128){throw 'Подтвердите параметры запуска и укажите от 1 до 128 ГБ.'}
    $guard=Enter-McLock
    try {
        if(Test-Path -LiteralPath "$State\update.pending"){throw 'Сначала завершите обслуживание.'}
        $info=Get-RuntimeOptions
        if($req.proof -isnot [string] -or $info.proof -cne $req.proof){throw 'Настройки запуска изменились. Обновите страницу.'}
        if($req.runtime -isnot [string]){throw 'Укажите совместимую версию Java.'}
        $choice=$info.runtimes|Where-Object id -CEQ $req.runtime|Select-Object -First 1
        if(!$choice){throw 'Эта версия Java несовместима или список изменился.'}
        $heap=[int]$req.heap
        if($heap -lt $info.minHeap){throw "Лимит ниже стартовой памяти $($info.minHeap) ГБ."}
        $exe=$choice.path
        if(!$choice.installed){
            if($req.install -isnot [bool] -or !$req.install){throw 'Подтвердите загрузку Java.'}
            $exe=WizardGetJava -Major $choice.major -Install -Jdk:($Core -in 'Spigot','CraftBukkit')
        }
        if(!$exe -or ![IO.File]::Exists($exe)){throw 'Java не найдена. Повторите проверку.'}
        if($info.proof -cne (Get-RuntimeProof)){throw 'Параметры изменились во время проверки Java. Обновите страницу.'}
        $descriptor="$Root\.craftpanel\engine.json"
        $old=Read-MetaText $descriptor
        if($old){
            $config=$old|ConvertFrom-Json
            $config.heap=$heap
            $config.major=[int]$choice.major
            Save-McText $descriptor ($config|ConvertTo-Json -Depth 8 -Compress)
        }
        try {
            $Server.java=$exe
            $Server.major=[int]$choice.major
            $Server.heap=$heap
            Save-Registered $Server
        } catch {
            if($old){Save-McText $descriptor $old}
            throw
        }
        return "При следующем запуске будут использованы Java $($choice.major) и до $heap ГБ памяти."
    } finally {$guard.Dispose()}
}

function Get-LiveRuleNames([string]$section) {
    $mc=Get-GameBaseline $Version
    if($section -eq 'mobs'){
        if($mc -lt [version]'1.13'){throw 'На старых версиях измените спавн в основных настройках.'}
        if($mc -ge [version]'1.21.11'){
            return [ordered]@{spawn='minecraft:spawn_mobs';monsters='minecraft:spawn_monsters';grief='minecraft:mob_griefing';loot='minecraft:mob_drops';phantoms='minecraft:spawn_phantoms'}
        }
        $names=[ordered]@{spawn='doMobSpawning';grief='mobGriefing';loot='doMobLoot'}
        if($mc -ge [version]'1.21.9'){$names.monsters='spawnMonsters'}
        return $names
    }
    if($mc -lt [version]'1.21.9'){throw 'На этой версии измените правила в основных настройках.'}
    if($mc -lt [version]'1.21.11'){return [ordered]@{pvp='pvp';commands='commandBlocksEnabled'}}
    return [ordered]@{pvp='minecraft:pvp';commands='minecraft:command_blocks_work'}
}
function Send-RuleLine([string]$session,[string]$line) {
    $s=Get-McSession
    if(!$s.Ready -or !$s.Id -or $s.Id -cne $session -or !(Test-McManager $s)){throw 'Сессия изменилась. Откройте настройки работающего сервера заново.'}
    $null=Send-McRequest "console gamerule $line"
}
function Get-LiveRules([string]$session,$names) {
    if(!$session -or (Get-McSession).Id -cne $session){throw 'Сессия изменилась. Откройте настройки работающего сервера заново.'}
    # Ignore all historical results and player chat. Read the console from
    # its current byte offset; use latest.log for servers with a custom console.
    $logs=@()
    $pending=@{}
    try {
        foreach($path in "$Root\logs\console.log",$Latest){
            if(![IO.File]::Exists($path)){continue}
            $stream=[IO.File]::Open($path,'Open','Read',([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            $reader=[IO.StreamReader]::new($stream,$Utf,$false)
            $logs+=$reader
            if ($stream.Length -gt 0) {
                $null=$stream.Seek(-1,'End')
                # A line already in progress cannot be a reply to our query.
                if ($stream.ReadByte() -ne 10) { $pending[$reader]='!' }
            }
        }
        if(!$logs.Count){throw 'Журнал сервера недоступен.'}
        foreach($rule in $names.Values){Send-RuleLine $session $rule}
        $result=@{}
        for($i=0;$i -lt 32;$i++){
            foreach($log in $logs){
                if($log.BaseStream.Length-$log.BaseStream.Position -gt 1MB){throw 'Журнал обновляется слишком быстро. Повторите запрос.'}
                $chunk=$log.ReadToEnd()
                if(!$chunk){continue}
                # Each file may end mid-line during a write. Never accept an unfinished response.
                $lines=([string]$pending[$log]+$chunk) -split '\r?\n'
                $pending[$log]=$lines[-1]
                if($pending[$log].Length -gt 1MB){throw 'Журнал обновляется слишком быстро. Повторите запрос.'}
                for($j=0;$j -lt $lines.Count-1;$j++){
                    $line=$lines[$j]
                    if($line -cmatch '^\[[\d:]+\] \[(?:Server thread/)?INFO\](?::)? (?:System chat: )?Game rule (?:minecraft:)?([a-zA-Z0-9_]+) is currently set to (true|false)\s*$'){
                        $key=$Matches[1]
                        $value=$Matches[2]
                        foreach($allowed in $names.Keys){
                            if(($names[$allowed] -creplace '^minecraft:','') -ceq $key){$result[$allowed]=$value}
                        }
                    }
                }
            }
            if($result.Count -eq $names.Count){return $result}
            Start-Sleep -Milliseconds 125
        }
        throw 'Сервер не подтвердил значения правил. Проверьте ответ gamerule в консоли.'
    } finally {foreach($log in $logs){$log.Dispose()}}
}
function Invoke-ServerConfig($req) {
    if(!$Server.major -or $Core -in $script:EngineProxy -or $Core -in $script:EngineUDP){throw 'Эти параметры доступны для миров Minecraft Java.'}
    switch($req.op){
        'serverRuntime' {return Save-ServerRuntime $req}
        'serverConfig' {
            if($req.section -eq 'runtime'){return Get-RuntimeOptions}
            if($req.section -notin 'rules','mobs'){throw 'Выберите раздел настроек.'}
            $names=Get-LiveRuleNames $req.section
            return @{session=$req.session;names=$names;values=(Get-LiveRules $req.session $names)}
        }
        'serverRules' {
            if($req.section -isnot [string] -or $req.section -notin 'rules','mobs'){throw 'Выберите раздел настроек.'}
            $names=Get-LiveRuleNames $req.section
            if($req.confirm -cne 'RULE' -or $req.key -isnot [string] -or $req.key -cnotin $names.Keys -or $req.value -isnot [string] -or $req.value -cnotin 'true','false'){throw 'Подтвердите выбранное правило.'}
            $target=@{}
            $target[$req.key]=$names[$req.key]
            $current=Get-LiveRules $req.session $target
            if($req.before -isnot [string] -or $current[$req.key] -cne $req.before){throw 'Правило изменилось. Обновите страницу.'}
            Send-RuleLine $req.session ($target[$req.key]+' '+$req.value)
            $checked=Get-LiveRules $req.session $target
            if($checked[$req.key] -cne $req.value){throw 'Правило не применилось. Проверьте консоль.'}
            return 'Сервер подтвердил изменение правила.'
        }
        default {throw 'Неизвестный параметр запуска.'}
    }
}
