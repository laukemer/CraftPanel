$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
Import-Module -Name "$PSHOME\Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1" -ErrorAction Stop
[Console]::InputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\Vault.ps1"
$ToolDir=Join-Path $PSScriptRoot 'native'
. "$PSScriptRoot\Library.ps1"
. "$PSScriptRoot\Options.ps1"
. "$PSScriptRoot\Read.ps1"
# Import trusted definitions once. Rebuild paths, profiles and schema for each request.
. "$ToolDir\Diagnostics.ps1" -DeferredContext
. "$ToolDir\Archive.ps1" -DeferredContext
function Start-PanelServer([string]$Mode,[bool]$Local) {
    if ($Mode -cnotin 'MANAGED','BALANCED','PERFORMANCE','ULTRA_DISTANCE','TUNED') { throw 'Проверьте режим запуска.' }
    $guard=Enter-McLock
    $guard.Dispose()
    $params="-NoLogo -NoProfile -NonInteractive -File .\Boot.ps1 -Mode $Mode"
    if(!$Server.legacy){$params="-NoLogo -NoProfile -NonInteractive -File .\Managed.ps1"}
    if ($Local) { $params+=' -Local' }
    $proc=Start-Process -FilePath "$PSHOME\powershell.exe" -WorkingDirectory $PSScriptRoot -ArgumentList $params -WindowStyle Hidden -PassThru
    for ($i=0; $i -lt 600; $i++) {
        if ($proc.WaitForExit(300)) {
            $tail=@(Read-PanelTail "$Root\logs\panel-launch.log" 5)
            throw ('Не удалось запустить сервер. '+($tail -join ' '))
        }
        $session=Get-McSession
        if ($session -and $session.ManagerPid -eq $proc.Id -and $session.Ready) { if(!$Local){Start-LinkedNetwork}; return "Сервер готов. $($session.Address):$ServerPort" }
    }
    throw 'Запуск занимает больше трёх минут. Проверьте консоль перед повторным запуском.'
}
function Set-PlannedStop($running){
    if((Get-PanelPolicy).restart){Save-McText "$(Get-PolicyPath).stop" $running.Id}
}
function Start-LinkedNetwork {
    if(Test-Path "$PSScriptRoot\Network.ps1"){try{. "$PSScriptRoot\Network.ps1";$null=Start-NetworkAuto}catch{Write-PanelError 'netStart' $_}}
}
function Stop-LinkedNetwork {
    if(Test-Path "$PSScriptRoot\Network.ps1"){try{. "$PSScriptRoot\Network.ps1";$null=Stop-NetworkAuto}catch{Write-PanelError 'netStop' $_}}
}
function Write-PanelError($op,$ex){
    try{
        $log="$ServiceHome\operations.log"
        if([IO.File]::Exists($log) -and (([IO.File]::GetAttributes($log) -band [IO.FileAttributes]::ReparsePoint) -or [IO.FileInfo]::new($log).Length -gt 3MB)){return}
        $location=[IO.Path]::GetFileName($ex.InvocationInfo.ScriptName)
        $detail=if ($op -match '^(net|content|pack|wizard|engine|migrate|listing|localTitle)'){$ex.Exception.GetType().Name}else{($ex.Exception.Message -replace '(?i)https?://\S+|\S*(secret|password|token|key)\S*','[скрыто]' -replace '[\r\n]',' ')}
        [IO.File]::AppendAllText($log,"$(Get-Date -Format s) $PanelVersion $op $location $($ex.InvocationInfo.ScriptLineNumber) $detail"+[Environment]::NewLine,$Utf)
    }catch{}
}
function Invoke-PanelOperation($req) {

    if ($req.op -notmatch '^(content|pack|wizardCreate$)') { [Environment]::SetEnvironmentVariable('CURSEFORGE_API_KEY',$null,'Process') }
    if($req.op -eq 'backupClone'){
        $Root=Assert-PlainPath $req.path
        $Server=$null
        if($req.confirm -cne 'IMPORT'){throw 'Подтвердите доверие к архиву.'}
        . "$ToolDir\Archive.ps1"
        $null=Test-VaultFile $req.zipPath $false
        Expand-VaultZip $req.zipPath $Root
        return Inspect-Server $Root $req
    }
    if($req.op -in 'packSearch','packVersions','packInspect','packMeta'){
        . "$PSScriptRoot\Packs.ps1"
        return Invoke-PackOperation $req
    }
    if($req.op -in 'themeList','themeImport','themeExport','themeRemove'){
        . "$PSScriptRoot\Themes.ps1"
        return Invoke-ThemeOperation $req
    }
    if($req.op -eq 'library'){return @{entries=@(Get-Library)}}
    if($req.op -in 'inspect','attach'){
        $candidate=Inspect-Server $req.path $req
        if($req.op -eq 'inspect'){return @{server=$candidate;inventory=Get-Inventory $candidate.path}}
        if ((!$candidate.major -and $candidate.core -notin 'Bedrock','PocketMine-MP') -or $candidate.version -cnotmatch $script:EngineGameId){ throw 'Укажите точную версию Minecraft.' }
        $old=Get-Library | Where-Object path -eq $candidate.path |Select-Object -First 1
        if ($old){return Get-Registered $old.id}
        Save-Registered $candidate
        return $candidate
    }
    if ($req.op -like 'wizard*'){
        $Root=''
        if($req.op -eq 'wizardCreate'){
            $Root=Assert-PlainPath $req.path
            if([IO.Directory]::GetFileSystemEntries($Root).Length){throw 'Выберите пустую папку.'}
        }
        . "$PSScriptRoot\Wizard.ps1"
        return Invoke-WizardOperation $req
    }
    $Server=Get-Registered $req.sid
    if($req.op -eq 'detach'){
        if ($req.confirm -cne $Server.id -or (Get-Library |Where-Object { $_.id -eq $Server.id -and $_.running })){throw 'Сначала остановите сервер.'}
        [IO.File]::Delete((Get-ServerFile $Server.id))
        return 'Сервер убран из списка. Все файлы сохранены.'
    }
    $Root=Assert-PlainPath $Server.path
    $env:CRAFT_PATH=$Root
    $env:CRAFT_SERVER=$Server.id
    $Version=$Server.version
    $Core=$Server.core
    $env:CRAFT_MODE=if ($Server.legacy){'original'}else{'managed'}
    $properties=Read-MetaText "$Root\server.properties"
    $ServerPort=[int](Get-ServerProperty $properties 'server-port' 25565)
    $ServerIP=Get-ServerProperty $properties 'server-ip' ''
    if(!$ServerIP -or $ServerIP -in '0.0.0.0','::','localhost'){$ServerIP='127.0.0.1'}
    $UseStatus=(Get-ServerProperty $properties 'enable-status' 'true') -eq 'true'
    if($Core -in 'Bedrock','PocketMine-MP','PowerNukkitX','Velocity','BungeeCord','Waterfall'){$UseStatus=$false}
    if((Get-GameBaseline $Version) -lt [version]'1.7'){$UseStatus=$false}
    if($Core -in 'Velocity','BungeeCord','Waterfall'){$ServerPort=[int]$Server.port}
    $LevelName=Get-LevelName $properties
    if([IO.Directory]::Exists("$Root\$LevelName") -and ([IO.File]::GetAttributes("$Root\$LevelName") -band [IO.FileAttributes]::ReparsePoint)){throw 'Ссылка вместо папки мира.'}
    $Schema=New-PanelSchema
    if(!$Server.legacy){
        $Schema['server-port']=@('Порт сервера','Система',1,65535)
        $Schema['view-distance']=@('Дальность прорисовки','Основные',2,(Get-GameFeatures $Version).maxView)
        if((Get-GameBaseline $Version) -ge [version]'1.18'){$Schema['simulation-distance']=@('Дальность симуляции','Основные',2,32)}
        if((Get-GameBaseline $Version) -lt [version]'1.21.9'){$Schema['pvp']=@('Бои между игроками','Основные')}
        if($req.op -in 'profile','reset','check','update','pause','continue','progress','generate','plan'){throw 'Это действие относится к исходному серверу Fabric 26.4.'}
    }
    . Initialize-McContext
    $BackupRoot=Join-Path $Root 'backups'
    if($req.op -in 'restore','backup','verify' -or $req.op -like 'vault*'){return Invoke-Vault $req}
    if($req.op -in 'listingInfo','listingSave','localTitleInfo','localTitleSave'){
        . "$PSScriptRoot\Listing.ps1"
        return Invoke-ListingOperation $req
    }
    if($req.op -in 'modeInfo','modeSave'){
        . "$PSScriptRoot\Performance.ps1"
        return Invoke-Performance $req
    }
    if($req.op -in 'serverConfig','serverRuntime','serverRules'){
        . "$PSScriptRoot\Wizard.ps1"
        . "$PSScriptRoot\ServerConfig.ps1"
        return Invoke-ServerConfig $req
    }
    if($req.op -in 'seedCatalog','seedPlan','seedApply'){
        . "$PSScriptRoot\SeedCatalog.ps1"
        if($req.op -eq 'seedCatalog'){return Get-SeedCatalog}
        . "$PSScriptRoot\SeedWorld.ps1"
        return Invoke-SeedWorld $req
    }
    if($req.op -like 'engine*'){. "$PSScriptRoot\Wizard.ps1";return Invoke-EngineOperation $req}
    if($req.op -like 'migrate*'){. "$PSScriptRoot\Wizard.ps1";. "$PSScriptRoot\Migrate.ps1";return Invoke-Migration $req}
    if($req.op -like 'net*'){. "$PSScriptRoot\Network.ps1";return Invoke-NetworkOperation $req}
    if($req.op -like 'file*' -or $req.op -eq 'worldImport'){. "$PSScriptRoot\Files.ps1";return Invoke-FileOperation $req}
    if($req.op -in 'scheduleSave','scheduleTick'){. "$PSScriptRoot\Schedule.ps1";return Invoke-Schedule $req}
    if($req.op -eq 'themeCreate'){. "$PSScriptRoot\Themes.ps1";return Invoke-ThemeOperation $req}
    if($req.op -eq 'packUpdate'){. "$PSScriptRoot\Packs.ps1";return Invoke-PackOperation $req}
    if($req.op -like 'items*'){
        . "$PSScriptRoot\Items.ps1"
        return Invoke-ItemOperation $req
    }
    if($req.op -in 'crossplayCheck','crossplayInstall'){
        . "$PSScriptRoot\Content.ps1"
        . "$PSScriptRoot\Crossplay.ps1"
        return Invoke-Crossplay $req
    }
    if($req.op -like 'content*'){
        . "$PSScriptRoot\Content.ps1"
        return Invoke-ContentOperation $req
    }
    if(!$Server.legacy){
        switch($req.op){
            'start' {return Start-PanelServer 'MANAGED' $false}
            {$_ -in 'stop','restart'} {
                $active=Get-McSession
                if (!$active -or $req.confirm -cne $active.Id) {throw 'Сеанс изменился.'}
                Set-PlannedStop $active
                $null=Send-McRequest 'stop'
                for ($i=0;$i -lt 600;$i++){
                    if (!(Get-McSession) -and !(Test-McManager $active)) {
                        Stop-LinkedNetwork
                        if ($req.op -eq 'restart'){return Start-PanelServer 'MANAGED' $false}
                        return 'Сервер остановлен. Проверьте последние сообщения о сохранении в консоли.'
                    }
                    Start-Sleep -Milliseconds 500
                }
                throw 'Сохранение длится больше пяти минут. Принудительного завершения не было.'
            }
            'diagnostics' {
                $s=Get-McSession
                $udp=$Core -in 'Bedrock','PocketMine-MP','PowerNukkitX'
                $proto=if($udp){'UDP'}else{'TCP'}
                $log=@("Minecraft $Version $Core","$ServerIP / $proto $ServerPort","Запуск $($Server.jar)$($Server.argFile)")
                if($Server.major){$log+=@("Java $($Server.major) — $Java","Лимит памяти $($Server.heap) ГБ")}
                if($Core -notin 'Velocity','BungeeCord','Waterfall'){$log+="Папка мира $LevelName"}
                if($s -and $s.Ready){
                    if($UseStatus){$reply=Get-McStatus $s.Address;$log+="Ответ сервера $($reply.version.name) • $($reply.players.online)/$($reply.players.max)"}
                    $null=Send-McRequest 'stats'
                    $log+='Результаты измерения см. в консоли.'
                }else {
                    $net=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
                    $listeners=if($udp){$net.GetActiveUdpListeners()}else{$net.GetActiveTcpListeners()}
                    $taken=$listeners|Where-Object Port -eq $ServerPort
                    if($taken){$log+='Порт занят.'}else{$log+='Порт свободен.'}
                    $log+=@(Read-PanelTail "$Root\logs\panel-launch.log" 5)
                    $log+=@(Read-PanelTail "$Root\logs\java-stderr.log" 6)
                }
                return $log -join [Environment]::NewLine
            }
            'acceptLicense' {
                if ($req.confirm -cne 'EULA') {throw 'Требуется подтверждение EULA.'}
                $lock=Enter-McLock
                try {Save-McText "$Root\eula.txt" ('eula=true'+[Environment]::NewLine)} finally {$lock.Dispose()}
                return 'Согласие с EULA сохранено.'
            }
            'javaInstall' {
                . "$PSScriptRoot\Wizard.ps1"
                $Server.java=WizardGetJava -Major ([int]$Server.major) -Install
                if(![IO.File]::Exists($Server.java)){throw 'Не удалось установить Java.'}
                Save-Registered $Server
                return "Java $($Server.major) готова."
            }
            'setHeap' {
                $heap=[int]$req.heap
                if([int]$Server.tuning.values.Min -gt $heap){throw 'Лимит ниже стартовой памяти режима.'}
                if ($heap -lt 1 -or $heap -gt 128){throw 'Лимит памяти от 1 до 128 ГБ.'}
                $lock=Enter-McLock
                try{
                    $descriptor="$Root\.craftpanel\engine.json"
                    $old=Read-MetaText $descriptor
                    if($old){
                        $config=$old|ConvertFrom-Json
                        if([int]$config.minHeap -gt $heap){throw "Лимит ниже стартовой памяти $($config.minHeap) ГБ."}
                        $config.heap=$heap
                        Save-McText $descriptor ($config|ConvertTo-Json -Depth 8 -Compress)
                    }
                    $Server.heap=$heap
                    try{Save-Registered $Server}catch{
                        if($old){Save-McText $descriptor $old}
                        throw
                    }
                }finally{$lock.Dispose()}
                return 'Лимит памяти сохранён.'
            }
            'switchWorld' {
                $next=[string]$req.world
                if ($req.confirm -cne $next -or !(Test-WorldName $next) -or $next -cnotin (Get-Inventory $Root).worlds){throw 'Выберите существующий мир.'}
                $lock=Enter-McLock
                try {
                    $raw=Read-MetaText "$Root\server.properties"
                    if($raw -notmatch '(?m)^level-name='){$raw+=[Environment]::NewLine+'level-name='}
                    $name=[regex]::Replace($next,'[^\x21-\x7e]',{param($m) '\u{0:x4}' -f [int][char]$m.Value})
                    if([IO.File]::Exists("$Root\server.properties")){[IO.File]::Copy("$Root\server.properties","$Root\backups\world-$([guid]::NewGuid().ToString('N')).properties")}
                    Save-McText "$Root\server.properties" ([regex]::Replace($raw,'(?m)^level-name=[^\r\n]*','level-name='+$name))
                }finally{$lock.Dispose()}
                return 'При следующем запуске загрузится выбранный мир.'
            }
        }
    }

    $confirm=[string]$req.confirm
    switch -Exact ($req.op) {
        'state' { return Get-PanelStatus }
        'catalog' { return Get-PanelCatalog }
        'schema' { return $Schema }
        'log' {
            $file=Get-PanelLogList | Where-Object Name -eq $req.name | Select-Object -First 1
            if (!$file) { throw 'Журнал не найден.' }
            return @{lines=@(Read-PanelTail $file.FullName 3500)}
        }
        'start' { return Start-PanelServer $req.mode ($req.local -eq $true) }
        {$_ -in 'stop','restart'} {
            $s=Get-McSession
            if (!$s -or $confirm -cne $s.Id) { throw 'Сеанс изменился. Обновите состояние и подтвердите заново.' }
            Set-PlannedStop $s
            $output=& "$ToolDir\STOP.ps1" *>&1 | Out-String
            Stop-LinkedNetwork
            if ($req.op -eq 'restart') {
                return Start-PanelServer $s.Mode ($s.Address -eq '127.0.0.1')
            }
            return $output.Trim()
        }
        'command' {
            $line=([string]$req.text).Trim().TrimStart('/').Trim()
            if (!$line -or $line.Length -gt 30000 -or $line -match '[\x00-\x1f]') { throw 'Нужна одна команда Minecraft до 30000 знаков.' }
            if ($line -match '^(?:minecraft:)?stop(?:\s|$)') { throw 'Для остановки используйте кнопку «Остановить».' }
            $current=Get-McSession
            if (!$current -or $current.Id -cne $req.session) { throw 'Сеанс изменился. Повторите команду.' }
            $null=Send-McRequest "console $line"
            return 'Команда отправлена. Ответ появится в консоли.'
        }
        {$_ -in 'stats','pause','progress'} {
            $null=Send-McRequest $req.op
            return 'Запрос отправлен. Ответ появится в консоли.'
        }
        'plan' { return Get-McPlan ([int]$req.radius) }
        {$_ -in 'generate','continue'} {
            $dim=[string]$req.dim
            if ($dim -cnotin 'overworld','the_nether','the_end') { throw 'Неизвестное измерение.' }
            if ($req.op -eq 'generate') {
                $radius=[int]$req.radius
                $plan=Get-McPlan $radius
                if ($plan.Free -lt $plan.Required) { throw 'Недостаточно места для генерации.' }
                if ($confirm -cne "YES $radius") { throw 'Подтвердите радиус.' }
                $null=Send-McRequest "generate $dim $radius"
            } else {
                if ($confirm -cne 'YES') { throw 'Требуется подтверждение.' }
                $null=Send-McRequest "continue $dim"
            }
            return 'Запрос передан Chunky. Проверьте результат в консоли.'
        }
        {$_ -in 'settings','profile'} { return Save-PanelOptions $req }
        'diagnostics' {
            $report=& "$ToolDir\Diagnostics.ps1" *>&1 | Out-String -Width 140
            return $report.Trim()
        }
        {$_ -in 'reset','check','update'} {
            $answers=[Collections.Generic.Queue[string]]::new()
            function Read-Host([string]$Prompt) {
                if (!$answers.Count) { throw 'Неожиданный запрос. Проверьте скрипт обслуживания.' }
                return $answers.Dequeue()
            }
            $global:LASTEXITCODE=0
            if ($req.op -eq 'reset') {
                if ($confirm -cne 'RESET') { throw 'Введите RESET для замены мира.' }
                $seed=([string]$req.seed).Trim()
                if ($seed.Length -gt 128 -or $seed -match '[\x00-\x1f]') { throw 'Проверьте сид.' }
                if ($seed) { $answers.Enqueue('2'); $answers.Enqueue($seed) } else { $answers.Enqueue('1') }
                $answers.Enqueue('RESET')
                $report=& "$ToolDir\RegenerateWorld.ps1" *>&1 | Out-String
                if ($LASTEXITCODE -eq 1) { throw $report.Trim() }
            } elseif ($req.op -eq 'check') {
                $report=& "$ToolDir\Update.ps1" -CheckOnly *>&1 | Out-String
            } else {
                if ($confirm -cne 'YES') { throw 'Введите YES для обновления.' }
                $answers.Enqueue('YES')
                $report=& "$ToolDir\Update.ps1" *>&1 | Out-String
            }
            return $report.Trim()
        }
        default { throw 'Неизвестная операция.' }
    }
}
while ($null -ne ($raw=[Console]::ReadLine())) {
    try {
        # .NET Framework can prefix redirected stdin with the console's UTF-8 BOM.
        $request=$raw.TrimStart([char]0xfeff) | ConvertFrom-Json
        $data=Invoke-PanelOperation $request
        $out=@{ok=$true;data=$data}
    } catch { Write-PanelError $request.op $_; $out=@{ok=$false;error=$_.Exception.Message} }
    [Console]::WriteLine((ConvertTo-Json -InputObject $out -Depth 24 -Compress))
}
