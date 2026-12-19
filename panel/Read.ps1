function Test-ClassicPanelLog {
    return (!$Server.legacy -and $Core -notin 'Bedrock','PocketMine-MP','PowerNukkitX','Velocity','BungeeCord','Waterfall' -and (Get-GameBaseline $Version) -lt [version]'1.7')
}
function Get-ClassicPanelLog([datetime]$Since) {
    # Old Java writes to server.log or stderr. Ignore streams left over from an earlier launch.
    $fresh=$null
    foreach($path in "$Root\server.log","$Root\logs\java-stderr.log","$Root\logs\console.log"){
        $file=[IO.FileInfo]::new($path)
        if(!$file.Exists -or !$file.Length -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)){continue}
        # Managed creates console.log and java-stderr.log immediately before starting Java.
        if($file.Name -eq 'server.log' -and $file.LastWriteTimeUtc -lt $Since){continue}
        if(!$fresh -or $file.LastWriteTimeUtc -gt $fresh.LastWriteTimeUtc){$fresh=$file}
    }
    return $fresh.FullName
}
function Get-PanelLogList {
    $old=[IO.FileInfo]::new("$Root\server.log")
    $includeRoot=(Test-ClassicPanelLog) -and $old.Exists -and !($old.Attributes -band [IO.FileAttributes]::ReparsePoint)
    if($includeRoot){$old}
    if (![IO.Directory]::Exists("$Root\logs")) {return}
    Get-ChildItem -LiteralPath "$Root\logs" -File | Where-Object {
        $_.Name -match '^[\w.-]+\.log(?:\.gz|[.]\d+)?$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
            !($includeRoot -and $_.Name -eq 'server.log')
    } | Sort-Object LastWriteTime -Descending
}
function Read-PanelTail([string]$Path,[int]$Count=220) {
    if (![IO.File]::Exists($Path)) { return }
    $f=[IO.File]::Open($Path,'Open','Read',([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        $skip=$false
        if ($Path.EndsWith('.gz')) {
            if ($f.Length -gt 32MB) { throw 'Большой архив. Откройте его через папку журналов.' }
            $stream=[IO.Compression.GZipStream]::new($f,[IO.Compression.CompressionMode]::Decompress)
        } else {
            # Source-only runs and older hosts can still use the streaming reader.
            if ($null -eq $script:LogReader) {
                $hostFile=Join-Path $PSScriptRoot 'CraftPanel.exe'
                $script:LogReader=$false
                if ([IO.File]::Exists($hostFile)) {
                    $readerType=[Reflection.Assembly]::LoadFrom($hostFile).GetType('CraftPanelLog')
                    if ($readerType) { $script:LogReader=$readerType }
                }
            }
            if ($script:LogReader) { return $script:LogReader::Read($f,$Count) }
            if ($f.Length -gt 2MB) { $null=$f.Seek(-2MB,'End'); $skip=$true }
            $stream=$f
        }
        $r=[IO.StreamReader]::new($stream,$Utf,$true)
        try {
            if ($skip) { $null=$r.ReadLine() }
            $lines=[Collections.Generic.Queue[string]]::new()
            $size=0
            while ($null -ne ($line=$r.ReadLine())) {
                $size+=$line.Length
                if ($size -gt 32MB) { throw 'Журнал слишком большой. Откройте папку logs.' }
                if ($line.Length -gt 2500) { $line=$line.Substring(0,2500)+'…' }
                $lines.Enqueue($line)
                if ($lines.Count -gt $Count) { $null=$lines.Dequeue() }
            }
            foreach ($line in $lines) {
                ($line -replace '\x1b\[[0-9;]*m','' -replace '(?i)((?:token|password|secret|accesskey)\s*[=:]\s*)\S+','$1***')
            }
        } finally { $r.Dispose() }
    } finally { $f.Dispose() }
}
function Read-PanelNames([string]$Filename) {
    $file=Join-Path $Root $Filename
    if ([IO.File]::Exists($file)) {
        $json=[IO.File]::ReadAllText($file)
        if ($json) { foreach ($item in ($json | ConvertFrom-Json)) {
            if ($item.name -match '^[a-zA-Z0-9_]{1,16}$') { [string]$item.name }
        } }
    }
}
function Get-PanelOnline($Session,$Reply) {
    if (!$Reply -or !$Reply.players.online) { return }
    $names=@($Reply.players.sample | Where-Object { $_.name -match '^[a-zA-Z0-9_]{1,16}$' -and $_.id -ne '00000000-0000-0000-0000-000000000000' } | ForEach-Object { $_.name })
    if ($names.Count -eq $Reply.players.online) { return $names }
    $seen=@{}
    foreach ($line in (Read-PanelTail $Latest 3000)) {
        if ($line -match '^\[[\d:]+\] \[Server thread/INFO\]: (?:System chat: )?(\w{1,16})(?:\[.*\] logged in with entity id | joined the game$)') { $seen[$Matches[1]]=$true }
        elseif ($line -match '^\[[\d:]+\] \[Server thread/INFO\]: (?:System chat: )?(\w{1,16}) (?:left the game|lost connection:)') { $seen.Remove($Matches[1]) }
    }
    if ($seen.Count -eq $Reply.players.online) { return @($seen.Keys) }
    return $names
}
function Get-PanelStatus {
    # The monitor serializes requests. Never mix samples when switching servers.
    if ($null -eq $script:PanelSamples) { $script:PanelSamples=[ordered]@{} }
    $key=[string]$Server.id+'|'+$Root
    $sample=$script:PanelSamples[$key]
    if ($sample) { $script:PanelSamples.Remove($key) }
    else {
        if ($script:PanelSamples.Count -ge 4) { $script:PanelSamples.RemoveAt(0) }
        $sample=@{}
    }
    $script:PanelSamples[$key]=$sample
    $s=Get-McSession
    $props=Get-PanelProperties
    $managed=$false
    $ready=$false
    $uptime=0
    $ram=0
    $cpu=$null
    $msg=''
    $reply=$null
    $mode='PERFORMANCE'
    if ($s) {
        $mode=$s.Mode
        $managed=[bool](Test-McManager $s)
        $process=Get-Process -Id $s.JavaPid
        $ram=$process.WorkingSet64
        $now=[datetime]::UtcNow
        $uptime=[int]($now-$process.StartTime.ToUniversalTime()).TotalSeconds
        $elapsedCpu=$process.CPU
        if ($sample.id -eq $s.Id) {
            $delta=($now-$sample.time).TotalSeconds
            if ($delta -gt 0.1) { $cpu=[math]::Max(0,[math]::Round(($elapsedCpu-$sample.cpu)*100/$delta/[Environment]::ProcessorCount,1)) }
        }
        $sample.id=$s.Id; $sample.time=$now; $sample.cpu=$elapsedCpu
        if ($s.Ready -and !$Server.legacy -and !$UseStatus) { $ready=$true }
        elseif ($s.Ready) {
            try {
                $reply=Get-McStatus $s.Address
                $ready=$true
            } catch { $msg='Сервер пока не отвечает на запрос статуса.' }
        }
        if (!$managed) { $msg='Диспетчер закрыт. Проверьте сохранение мира в журнале.' }
        $ip=$s.Address
    } else {
        $sample.id=$null
        if (!$Server.legacy) { $ip=$ServerIP }
        elseif (!$script:PanelIp -or $script:NextIp -lt [datetime]::Now) {
            try { $script:PanelIp=Get-McIp } catch { $script:PanelIp='127.0.0.1'; $msg=$_.Exception.Message }
            $script:NextIp=[datetime]::Now.AddSeconds(45)
        }
        if ($Server.legacy) {$ip=$script:PanelIp}
    }
    $online=@(Get-PanelOnline $s $reply)
    $count=if(!$s){0}elseif($null -ne $reply.players.online){[int]$reply.players.online}else{$null}
    $logPath=if(!$UseStatus -and !$Server.legacy){"$Root\logs\console.log"}else{$Latest}
    if ($s -and !$s.Ready) { $logPath="$Root\logs\console.log" }
    if(Test-ClassicPanelLog){
        $since=if($s){$process.StartTime.ToUniversalTime()}else{[datetime]::MinValue}
        $logPath=Get-ClassicPanelLog $since
    }
    $logKey='empty'
    if ($logPath -and [IO.File]::Exists($logPath)) {
        $file=[IO.FileInfo]::new($logPath)
        $logKey=$logPath+'|'+$file.CreationTimeUtc.Ticks+'|'+$file.LastWriteTimeUtc.Ticks+'|'+$file.Length+'|'+$s.Id
    }
    if ($logKey -ne $sample.logKey) {
        $sample.log=@(Read-PanelTail $logPath 500)
        $sample.logKey=$logKey
    }
    $policy=Get-PanelPolicy
    try{$BackupRoot=Get-VaultFolder $policy;$list=@(Get-McBackup)}catch{$list=@();$msg=$_.Exception.Message}
    $pending=[IO.File]::Exists("$State\update.pending")
    if ($pending) { $msg='Есть незавершённая операция. Проверьте state\update.pending до запуска.' }
    $max=[int]$props.'max-players'
    if ($null -ne $reply.players.max) { $max=$reply.players.max }
    $lockBusy=$false
    if (!$s -and [IO.File]::Exists("$State\server.lock")) {
        try { [IO.File]::Open("$State\server.lock",'Open','Read','ReadWrite').Dispose() } catch { $lockBusy=$true }
    }
    return @{
        canUpdate=(!$Server.legacy -and !$Server.argFile -and $Core -notin 'Bedrock','PocketMine-MP','Banner','Waterfall','Magma','Bukkit');version=$Version; core=$Core; legacy=$Server.legacy; title=$Server.name; heap=$Server.heap; major=$Server.major; level=$LevelName
        canStart=([IO.File]::Exists([string]$Java)); eula=((Read-MetaText "$Root\eula.txt") -match '(?m)^eula=true\s*$')
        session=$s.Id; running=[bool]$s; ready=$ready; managed=$managed; busy=$lockBusy; mode=$mode
        address=$(if($ip.Contains(':')){'['+$ip+']:'+$ServerPort}else{$ip+':'+$ServerPort}); uptime=$uptime; javaPid=$s.JavaPid; ram=$ram; cpu=$cpu; free=Get-McFree
        canTune=(Test-PanelModes);canMobs=((Test-PanelModes) -and (Get-GameBaseline $Version) -ge [version]'1.13')
        tuning=$Server.tuning
        props=$props; profiles=$Profiles; limits=$ProfileLimits; message=$msg; pending=$pending
        online=$online; count=$count; max=$max; logFile=[IO.Path]::GetFileName([string]$logPath)
        known=@(Read-PanelNames 'usercache.json'); ops=@(Read-PanelNames 'ops.json')
        bans=@(Read-PanelNames 'banned-players.json'); whitelist=@(Read-PanelNames 'whitelist.json')
        log=$sample.log; copies=$list.Count
    }
}
function Get-PanelCatalog {
    $policy=Get-PanelPolicy
    $vaultError=''
    try{$BackupRoot=Get-VaultFolder $policy}catch{$BackupRoot='';$vaultError=$_.Exception.Message}
    return @{
        policy=$policy;storage=$BackupRoot;storageError=$vaultError;scheduleLog=@(Read-PanelTail "$(Get-PolicyPath).log" 16)
        inventory=Get-Inventory $Root
        mods=@(if ([IO.Directory]::Exists("$Root\mods")){Get-ChildItem -LiteralPath "$Root\mods" -File -Filter '*.jar' | Sort-Object Name | ForEach-Object { @{name=$_.Name; size=$_.Length} }})
        logs=@(Get-PanelLogList | ForEach-Object { @{name=$_.Name; size=$_.Length} })
        backups=@(Get-McBackup | ForEach-Object { @{name=$_.Name; size=$_.Length; date=$_.LastWriteTime.ToString('dd.MM.yyyy HH:mm'); hash=[IO.File]::Exists($_.FullName+'.sha256')} })
        world=[IO.File]::Exists("$Root\$LevelName\level.dat")
        java=[IO.File]::Exists($Java)
        location=$Root
    }
}
