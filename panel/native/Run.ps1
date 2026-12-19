param(
    [ValidateSet('BALANCED','PERFORMANCE','ULTRA_DISTANCE','TUNED')][string]$Mode = 'BALANCED',
    [switch]$Local
)
. "$PSScriptRoot\Common.ps1"
function Set-McOption {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$File, [hashtable]$Pairs, [switch]$Toml)
    if (!$PSCmdlet.ShouldProcess($File,'Записать профиль')) { throw 'Запись профиля отменена.' }
    $data = [IO.File]::ReadAllText($File)
    if (!$Toml -and $data -notmatch '(?m)^level-name=world\r?$') { throw 'Проверка имени мира не пройдена. Ожидался world.' }
    foreach ($key in $Pairs.Keys) {
        $pattern = '(?m)^([ \t]*' + [regex]::Escape($key) + '[ \t]*=[ \t]*)[^\r\n]*'
        $count = [regex]::Matches($data,$pattern).Count
        if ($count -gt 1 -or ($Toml -and !$count)) { throw "Новая или неоднозначная настройка $key, проверьте $File." }
        if ($count) { $data = [regex]::Replace($data,$pattern,('${1}' + $Pairs[$key])) }
        else { $data += [Environment]::NewLine + "$key=$($Pairs[$key])" + [Environment]::NewLine }
    }
    Save-McText $File $data
}
function Send-LocalCommand([string]$Line) {
    $commandBytes=$Utf.GetBytes($Line+[Environment]::NewLine)
    $j.StandardInput.BaseStream.Write($commandBytes,0,$commandBytes.Length)
    $j.StandardInput.Flush()
}
function Invoke-McRequest([string]$Line) {
    if ($script:Stopping) { throw 'Сервер уже останавливается.' }
    switch -Regex ($Line) {
        '^stop$' {
            Send-LocalCommand 'chunky pause'
            Send-LocalCommand 'save-all flush'
            Send-LocalCommand 'stop'
            $script:Stopping = $true
            Write-Information -InformationAction Continue -MessageData 'Сохранение и завершение работы. Дождитесь выхода Java.'
        }
        '^console ([^\r\n\x00]{1,30000})\z' { Send-LocalCommand $Matches[1] }
        '^stats$' {
            Send-LocalCommand 'list'
            Send-LocalCommand 'tick query'
            Send-LocalCommand 'spark tps'
        }
        '^pause$' { Send-LocalCommand 'chunky pause' }
        '^progress$' { Send-LocalCommand 'chunky progress' }
        '^continue (overworld|the_nether|the_end)$' {
            if ((Get-McFree) -lt 24GB) { throw 'Мало места для продолжения.' }
            Send-LocalCommand "chunky continue minecraft:$($matches[1])"
        }
        '^generate (overworld|the_nether|the_end) ([0-9]{1,7})$' {
            $dim = $matches[1]
            $radius = [int]$matches[2]
            $plan = Get-McPlan $radius
            if ($plan.Free -lt $plan.Required) { throw 'Недостаточно места для генерации и резервной копии.' }
            Send-LocalCommand "chunky start minecraft:$dim circle 0 0 $radius"
        }
        default { throw 'Неизвестный запрос.' }
    }
}
function Start-McProcess {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Mode, [switch]$Local)
    if (!$PSCmdlet.ShouldProcess($Root,"Запустить $Mode")) { return }
    if($Mode -eq 'TUNED'){
        . "$PSScriptRoot\..\Library.ps1"
        . "$PSScriptRoot\..\Performance.ps1"
        $Server=Get-Registered $env:CRAFT_SERVER
        if(!$Server.legacy -or $Server.path -ne $Root -or $Server.version -ne '26.4' -or !$Server.tuning){throw 'Проверьте выбранный режим Fabric 26.4.'}
        $p=ConvertTo-ModeValues $Server.tuning.values (Get-ModeFields $Server)
        $jvm=Get-TunedJvm $p 25 $p.Heap
    }else{
        $p = $Profiles[$Mode]
        $jvm="-Xms2G -Xmx$($p.Heap)G -XX:+UseZGC -XX:ActiveProcessorCount=$($p.Cpu)"
    }
    $ip = if ($Local) { '127.0.0.1' } else { Get-McIp }
    if ($ip -eq '127.0.0.1') { Write-Warning 'Локальный режим. Друзья подключиться не смогут.' }
    $memory = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1KB
    if ($memory -lt (($p.Heap+3)*1GB)) { throw "Для $Mode освободите до $($p.Heap+3) ГиБ доступной памяти." }
    if ((Get-McFree) -lt 12GB) { throw 'На диске меньше 12 ГиБ. Освободите место перед запуском.' }
    if (!(Test-Path -LiteralPath $Java -PathType Leaf)) { throw 'Локальная Java 25 не найдена.' }
    if ((Get-FileHash -LiteralPath "$Root\server.jar" -Algorithm SHA256).Hash -ne '1B7108022D738AA558AE4834CC361F9FC0082F63B9D4962F21B191866E62465D') { throw 'server.jar не соответствует релизу Mojang 26.4.' }
    if (!(Select-String -Quiet -LiteralPath "$Root\eula.txt" -Pattern '^eula=true$')) { throw 'EULA не принята.' }
    if ((Test-Path -LiteralPath "$Root\state\update.pending")) { throw 'Не завершено обновление. Проверьте state\update.pending.' }
    Set-McOption "$Root\config\DistantHorizons.toml" @{
        maxGenerationRequestDistance=$p.Lod; maxSyncOnLoadRequestDistance=$p.Lod
        realTimeUpdateDistanceRadiusInChunks=$p.Lod; generationRequestRateLimit=$p.Rate
        syncOnLoadRateLimit=16; enableAdaptiveTransferSpeed='true'; playerBandwidthLimit=$p.Speed
        globalBandwidthLimit=$p.Total; numberOfThreads=$p.Threads; threadRunTimeRatio=('"'+$p.Ratio+'"')
        enableAutoUpdater='false'; enableSilentUpdates='false'; limitIfServerUnhealthy='true'
        pauseIfMovingQuickly='true'; generatorPlan='"SURFACE_THEN_CHUNKS"'; chunkGeneratorMode='"FEATURES"'
    } -Toml
    Set-McOption "$Root\server.properties" @{
        'server-ip'=$ip; 'server-port'=25565; 'view-distance'=$p.View; 'simulation-distance'=$p.Sim
        'enable-query'='false'; 'enable-rcon'='false'; 'enable-jmx-monitoring'='false'
        'management-server-enabled'='false'; 'log-ips'='false'; 'enable-legacy-status'='false'
        'enable-status'='true'; 'pause-when-empty-seconds'=-1; 'sync-chunk-writes'='true'
    }
    if (Select-String -Quiet -LiteralPath "$Root\server.properties" -Pattern '^online-mode=false$') {
        Write-Warning 'Проверка аккаунтов отключена. Любой участник общей сети может выбрать чужой ник. Не выдавайте OP.'
    }
    $argsJvm = "$jvm -Xlog:gc*,safepoint:file=logs/gc.log:time,uptime,level,tags:filecount=4,filesize=8M -cp tools\guard;fabric-server-launch.jar ServerConsole nogui"
    if (![IO.File]::Exists("$Root\tools\guard\ServerConsole.class")) { throw 'Отсутствует tools\guard\ServerConsole.class. Восстановите папку tools из копии.' }
    $info = [Diagnostics.ProcessStartInfo]::new($Java,$argsJvm)
    $info.WorkingDirectory = $Root
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $script:Stopping = $false
    $guid = [guid]::NewGuid().ToString('N')
    $j = $null
    $outStream = $null
    $errStream = $null
    $read = $null
    Write-Information -InformationAction Continue -MessageData "$Mode  |  Java 25 ($jvm)  |  Чанки $($p.View) / симуляция $($p.Sim) / LOD до $($p.Lod)"
    Write-Information -InformationAction Continue -MessageData "Запуск $($ip):25565. Не закрывайте окно. Для остановки используйте STOP.bat."
    try {
        $outStream = New-ConsoleLog 'console.log'
        $errStream = New-ConsoleLog 'java-stderr.log'
        $j = [Diagnostics.Process]::Start($info)
        $ot = $j.StandardOutput.BaseStream.CopyToAsync($outStream)
        $et = $j.StandardError.BaseStream.CopyToAsync($errStream)
        $session = [ordered]@{Id=$guid; JavaPid=$j.Id; Start=$j.StartTime.ToUniversalTime().Ticks.ToString()
            ManagerPid=$PID; ManagerStart=(Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks.ToString()
            Mode=$Mode; Address=$ip; Ready=$false}
        Save-McText $SessionFile ($session | ConvertTo-Json)
        $diskCheck = [datetime]::Now
        $safeMode = $false
        $keyboard = [Environment]::UserInteractive -and ![Console]::IsInputRedirected
        $promptLine = $null
        while (!$j.WaitForExit(250)) {
            # The dedicated server queues a stop requested while the world is loading.
            foreach ($request in [IO.Directory]::GetFiles($State,"$guid-*.req")) {
                $command=[IO.File]::ReadAllText($request)
                if (!$session.Ready -and $command -ne 'stop') { continue }
                $reply='OK'
                try { Invoke-McRequest $command } catch { $reply=$_.Exception.Message }
                Save-McText "$request.reply" $reply
                [IO.File]::Delete($request)
            }
            # The old log can still exist at startup. Wait for this JVM's listener before reading.
            if (!$session.Ready) {
                if ($script:Stopping) { continue }
                $listeners = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
                if (!($listeners | Where-Object { $_.Port -eq 25565 -and $_.Address.ToString() -eq $ip })) { continue }
                if (![IO.File]::Exists($Latest)) { continue }
                $tail = Get-Content -LiteralPath $Latest -Tail 200 -Encoding UTF8
                if (!($tail -match '\[Server thread/INFO\]: Done \([\d.,]+s\)!')) { continue }
                if (!(Get-NetTCPConnection -LocalAddress $ip -LocalPort 25565 -State Listen -OwningProcess $j.Id -ErrorAction SilentlyContinue)) { continue }
                $session.Ready = $true
                Save-McText $SessionFile ($session | ConvertTo-Json)
                Write-Information -InformationAction Continue -MessageData "ГОТОВО    $($ip):25565     T  показатели    P  пауза Chunky    Q  выход    /  команда"
                $read = [IO.StreamReader]::new([IO.File]::Open($Latest,'Open','Read',([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)), $Utf)
            }
            if ($read) {
                while ($null -ne ($entry = $read.ReadLine())) {
                    if ($entry -match 'System chat:|Average time per tick|logged in|joined|left the game|Saving |Stopping server|/ERROR|/FATAL|Can.t keep up|Preparing level|Starting Minecraft server on') {
                        Write-Information -InformationAction Continue -MessageData $entry
                    }
                }
            }
            if (!$session.Ready -or $script:Stopping) { continue }
            if ($keyboard -and !$script:Stopping) {
                try {
                    while ([Console]::KeyAvailable) {
                        $key=[Console]::ReadKey($true)
                        if ($null -ne $promptLine) {
                            if ($key.Key -eq 'Escape') { $promptLine=$null; $Host.UI.WriteLine() }
                            elseif ($key.Key -eq 'Enter') {
                                $Host.UI.WriteLine()
                                if ($promptLine.Trim() -eq 'stop') { Invoke-McRequest 'stop' }
                                elseif ($promptLine.Trim()) { Send-LocalCommand $promptLine.Trim() }
                                $promptLine=$null
                            }
                            elseif ($key.Key -eq 'Backspace' -and $promptLine.Length) {
                                $promptLine=$promptLine.Substring(0,$promptLine.Length-1)
                                $Host.UI.Write(([string][char]8 + " " + [char]8))
                            }
                            elseif (![char]::IsControl($key.KeyChar)) { $promptLine+=$key.KeyChar; $Host.UI.Write($key.KeyChar) }
                        } elseif ($key.KeyChar -eq '/') { $promptLine=''; $Host.UI.Write('/') }
                        elseif ($key.Key -eq 'Q') { Invoke-McRequest 'stop'; break }
                        elseif ($key.Key -eq 'T') { Invoke-McRequest 'stats' }
                        elseif ($key.Key -eq 'P') { Invoke-McRequest 'pause' }
                    }
                } catch { $keyboard=$false; Write-Warning $_.Exception.Message }
            }
            if ($diskCheck -le [datetime]::Now -and !$script:Stopping) {
                $diskCheck=[datetime]::Now.AddSeconds(15)
                $free=Get-McFree
                if ($free -lt 12GB) { Write-Warning 'Мало места. Останавливаю сервер.'; Invoke-McRequest 'stop' }
                elseif ($free -lt 20GB -and !$safeMode) { Invoke-McRequest 'pause'; $safeMode=$true; Write-Warning 'Меньше 20 ГиБ. Chunky приостановлен.' }
                elseif ($free -ge 20GB) { $safeMode=$false }
            }
        }
        $ot.Wait(); $et.Wait()
        if ($j.ExitCode -ne 0 -or (!$session.Ready -and !$script:Stopping)) {
            $outStream.Flush(); $errStream.Flush()
            Get-Content -LiteralPath "$Root\logs\console.log" -Encoding UTF8 -Tail 16 | Out-Host
            throw "Java завершилась до готовности или с ошибкой. Код $($j.ExitCode). См. logs\latest.log и logs\java-stderr.log."
        }
        Write-Information -InformationAction Continue -MessageData 'Java завершила работу.'
    } finally {
        if ($j -and !$j.HasExited) {
            try { Send-LocalCommand 'stop'; $null=$j.WaitForExit(90000) } catch { Write-Warning $_.Exception.Message }
        }
        if ($read) { $read.Dispose() }
        if ($outStream) { $outStream.Dispose() }
        if ($errStream) { $errStream.Dispose() }
        if ($j -and $j.HasExited -and [IO.File]::Exists($SessionFile)) { [IO.File]::Delete($SessionFile) }
        if ($j) { $j.Dispose() }
    }
}
try { $lock = Enter-McLock }
catch {
    $active = Get-McSession
    if (!$active) { throw }
    Write-Warning "Сервер уже запущен на $($active.Address):25565, PID $($active.JavaPid). Повторный запуск отменён."
    if (Test-McManager $active) { Write-Warning 'Для остановки используйте STOP.bat и дождитесь сохранения.' }
    else { Write-Warning 'Окно управления закрыто. Дождитесь завершения Java и проверьте DIAGNOSTICS.bat.' }
    exit 1
}
try { Start-McProcess -Mode $Mode -Local:$Local } finally { $lock.Dispose() }
