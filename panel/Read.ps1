function Get-PanelLogList {
    if (![IO.Directory]::Exists("$Root\logs")) {return}
    Get-ChildItem -LiteralPath "$Root\logs" -File | Where-Object {
        $_.Name -match '^[\w.-]+\.log(?:\.gz|[.]\d+)?$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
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
        if ($script:SampleId -eq $s.Id) {
            $delta=($now-$script:SampleTime).TotalSeconds
            if ($delta -gt 0.1) { $cpu=[math]::Max(0,[math]::Round(($process.CPU-$script:SampleCpu)*100/$delta/[Environment]::ProcessorCount,1)) }
        }
        $script:SampleId=$s.Id; $script:SampleTime=$now; $script:SampleCpu=$process.CPU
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
        if (!$Server.legacy) { $ip=$ServerIP }
        elseif (!$script:PanelIp -or $script:NextIp -lt [datetime]::Now) {
            try { $script:PanelIp=Get-McIp } catch { $script:PanelIp='127.0.0.1'; $msg=$_.Exception.Message }
            $script:NextIp=[datetime]::Now.AddSeconds(45)
        }
        if ($Server.legacy) {$ip=$script:PanelIp}
    }
    $online=@(Get-PanelOnline $s $reply)
    $logPath=if(!$UseStatus -and !$Server.legacy){"$Root\logs\console.log"}else{$Latest}
    if ($s -and !$s.Ready) { $logPath="$Root\logs\console.log" }
    $logKey='empty'
    if ([IO.File]::Exists($logPath)) { $logKey=$logPath+[IO.File]::GetLastWriteTimeUtc($logPath).Ticks }
    if ($logKey -ne $script:LastLogKey) {
        $script:LastLog=@(Read-PanelTail $logPath 500)
        $script:LastLogKey=$logKey
    }
    $policy=Get-PanelPolicy
    try{$BackupRoot=Get-VaultFolder $policy;$list=@(Get-McBackup)}catch{$list=@();$msg=$_.Exception.Message}
    $pending=[IO.File]::Exists("$State\update.pending")
    if ($pending) { $msg='Есть незавершённая операция. Проверьте state\update.pending до запуска.' }
    $max=[int]$props.'max-players'
    if ($reply) { $max=$reply.players.max }
    $lockBusy=$false
    if (!$s -and [IO.File]::Exists("$State\server.lock")) {
        try { [IO.File]::Open("$State\server.lock",'Open','Read','ReadWrite').Dispose() } catch { $lockBusy=$true }
    }
    return @{
        canUpdate=(!$Server.legacy -and !$Server.argFile -and $Core -notin 'Bedrock','PocketMine-MP','Banner','Waterfall','Magma','Bukkit');version=$Version; core=$Core; legacy=$Server.legacy; title=$Server.name; heap=$Server.heap; major=$Server.major; level=$LevelName
        canStart=([IO.File]::Exists([string]$Java)); eula=((Read-MetaText "$Root\eula.txt") -match '(?m)^eula=true\s*$')
        session=$s.Id; running=[bool]$s; ready=$ready; managed=$managed; busy=$lockBusy; mode=$mode
        address=$(if($ip.Contains(':')){'['+$ip+']:'+$ServerPort}else{$ip+':'+$ServerPort}); uptime=$uptime; javaPid=$s.JavaPid; ram=$ram; cpu=$cpu; free=Get-McFree
        props=$props; profiles=$Profiles; limits=$ProfileLimits; message=$msg; pending=$pending
        online=$online; count=[int]$reply.players.online; max=$max
        known=@(Read-PanelNames 'usercache.json'); ops=@(Read-PanelNames 'ops.json')
        bans=@(Read-PanelNames 'banned-players.json'); whitelist=@(Read-PanelNames 'whitelist.json')
        log=$script:LastLog; copies=$list.Count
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
