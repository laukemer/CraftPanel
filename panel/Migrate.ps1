# Windows PowerShell 5.1. Stage beside the source and commit by replacing one
# library record. The original tree and the independently verified ZIP survive.
$MigrationSplit=@('CraftBukkit','Spigot','Paper','Purpur','Leaves','Pufferfish','Folia')
$MigrationCores=@('Vanilla','Fabric','Quilt','Forge','NeoForge')+$MigrationSplit

function Get-MigrationHash([string]$text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try {return [BitConverter]::ToString($sha.ComputeHash($Utf.GetBytes($text))).Replace('-','')}
    finally {$sha.Dispose()}
}
function Get-MigrationBinary($entry) {
    $name=$entry.jar
    if($entry.argFile) {
        $name=$entry.argFile
        if($name -notmatch '^libraries/net/(?:minecraftforge/forge|neoforged/neoforge)/[a-zA-Z0-9._-]+/win_args\.txt$' -or $name.Contains('..')){throw 'Неподдерживаемый путь загрузчика.'}
    }elseif($name -notmatch '^[\p{L}0-9_. +()-]+\.jar$'){throw 'Проверьте JAR сервера.'}
    $file=Join-Path $entry.path $name
    Test-WizardPath ([IO.Path]::GetDirectoryName($file))
    if(![IO.File]::Exists($file) -or ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint)){throw 'Запускной файл отсутствует или заменён ссылкой.'}
    $digest=(Get-FileHash -LiteralPath $file).Hash
    if($entry.legacy){
        $vanilla=Join-Path $entry.path 'server.jar'
        if($entry.jar -cne 'fabric-server-launch.jar' -or $entry.core -cne 'Fabric' -or $entry.version -cne '26.4' -or
           $entry.argFile -or !(Test-Legacy $entry.path) -or ([IO.File]::GetAttributes($vanilla) -band [IO.FileAttributes]::ReparsePoint)){
            throw 'Проверьте исходную установку Fabric и комплектную Java.'
        }
        $digest=Get-MigrationHash ($digest+':'+(Get-FileHash -LiteralPath $vanilla).Hash)
    }
    return $digest
}
function Get-MigrationBuild($descriptor) {
    if($descriptor.game -ceq $Version -and $descriptor.core -ceq $Core -and $descriptor.build){return [string]$descriptor.build}
    if($Core -eq 'Vanilla'){return $Version}
    if($Core -eq 'Fabric' -and [IO.File]::Exists("$Root\fabric-server-launch.jar") -and !([IO.File]::GetAttributes("$Root\fabric-server-launch.jar") -band [IO.FileAttributes]::ReparsePoint)){
        $zip=[IO.Compression.ZipFile]::OpenRead("$Root\fabric-server-launch.jar")
        try {
            $entry=$zip.GetEntry('install.properties')
            if($entry -and $entry.Length -lt 4096){
                $r=[IO.StreamReader]::new($entry.Open())
                try {if($r.ReadToEnd() -match '(?m)^loader-version=([\w.+-]+)'){return $Matches[1]}}finally{$r.Dispose()}
            }
        }finally{$zip.Dispose()}
    }
    return ''
}
function Get-MigrationInfo {
    $d=Read-MetaText "$Root\.craftpanel\engine.json"|ConvertFrom-Json
    $block=''
    $pack=Join-Path $Root '.craftpanel-content'
    if($Server.legacy -and (!(Test-Legacy $Root) -or $Core -cne 'Fabric' -or $Version -cne '26.4')){$block='Проверьте комплектность исходного сервера Fabric 26.4.'}
    elseif($Version -cnotmatch $script:StableGameId -or $d.experimental){ $block='Для экспериментального мира автоматический переход недоступен. Используйте отдельную установку или откат.' }
    elseif($Core -notin $MigrationCores){$block='У этого ядра другой формат запуска или мира. Используйте отдельную установку.'}
    elseif([IO.Directory]::Exists($pack) -and ([IO.File]::GetAttributes($pack) -band [IO.FileAttributes]::ReparsePoint)){throw 'Каталог модпака является ссылкой.'}
    elseif([IO.File]::Exists("$pack\pack.json") -or [IO.File]::Exists("$Root\modrinth.index.json") -or [IO.File]::Exists("$Root\manifest.json") -or [IO.Directory]::Exists("$Root\kubejs")){$block='Версия модпака привязана к ядру и загрузчику. Обновляйте модпак целиком через раздел «Файлы».'}
    elseif($d.custom){$block='Установлен собственный JAR. Для замены используйте отдельную установку и проверьте совместимость вручную.'}
    elseif((Read-MetaText "$Root\eula.txt") -notmatch '(?m)^eula=true\s*$'){$block='Для тестового запуска сначала примите Minecraft EULA при запуске сервера.'}
    elseif([IO.File]::Exists("$State\update.pending")){$block='Сначала завершите начатое обслуживание сервера.'}
    $undo=$null
    if($Server.previous.entry.id -eq $Server.id){
        $prior=$Server.previous
        $undo=@{core=$prior.entry.core;version=$prior.entry.version;path=$prior.entry.path;archive=$prior.archive;proof=(Get-MigrationHash (Read-MetaText (Get-ServerFile $Server.id)))}
    }
    return @{core=$Core;current=$Version;build=(Get-MigrationBuild $d);cores=$MigrationCores;block=$block;rollback=$undo}
}
function Get-MigrationUpdates($r) {
    $info=Get-MigrationInfo
    $warn=$info.block
    $response=@{core=$Core;current=$Version;build=$info.build;latest='';latestBuild='';changes=@();warning=$warn;offline=$false}
    if($Core -in 'Magma','Waterfall','Bukkit'){return $response}
    if($Core -in $script:EnginePaper -and !$r.contact){$response.warning='PaperMC требует публичный e-mail или адрес сайта для проверки версий.';return $response}
    $choices=Get-EngineChoices @{core=$Core;version=$Version;catalog=$true;contact=[string]$r.contact;force=[bool]$r.refresh}
    $response.offline=[bool]$choices.offline
    $latest=[string]$choices.latest
    if(!$latest){$response.warning='В каталоге нет стабильного релиза для этого ядра.'}
    $response.latest=$latest
    if($latest -match '^\d+\.\d+(\.\d+){0,2}$' -and $Version -match '^\d+\.\d+(\.\d+){0,2}$' -and [version]$latest -gt [version]$Version -and $Core -notin $script:EngineProxy){
        $released=''
        if(!$choices.offline -and $Core -notin $script:EngineUDP){
            $meta=Get-WizardVersions -Archive|Where-Object id -CEQ $latest|Select-Object -First 1
            $released=[string]$meta.releaseTime
        }
        $advice=if($warn){$warn}else{'Проверьте совместимость мира, модов и плагинов перед обновлением Minecraft.'}
        $response.changes+=@{id="game-$Core-$latest";type='game';current=$Version;latest=$latest;date=$released;notes='';warning=$advice}
    }
    if($choices.version -and $choices.version -ne $Version){return $response}
    $stable=@($choices.builds | Where-Object {!$_.beta})
    if($stable.Count){
        $row=$stable[0]
        $response.latestBuild=[string]$row.build
        if($info.build -and $info.build -ne $row.build -and $info.build -in @($choices.builds.build) -and $Core -ne 'Vanilla'){
            $advice=if($warn){$warn}else{'Проверьте совместимость установленных расширений.'}
            $response.changes+=@{id="build-$Core-$Version-$($row.build)";type='build';current=$info.build;latest=[string]$row.build;date=[string]$row.date;notes=[string]$row.changes;warning=$advice}
        }
    }
    return $response
}
function Get-MigrationExtensions($r,$inventory) {
    # Never infer compatibility from a filename. Re-use the content catalog's
    # loader filter and require a hash match against a published target build.
    if(!$inventory.mods.Count -and !$inventory.plugins.Count){return}
    . "$PSScriptRoot\Content.ps1"
    $cp=New-ContentContext $Root $r.version $r.core
    if(!$cp.folder -or ($inventory.mods.Count -and $cp.folder -ne 'mods') -or ($inventory.plugins.Count -and $cp.folder -ne 'plugins')){
        throw 'Ядро не поддерживает все установленные моды и плагины. Проверьте и отключите их перед переходом.'
    }
    Read-ContentInventory
    foreach($item in @($cp.inventory.Values|Where-Object enabled|Sort-Object file)){
        $name=$item.name
        $file=Get-ContentPath $item.file
        $jar=Read-ContentJar $file
        if($jar.client){throw "Клиентский мод $name не подходит для сервера."}
        if($name -match 'geyser|dynmap|bluemap|voicechat|squaremap|plan-player|playit' -or $jar.id -match 'geyser|dynmap|bluemap|voicechat|squaremap|playit'){
            throw "Отключите сетевое расширение $name перед локальной проверкой ядра."
        }
        $digest=(Get-ContentDigest $file SHA256).Hash
        if($r.core -ne $Core -or $r.version -ne $Version){
            $meta=$cp.metadata[$item.file]
            if($meta.source -notin 'modrinth','hangar' -or !$meta.project -or $digest -ne $meta.hash){
                throw "Не удалось подтвердить совместимость $name с $($r.core) $($r.version). Проверьте или отключите этот файл."
            }
            $key="$digest-$($r.core)-$($r.version)"
            if(!$migrationVerified.ContainsKey($key)){
                $catalog=Get-ContentReleases $meta.source $meta.project
                $release=$catalog|Where-Object {$_.rel -ceq $meta.rel}|Select-Object -First 1
                if(!$release -or !$release.hash -or (Get-ContentHash $file $release.hash) -ne $release.hash){
                    throw "Нет подтверждённого выпуска $name для $($r.core) $($r.version). Проверьте или отключите файл."
                }
                $migrationVerified[$key]=$true
            }
        }
        "$name $digest"
    }
}
function Assert-LegacyWorld([string]$folder,[string]$config) {
    if($config -match '\r(?!\n)' -or $config -match '(?m)\\\r?$' -or
       $config -match '(?m)^[^#!\r\n=]*\\[^=\r\n]*=' -or
       [regex]::Matches($config,'(?im)^[ \t\f]*level-name(?:[ \t\f:=]|\r?$)').Count -ne 1 -or
       $config -cnotmatch '(?m)^level-name=world\r?$' -or ![IO.File]::Exists("$folder\world\level.dat") -or
       ([IO.File]::GetAttributes("$folder\world") -band [IO.FileAttributes]::ReparsePoint) -or
       ([IO.File]::GetAttributes("$folder\world\level.dat") -band [IO.FileAttributes]::ReparsePoint)){
        throw 'Для переноса исходного Fabric требуется единственный level-name=world и сохранённый мир world/level.dat.'
    }
}
function Get-MigrationLaunch($entry,$engine,$target,[int]$major,[string]$config) {
    $launch=@{core=$target.core;version=$target.version;heap=[int]$entry.heap;major=$major
        minHeap=[int]$engine.minHeap;gc=[string]$engine.gc;cpu=[int]$engine.cpu;tuning=$null;omitted=@()}
    # A legacy tuning profile targets the original BAT launcher and Distant Horizons.
    if($entry.legacy){return $launch}
    if(!$entry.tuning){
        if($launch.minHeap -lt 0 -or $launch.minHeap -gt $launch.heap -or $launch.cpu -lt 0 -or $launch.cpu -gt 128 -or
           ($launch.cpu -and $major -lt 11) -or ($launch.gc -eq 'zgc' -and $major -lt 16)){
            throw "Проверьте стартовую память, число процессоров и сборщик мусора для Java $major перед переходом."
        }
        return $launch
    }
    if(![IO.File]::Exists("$PSScriptRoot\Performance.ps1")){throw 'Не найден модуль режимов запуска. Переход отменён, чтобы сохранить профиль сервера.'}
    . "$PSScriptRoot\Performance.ps1"
    if($entry.tuning.name -cnotin 'performance','balanced','quality','vanilla','custom'){throw 'Проверьте сохранённый режим производительности.'}
    $v=$entry.tuning.values
    try {
        # Match Managed.ps1: registry tuning takes precedence even for an import without an engine descriptor.
        $null=Get-TunedJvm $v $major $launch.heap
        $fields=Get-ModeFields $launch
        $props=@{View='view-distance';Sim='simulation-distance';Entity='entity-broadcast-range-percentage'}
        $values=[ordered]@{Heap=$launch.heap;Min=$v.Min;Gc=$v.Gc;Flags=$v.Flags}
        if($fields.Contains('Cpu')){$values.Cpu=[int]$v.Cpu}
        foreach($key in $props.Keys){
            if(!$fields.Contains($key)){
                if($null -ne $v.$key){$launch.omitted+=$props[$key]}
                continue
            }
            # Settings and RAM may have been edited after applying the preset.
            $current=Get-ServerProperty $config $props[$key] $v.$key
            if($null -eq $current){$fields.Remove($key)}else{$values[$key]=$current}
        }
        $next=ConvertTo-ModeValues ([pscustomobject]$values) $fields
        $launch.tuning=@{name=$entry.tuning.name;values=$next}
        $launch.minHeap=$next.Min;$launch.gc=$next.Gc;$launch.cpu=[int]$next.Cpu
    }catch{throw "Режим запуска несовместим с Minecraft $($target.version) и Java $major. Проверьте Custom перед переходом. $($_.Exception.Message)"}
    return $launch
}
function Get-MigrationPlan($r) {
    $source=Get-MigrationInfo
    if($source.block){throw $source.block}
    if($r.core -cnotin $MigrationCores -or $r.version -notmatch '^\d{1,2}\.\d{1,3}(\.\d{1,3})?$' -or !$r.build){throw 'Проверьте ядро, версию и сборку.'}
    if($Server.legacy){Assert-LegacyWorld $Root $properties}
    if(!$Server.legacy -and $r.core -ceq $Core -and $r.version -ceq $Version -and $r.build -ceq $source.build){throw 'Эта версия и сборка уже установлены.'}
    $inventory=Get-Inventory $Root
    $lower=[version]$r.version -lt [version]$Version
    if($lower -and ($inventory.worlds.Count -or [IO.Directory]::Exists("$Root\$LevelName"))){throw 'Понижение версии может необратимо повредить мир. Используйте откат или архив нужной версии.'}
    if($inventory.worlds.Count -and (($Core -in $MigrationSplit) -ne ($r.core -in $MigrationSplit))){throw 'У серверов Bukkit другая структура измерений. Для переноса мира требуется отдельное преобразование.'}
    $extensions=@(Get-MigrationExtensions $r $inventory)
    if($properties -match '(?im)^(?:enable-rcon|enable-query|management-server-enabled|enable-jmx-monitoring)\s*=\s*true\s*$'){throw 'Отключите RCON, Query, JMX и удалённое управление перед локальной проверкой.'}
    if($properties -match '(?m)\\\r?$' -or $properties -match '(?im)^[^#!\r\n=]*\\[^=\r\n]*='){throw 'Многострочные свойства или экранированные ключи требуют ручной проверки server.properties.'}
    $descriptor=Read-MetaText "$Root\.craftpanel\engine.json"
    $engine=$descriptor|ConvertFrom-Json
    if($engine -and ($engine.core -cne $Core -or $engine.game -cne $Version -or [int]$engine.minHeap -gt [int]$Server.heap)){throw 'Проверьте настройки запуска, версии и лимиты памяти.'}
    $sum=Get-MigrationBinary $Server
    if($engine.sha256 -and $sum -cne $engine.sha256){throw 'Запускной файл изменён вручную. Сначала проверьте его и настройки запуска.'}
    $files=Get-WizardCore $r.version $r.core $r.contact $r.build ''
    if($files.beta -or !$files.major -or [string]$files.build -cne [string]$r.build){throw 'Для переноса мира выберите стабильную сборку.'}
    $major=$files.major
    if($Server.major -in @(Get-EngineRuntimes $r.core $major $r.version)){$major=$Server.major}
    $launch=Get-MigrationLaunch $Server $engine $r $major $properties
    $fingerprint=@($sum,$descriptor,$properties,(Read-MetaText (Get-ServerFile $Server.id)),$r.core,$r.version,$files.build,$major,$extensions,$inventory.configs)
    $proof=Get-MigrationHash (ConvertTo-Json -InputObject $fingerprint -Compress -Depth 4)
    $warnings=@()
    if($Server.legacy){
        $warnings+='Панель переключит эту запись на управляемую копию. BAT, профили производительности и комплектная Java останутся в прежней папке. Проверьте сеть и правила брандмауэра для выбранной Java. Для возврата используйте откат.'
    }
    if($Server.legacy -and $Server.tuning){$warnings+='Параметры JVM и Distant Horizons из профиля BAT останутся на исходном сервере.'}
    if($launch.omitted.Count){$warnings+='Целевая версия не поддерживает параметры режима '+($launch.omitted -join ', ')+'. Они не войдут в новый профиль.'}
    if($lower){$warnings+='Понижение версии может необратимо повредить мир. Продолжайте только на пустом сервере.'}
    if($r.version -ne $Version){$warnings+='Версия сохранений может измениться. Проверьте правила, наборы данных и механики мира после перехода.'}
    if($r.core -ne $Core){$warnings+='Параметры старого ядра могут не поддерживаться. Запускайте новую копию через CraftPanel.'}
    if($inventory.mods.Count -or $inventory.plugins.Count){$warnings+='При тестовом запуске будут загружены и локальные расширения. Убедитесь, что они доверенные и не открывают дополнительные порты.'}
    return @{proof=$proof;major=$major;warnings=$warnings;down=$lower;mods=$inventory.mods.Count;plugins=$inventory.plugins.Count;configs=$inventory.configs.Count;worlds=$inventory.worlds.Count}
}
function Stop-MigrationSource($request) {
    $playing=Get-McSession
    if([string]$request.session -cne [string]$playing.Id){throw 'Сеанс сервера изменился. Повторите проверку перед остановкой.'}
    if(!$playing){return}
    if(!$playing.Ready -or !(Test-McManager $playing)){throw 'Дождитесь готовности и проверьте диспетчер сервера.'}
    Set-PlannedStop $playing
    $null=Send-McRequest 'stop'
    for($i=0;$i -lt 600;$i++){
        if(!(Get-McSession) -and !(Test-McManager $playing)){Stop-LinkedNetwork;return}
        Start-Sleep -Milliseconds 500
    }
    throw 'Сохранение не завершилось за 5 минут. Сервер не завершался принудительно.'
}
function Invoke-MigrationProbe($candidate,[string]$scratch) {
    # Use the normal launcher with a private registry. Disable server control
    # endpoints and bind the test instance to loopback on a fresh port.
    $Root=Assert-PlainPath $candidate.path
    $State="$Root\.craftpanel";$SessionFile="$State\session.json"
    $Server=$candidate;$Java=$candidate.java
    $RegistryPath=Join-Path $scratch 'CraftPanel\servers'
    $null=[IO.Directory]::CreateDirectory($RegistryPath)
    Save-Registered $candidate
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start()
    try{$ServerPort=$listener.LocalEndpoint.Port}finally{$listener.Stop()}
    $settings="$Root\server.properties"
    $original=Read-MetaText $settings
    $test=@($original,'server-ip=127.0.0.1',"server-port=$ServerPort",'enable-status=true','enable-rcon=false','enable-query=false','management-server-enabled=false','enable-jmx-monitoring=false')
    # The panel parser uses the first match, Java Properties uses the last.
    $test[0]=[regex]::Replace($original,'(?im)^(?:server-ip|server-port|enable-status|enable-rcon|enable-query|management-server-enabled|enable-jmx-monitoring)\s*=[^\r\n]*','')
    Save-McText $settings ($test -join [Environment]::NewLine)
    $args='-NoLogo -NoProfile -NonInteractive -File .\Managed.ps1'
    $psi=[Diagnostics.ProcessStartInfo]::new("$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe",$args)
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$PSScriptRoot
    $psi.EnvironmentVariables['LOCALAPPDATA']=$scratch
    $psi.EnvironmentVariables['CRAFT_PATH']=$Root
    $psi.EnvironmentVariables['CRAFT_SERVER']=$candidate.id
    $psi.EnvironmentVariables['CRAFT_MODE']='managed'
    $proc=[Diagnostics.Process]::Start($psi)
    $ok=$false
    try {
        try {
            for($i=0;$i -lt 600;$i++){
                if($proc.WaitForExit(300)){throw 'Пробный запуск не удался. Проверьте конфигурацию, требования Java и журнал новой копии.'}
                $session=Get-McSession
                if($session.Ready -and $session.ManagerPid -eq $proc.Id){
                    if($session.Address -ne '127.0.0.1'){throw 'Не удалось ограничить проверку локальным адресом.'}
                    $exact='(?<![\d.])'+[regex]::Escape($candidate.version)+'(?![\d.])'
                    if((Get-GameBaseline $candidate.version) -lt [version]'1.7'){
                        # The JSON status protocol did not exist. Require the exact startup banner
                        # from a newly created stream of the tested process and its own loopback listener.
                        $listener=Get-NetTCPConnection -LocalAddress '127.0.0.1' -LocalPort $ServerPort -State Listen -OwningProcess $session.JavaPid -ErrorAction SilentlyContinue
                        $banner=Get-Content -LiteralPath "$Root\logs\java-stderr.log","$Root\logs\console.log" -Encoding UTF8 -TotalCount 250 |
                            Select-String -Pattern ('Starting minecraft server version '+$exact) | Select-Object -First 1
                        if(!$listener -or !$banner){throw 'Не удалось подтвердить номер архивной версии по журналу пробного запуска.'}
                    }else{
                        $reply=Get-McStatus '127.0.0.1'
                        if([string]$reply.version.name -notmatch $exact){throw "Ответ Minecraft не соответствует версии $($candidate.version)."}
                    }
                    $ok=$true
                    break
                }
            }
            if(!$ok){throw 'Сервер не подтвердил готовность за три минуты.'}
        }finally{
            if(!$proc.HasExited){
                $session=Get-McSession
                if($session -and $session.ManagerPid -eq $proc.Id){$null=Send-McRequest 'stop'}
                if(!$proc.WaitForExit(120000)){throw 'Пробная копия ещё завершает работу. Не закрывайте процесс Java.'}
            }
        }
        if($proc.ExitCode -ne 0 -or (Get-McSession)){throw 'Пробная копия завершилась с ошибкой.'}
        Save-McText $settings $original
    }finally{$proc.Dispose()}
}
function Copy-MigrationData([string]$source,[string]$stage) {
    $skip=@('.craftpanel','libraries','versions','.fabric','.quilt','server.jar','fabric-server-launch.jar','fabric-server-launcher.properties','quilt-server-launch.jar','quilt-server-launcher.properties')
    if($Server.legacy){$skip+=@('tools','STOP.ps1','README_RU.md')}
    if($Server.jar){$skip+=$Server.jar}
    if($Server.argFile){$skip+=@('run.bat','run.sh','user_jvm_args.txt')}
    if($LevelName -in $skip){throw 'Путь мира совпадает с файлами загрузчика.'}
    # Move only extracted children of the verified ZIP. No file in the
    # original server directory is renamed, overwritten or removed.
    foreach($child in (Get-ChildItem -LiteralPath $source -Force)){
        if($child.Name -in $skip){continue}
        if($Server.legacy -and !$child.PSIsContainer -and $child.Extension -ieq '.bat'){continue}
        $dest=Join-Path $stage $child.Name
        if($child.PSIsContainer -and $child.Name -in 'mods','plugins' -and [IO.Directory]::Exists($dest)){
            foreach($item in $child.EnumerateFileSystemInfos()){$item.MoveTo((Join-Path $dest $item.Name))}
        }else{
            if(Test-Path -LiteralPath $dest){throw "Конфликт файлов при переносе $($child.Name)."}
            $child.MoveTo($dest)
        }
    }
    if([IO.File]::Exists("$Root\$LevelName\level.dat") -and ![IO.File]::Exists("$stage\$LevelName\level.dat")){throw 'Активный мир не был перенесён.'}
}
function Save-MigrationSwitch($next,$sourceHash,[string]$archive) {
    if((Get-Registered $Server.id).path -cne $Root){throw 'Сервер был переподключён. Переход отменён.'}
    $before=$Server|Select-Object * -ExcludeProperty previous
    $prior=@{entry=$before;sha256=$sourceHash;archive=$archive}
    $next | Add-Member -NotePropertyName previous -NotePropertyValue $prior -Force
    Save-Registered $next
}
function Invoke-MigrationUndo($r,[string]$archive,$sourceHash){
    $previous=$Server.previous
    $next=$previous.entry
    if(!$next -or $next.id -cne $Server.id -or $next.path -eq $Root -or $next.core -notin $MigrationCores){throw 'Не удалось подтвердить предыдущую версию.'}
    $target=Assert-PlainPath $next.path
    if([IO.Path]::GetDirectoryName($target) -ne [IO.Path]::GetDirectoryName($Root)){throw 'Папка прежней версии перемещена.'}
    if(Get-Library|Where-Object {$_.id -ne $Server.id -and $_.path -eq $target}){throw 'Прежняя версия подключена как отдельный сервер.'}
    if((Get-MigrationBinary $next) -cne $previous.sha256){throw 'Запускной файл прежней версии изменён. Проверьте резервную копию.'}
    $props=Read-MetaText "$target\server.properties"
    if(!$props){throw 'Конфигурация прежнего сервера отсутствует.'}
    if($next.legacy){Assert-LegacyWorld $target $props}
    $guard=& {
        $Server=$next;$Root=$target;$Java=$next.java
        $State=if($next.legacy){"$target\state"}else{"$target\.craftpanel"}
        $SessionFile="$State\session.json"
        if([IO.File]::Exists("$State\update.pending")){throw 'Прежний сервер занят обслуживанием.'}
        if($next.legacy -and ($next.java -ne "$target\runtime\jdk-25.0.5.1+2\bin\java.exe" -or (Get-LevelName $props) -cne 'world')){
            throw 'Изменились путь Java или имя исходного мира Fabric.'
        }
        $ServerPort=[int](Get-ServerProperty $props 'server-port' 25565)
        $LevelName=Get-LevelName $props
        Enter-McLock
    }
    try{Save-MigrationSwitch $next $sourceHash $archive}finally{$guard.Dispose()}
    return "Восстановлен $($next.core) $($next.version). Сервер остановлен. Новая копия сохранена в $Root. Архив перед откатом — $archive"
}
function Install-Migration($r,$plan,[string]$archive,$sourceHash) {
    $base=[IO.Path]::GetDirectoryName($Root)
    $token=[guid]::NewGuid().ToString('N').Substring(0,12)
    $scratch=Join-Path $base ".cp-$token"
    $dest=Join-Path $base "CraftPanel-$($r.core)-$($r.version)-$($token.Substring(0,6))"
    if((Test-Path -LiteralPath $dest) -or (Test-Path -LiteralPath $scratch)){throw 'Рабочая папка уже существует.'}
    $null=New-Item -ItemType Directory -Path $scratch
    Test-WizardPath $scratch
    $stage=Join-Path $scratch 'server'
    $data=Join-Path $scratch 'data'
    $null=[IO.Directory]::CreateDirectory($stage)
    $canClean=$true
    try {
        $script:NoEngineCache=$true
        $files=Get-WizardCore $r.version $r.core $r.contact $r.build ''
        if($files.beta -or !$files.major -or [string]$files.build -cne [string]$r.build -or $plan.major -notin @(Get-EngineRuntimes $r.core $files.major $r.version)){throw 'Сборка изменилась. Проверьте список заново.'}
        $javaExe=WizardGetJava -Major $plan.major -Install -Jdk:($r.core -in 'CraftBukkit','Spigot')
        if(!$javaExe){throw "Не найдена Java $($plan.major)."}
        Install-WizardCore $stage $r.core $r.version $javaExe $files
        $pin=[IO.File]::Open($archive,'Open','Read','Read')
        try {
            if((Get-FileHash -InputStream $pin).Hash -cne (Read-MetaText "$archive.sha256" 256).Trim()){throw 'Нарушена целостность архива.'}
            Expand-VaultZip $archive $data
        }finally{$pin.Dispose()}
        Copy-MigrationData $data $stage
        $d=Read-MetaText "$Root\.craftpanel\engine.json"|ConvertFrom-Json
        $launch=Get-MigrationLaunch $Server $d $r $plan.major (Read-MetaText "$stage\server.properties")
        Save-EngineDescriptor $stage $launch $files
        $next=Inspect-Server $stage @{name=$Server.name;core=$r.core;version=$r.version;heap=$Server.heap;jar=$files.jar}
        $next.id=$Server.id;$next.java=$javaExe;$next.major=$plan.major
        $next.jar=$files.jar;$next.argFile=$files.argFile
        if($launch.tuning){$next|Add-Member -NotePropertyName tuning -NotePropertyValue $launch.tuning -Force}
        if($next.legacy -or $next.core -ne $r.core -or $next.version -ne $r.version){throw 'Получена другая версия сервера.'}
        $canClean=$false
        Invoke-MigrationProbe $next $scratch
        if(Get-ChildItem -LiteralPath $stage -Force -Recurse -Attributes ReparsePoint|Select-Object -First 1){throw 'Ссылка в составе тестового сервера.'}
        if(!$policy.folder){
            $newArchive=Join-Path "$stage\backups" ([IO.Path]::GetFileName($archive))
            [IO.File]::Copy($archive,$newArchive)
            [IO.File]::Copy("$archive.sha256","$newArchive.sha256")
        }
        $next.path=$dest
        [IO.Directory]::Move($stage,$dest)
        $canClean=$true
        Save-MigrationSwitch $next $sourceHash $archive
        return "Проверен $($next.core) $($next.version) на Java $($next.major). Сервер остановлен. Активная папка — $dest. Предыдущая версия и её копии остались в $Root. Резервный архив — $archive"
    }catch{
        $message=$_.Exception.Message
        if(!$canClean){$message+=" Журнал проверки в $stage\logs."}
        throw "$message В библиотеке сохранена прежняя версия. Для восстановления доступен архив $archive."
    }finally{
        if($canClean){try{Remove-WizardStage $base $scratch}catch{Write-PanelError 'migrateCleanup' $_}}
    }
}
function Invoke-Migration($r) {
    $migrationVerified=@{}
    switch($r.op) {
        'migrateInfo' {return Get-MigrationInfo}
        'migrateCheck' {return Get-MigrationUpdates $r}
        'migratePlan' {return Get-MigrationPlan $r}
        'migrateApply' {if($r.confirm -cne 'CHANGE'){throw 'Подтвердите смену версии.'}}
        'migrateUndo' {if($r.confirm -cne 'UNDO'){throw 'Подтвердите откат.'}}
        default {throw 'Неизвестная операция версии.'}
    }
    $policyPath=Get-PolicyPath
    $timer=[IO.File]::Open("$policyPath.timer",'OpenOrCreate','ReadWrite','None')
    try{
        $busy=[IO.File]::Open("$policyPath.busy",'OpenOrCreate','ReadWrite','None')
        try {
            $policy=Get-PanelPolicy
            $BackupRoot=Get-VaultFolder $policy
            $VaultCompression=$policy.compression
            $before=Read-MetaText (Get-ServerFile $Server.id)
            if($r.op -eq 'migrateApply'){
                $plan=Get-MigrationPlan $r
                if(!$r.proof -or $r.proof -cne $plan.proof){throw 'Данные сервера изменились. Проверьте переход заново.'}
                if($plan.down -and $r.downgrade -cne 'DOWNGRADE'){throw 'Подтвердите риск понижения версии.'}
            }else{
                $undo=(Get-MigrationInfo).rollback
                if(!$undo -or $r.proof -cne $undo.proof){throw 'Состояние изменилось. Обновите страницу.'}
            }
            Stop-MigrationSource $r
            $guard=Enter-McLock
            try {
                if((Read-MetaText (Get-ServerFile $Server.id)) -cne $before){throw 'Сервер изменился. Повторите проверку.'}
                $properties=Read-MetaText "$Root\server.properties"
                if($r.op -eq 'migrateApply' -and (Get-MigrationPlan $r).proof -cne $r.proof){throw 'Состав сервера изменился при остановке. Повторите проверку.'}
                $hash=Get-MigrationBinary $Server
                $archive=New-McBackup 6>$null
                if($r.op -eq 'migrateUndo'){return Invoke-MigrationUndo $r $archive $hash}
                return Install-Migration $r $plan $archive $hash
            }finally{$guard.Dispose()}
        }finally{$busy.Dispose()}
    }finally{$timer.Dispose()}
}
