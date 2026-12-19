$ErrorActionPreference='Stop'
. "$PSScriptRoot\Library.ps1"
. "$PSScriptRoot\Options.ps1"
$Server=Get-Registered $env:CRAFT_SERVER
$Core=$Server.core
$isProxy=$Core -in 'Velocity','BungeeCord','Waterfall'
$isUdp=$Core -in 'Bedrock','PowerNukkitX','PocketMine-MP'
$isNative=$Core -in 'Bedrock','PocketMine-MP'
$Version=$Server.version
$Root=Assert-PlainPath $Server.path
if($Root -ne $env:CRAFT_PATH -or $Server.legacy){throw 'Папка сервера изменилась.'}
$text=Read-MetaText "$Root\server.properties"
$ServerPort=[int](Get-ServerProperty $text 'server-port' 25565)
if($isProxy){$ServerPort=[int]$Server.port}
$ServerIP=Get-ServerProperty $text 'server-ip' ''
if (!$ServerIP -or $ServerIP -in '0.0.0.0','::','localhost'){$ServerIP='127.0.0.1'}
$LevelName=Get-LevelName $text
. "$PSScriptRoot\native\Common.ps1"
function Send-GameLine([string]$line) {
    $b=$Utf.GetBytes($line+[Environment]::NewLine)
    $proc.StandardInput.BaseStream.Write($b,0,$b.Length)
    $proc.StandardInput.BaseStream.Flush()
}
function Start-GameServer {
    if ((Read-MetaText "$Root\eula.txt") -notmatch '(?m)^eula=true\s*$') {throw 'Перед запуском примите лицензию Minecraft EULA.'}
    if($isNative){
        $expected=if($Core -eq 'Bedrock'){"$Root\bedrock_server.exe"}else{"$Root\bin\php\php.exe"}
        if($Java -ne $expected -or ![IO.File]::Exists($expected)){throw "Отсутствует исполняемый файл $Core."}
        foreach($file in $expected,"$Root\bin","$Root\bin\php"){
            if((Test-Path -LiteralPath $file) -and ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint)){throw 'Ссылка вместо исполняемого файла.'}
        }
        if($Core -eq 'Bedrock'){
            $sig=Get-AuthenticodeSignature -LiteralPath $Java
            if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '^CN=Microsoft Corporation,'){throw 'Не удалось подтвердить подпись Microsoft.'}
        }
    }elseif (![IO.File]::Exists($Java) -or [IO.Path]::GetFileName($Java) -ne 'java.exe'){throw "Не найдена Java $($Server.major)."}
    if($ServerPort -lt 1 -or $ServerPort -gt 65535){throw 'Некорректный порт.'}
    $ip=[Net.IPAddress]::None
    if(![Net.IPAddress]::TryParse($ServerIP,[ref]$ip)){throw 'В server-ip укажите локальный IP-адрес или оставьте поле пустым.'}
    $heap=[int]$Server.heap
    if($heap -lt 1 -or $heap -gt 128){throw 'Проверьте выделенную память.'}
    $engine=Read-MetaText "$Root\.craftpanel\engine.json" | ConvertFrom-Json
    $min=[int]$engine.minHeap
    if($min -lt 0 -or $min -gt $heap){throw 'Стартовая память превышает лимит.'}
    $startMb=if($min){$min*1024}else{512}
    $options="-Xms$($startMb)M -Xmx$($heap)G -Dfile.encoding=UTF-8 "
    if($Server.tuning -and !$isProxy -and !$isUdp){
        . "$PSScriptRoot\Performance.ps1"
        $options=(Get-TunedJvm $Server.tuning.values $Server.major $heap)+' -Dfile.encoding=UTF-8 '
    }else{
        if($engine.gc -eq 'g1'){$options+='-XX:+UseG1GC '}
        if($engine.gc -eq 'zgc' -and [int]$Server.major -ge 16){$options+='-XX:+UseZGC '}
        if([int]$Server.major -ge 11 -and [int]$engine.cpu -in 1..128){$options+="-XX:ActiveProcessorCount=$([int]$engine.cpu) "}
    }
    if(!$isProxy -and !$isUdp){$options+=Get-GameLogOptions $Root $Version $Core $engine}
    if ($isNative){
        $target=if($Core -eq 'Bedrock'){'bedrock_server.exe'}else{'PocketMine-MP.phar'}
        $options=if($Core -eq 'Bedrock'){''}else{'-c "bin\php\php.ini" "PocketMine-MP.phar" --no-wizard --disable-ansi'}
    }elseif ($Server.argFile) {
        if ($Server.argFile -notmatch '^libraries/net/(?:minecraftforge/forge|neoforged/neoforge)/[a-zA-Z0-9._-]+/win_args\.txt$' -or $Server.argFile.Contains('..')) {throw 'Неверный файл запуска Forge.'}
        $target=$Server.argFile
        $options+='@'+$target+' nogui'
    } else {
        $target=$Server.jar
        if ($target -notmatch '^[\p{L}0-9_. +()-]+\.jar$'){throw 'Недопустимый путь к JAR.'}
        $options+='-jar "'+$target+'"'
        if(!$isProxy -and !$isUdp){$options+=' nogui'}
    }
    if(![IO.File]::Exists("$Root\$target") -or ([IO.File]::GetAttributes("$Root\$target") -band [IO.FileAttributes]::ReparsePoint)){throw "Проверьте файл $target"}
    $info=[Diagnostics.ProcessStartInfo]::new($Java,$options)
    $info.WorkingDirectory=$Root
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    foreach($k in 'JAVA_TOOL_OPTIONS','JDK_JAVA_OPTIONS','_JAVA_OPTIONS','CLASSPATH'){$info.EnvironmentVariables.Remove($k)}
    $guid=[guid]::NewGuid().ToString('N')
    $proc=$null;$stdout=$null;$stderr=$null
    try {
        $stdout=New-ConsoleLog 'console.log'
        $stderr=New-ConsoleLog 'java-stderr.log'
        $proc=[Diagnostics.Process]::Start($info)
        $ot=$proc.StandardOutput.BaseStream.CopyToAsync($stdout)
        $et=$proc.StandardError.BaseStream.CopyToAsync($stderr)
        $s=[ordered]@{Id=$guid;Start=$proc.StartTime.ToUniversalTime().Ticks.ToString();JavaPid=$proc.Id;ManagerPid=$PID
            ManagerStart=(Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks.ToString();Address=$ServerIP;Mode='MANAGED';Ready=$false}
        Save-McText $SessionFile ($s|ConvertTo-Json)
        $oldLogs=(!$isUdp -and !$isProxy -and (Get-GameBaseline $Version) -lt [version]'1.7')
        $saveCommand=if(!$isUdp -and !$isProxy -and (Get-GameBaseline $Version) -lt [version]'1.9'){'save-all'}else{'save-all flush'}
        $stopping=$false
        $nextCheck=[datetime]::Now
        while(!$proc.WaitForExit(220)){
            if(!$s.Ready -and !$stopping -and [datetime]::Now -ge $nextCheck){
                $nextCheck=[datetime]::Now.AddSeconds(1)
                $source="$Root\logs\console.log"
                if ([IO.File]::GetLastWriteTimeUtc($Latest) -ge $proc.StartTime.ToUniversalTime().AddSeconds(-1)){$source=$Latest}
                $tail=Get-Content -LiteralPath $source -Encoding UTF8 -Tail 120
                if($oldLogs){
                    # Old Vanilla logs to stderr and server.log in the server root.
                    $tail=@($tail)+@(Get-Content -LiteralPath "$Root\logs\java-stderr.log" -Encoding UTF8 -Tail 120)
                    $oldLog="$Root\server.log"
                    if([IO.File]::Exists($oldLog) -and !([IO.File]::GetAttributes($oldLog) -band [IO.FileAttributes]::ReparsePoint) -and
                       [IO.File]::GetLastWriteTimeUtc($oldLog) -ge $proc.StartTime.ToUniversalTime()){
                        $tail+=@(Get-Content -LiteralPath $oldLog -Encoding UTF8 -Tail 120)
                    }
                }
                $ready=$false
                if($isUdp){$ready=[bool](Get-NetUDPEndpoint -LocalPort $ServerPort -OwningProcess $proc.Id -ErrorAction SilentlyContinue)}
                elseif($isProxy -or ($tail -match 'Done \([\d.,]+n?s\)!')){$ready=[bool](Get-NetTCPConnection -LocalPort $ServerPort -State Listen -OwningProcess $proc.Id -ErrorAction SilentlyContinue)}
                if ($ready){
                    $s.Ready=$true
                    Save-McText $SessionFile ($s|ConvertTo-Json)
                    if([IO.File]::Exists("$Root\.craftpanel-pvp-off")){
                        Send-GameLine 'gamerule pvp false'
                        [IO.File]::Delete("$Root\.craftpanel-pvp-off")
                    }
                }
            }
            foreach($file in [IO.Directory]::GetFiles($State,"$guid-*.req")){
                $reply='OK'
                try{
                    $line=Read-MetaText $file
                    if($stopping){throw 'Идёт остановка.'}
                    if($line -eq 'stop'){
                        if($s.Ready -and !$isUdp -and !$isProxy){Send-GameLine $saveCommand}
                        if($isProxy -and $Core -ne 'Velocity'){Send-GameLine 'end'}else{Send-GameLine 'stop'}
                        $stopping=$true
                    } elseif(!$s.Ready){throw 'Сервер запускается.'}
                    elseif($line -match '^console ([^\r\n\x00]{1,30000})\z'){Send-GameLine $Matches[1]}
                    elseif($line -eq 'stats'){
                        if($isProxy){Send-GameLine 'glist'}else{Send-GameLine 'list'}
                        if(!$isUdp -and !$isProxy -and (Get-GameBaseline $Version) -ge [version]'1.20.3'){Send-GameLine 'tick query'}
                        if ($Core -in 'Paper','Purpur','Spigot','Folia'){Send-GameLine 'tps';Send-GameLine 'mspt'}
                        if(Get-ChildItem -LiteralPath "$Root\mods" -Filter 'spark*.jar' -ErrorAction SilentlyContinue){Send-GameLine 'spark tps'}
                    } else {throw 'Команда не поддерживается.'}
                }catch{$reply=$_.Exception.Message}
                Save-McText "$file.reply" $reply
                [IO.File]::Delete($file)
            }
        }
        $ot.Wait();$et.Wait()
        if($proc.ExitCode -ne 0 -or !$s.Ready){
            $detail=Get-Content "$Root\logs\java-stderr.log" -Tail 4 -Encoding UTF8
            if(!$detail){$detail=Get-Content "$Root\logs\console.log" -Tail 4 -Encoding UTF8}
            throw "$Core завершился с кодом $($proc.ExitCode). $detail"
        }
    } finally {
        if($proc -and !$proc.HasExited){try{if($isProxy -and $Core -ne 'Velocity'){Send-GameLine 'end'}else{Send-GameLine 'stop'}; $null=$proc.WaitForExit(90000)}catch{}}
        if($stdout){$stdout.Dispose()};if($stderr){$stderr.Dispose()}
        if($proc -and $proc.HasExited){[IO.File]::Delete($SessionFile)}
        if($proc){$proc.Dispose()}
    }
}
try {
    $guard=Enter-McLock
    try {
        if(Test-Path -LiteralPath "$State\update.pending"){throw 'Обслуживание не завершено. Проверьте .craftpanel\update.pending.'}
        Save-McText "$Root\logs\panel-launch.log" "Minecraft $Version $Core"
        Start-GameServer
    }
    finally{$guard.Dispose()}
} catch {
    Save-McText "$Root\logs\panel-launch.log" $_.Exception.Message
    exit 1
}
