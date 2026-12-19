param([switch]$DeferredContext)
$ErrorActionPreference = 'Stop'
Import-Module Microsoft.PowerShell.Utility -ErrorAction Stop
Import-Module Microsoft.PowerShell.Management -ErrorAction Stop
# Dot-source for a fresh request scope even when the bridge stays alive.
function Initialize-McContext {
    $Root = $env:CRAFT_PATH
    if (!$Root) { throw "Server path missing" }
    $State = Join-Path $Root 'state'
    $Java = Join-Path $Root 'runtime\jdk-25.0.5.1+2\bin\java.exe'
    $script:Latest = Join-Path $Root 'logs\latest.log'
    $SessionFile = Join-Path $State 'session.json'
    $Utf = [Text.UTF8Encoding]::new($false)
    $script:RuleName = 'Minecraft264-Radmin-Java25'
    $script:Profiles = @{
        BALANCED = @{View=32; Sim=8; Heap=6; Cpu=8; Lod=64; Threads=2; Ratio='0.65'; Rate=5; Speed=350; Total=1400}
        PERFORMANCE = @{View=32; Sim=6; Heap=6; Cpu=8; Lod=64; Threads=1; Ratio='0.50'; Rate=2; Speed=250; Total=900}
        ULTRA_DISTANCE = @{View=32; Sim=8; Heap=8; Cpu=10; Lod=96; Threads=3; Ratio='0.70'; Rate=8; Speed=500; Total=2000}
    }
    if ($env:CRAFT_MODE -eq 'managed') {
        $State="$Root\.craftpanel"; $SessionFile="$State\session.json";$Java=$Server.java
        $ProfileLimits=@{}
    } else {
        . "$PSScriptRoot\PanelProfiles.ps1"
        $ServerPort=25565;$LevelName='world'
    }
}
if (!$DeferredContext) { . Initialize-McContext }
function New-ConsoleLog([string]$name) {
    $file=Join-Path "$Root\logs" $name
    if([IO.File]::Exists($file)){
        if([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint){throw 'Ссылка вместо журнала.'}
        [IO.File]::Delete($file)
    }
    return [IO.FileStream]::new($file,'CreateNew','Write','ReadWrite',1)
}
function Initialize-McFolder {
    foreach ($n in (Split-Path -Leaf $State),'logs','backups') {
        $p = Join-Path $Root $n
        if (![IO.Directory]::Exists($p)) { $null = [IO.Directory]::CreateDirectory($p) }
        if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) { throw "Ссылка вместо папки $p" }
    }
}
function Save-McText([string]$Path, [string]$Value) {
    $tmp = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($tmp,$Value,$Utf)
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($tmp,$Path) }
}
function Get-McFree {
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root)).AvailableFreeSpace
}
function Get-McIp {
    $cards = @(Get-NetAdapter -ErrorAction Stop | Where-Object {
        $_.InterfaceDescription -eq 'Famatech Radmin VPN Ethernet Adapter' -and $_.Status -eq 'Up'
    })
    if ($cards.Count -eq 1) {
        $ips = @(Get-NetIPAddress -InterfaceIndex $cards[0].ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.AddressState -eq 'Preferred' -and $_.IPAddress -like '26.*' -and $_.PrefixLength -eq 8 })
        if ($ips.Count -eq 1) { return $ips[0].IPAddress }
    }
    return '127.0.0.1'
}
function Get-McSession {
    if (![IO.File]::Exists($SessionFile)) { return }
    $record = [IO.File]::ReadAllText($SessionFile) | ConvertFrom-Json
    if ($record.Id -notmatch '^[a-f0-9]{32}$') { throw 'Повреждён идентификатор запуска.' }
    $jproc = Get-Process -Id $record.JavaPid -ErrorAction SilentlyContinue
    # Windows can hide the executable path of an elevated process.
    $appName=switch($Server.core){'Bedrock'{'bedrock_server'} 'PocketMine-MP'{'php'} default{'java'}}
    if ($jproc -and $jproc.ProcessName -eq $appName -and (!$jproc.Path -or $jproc.Path -eq $Java) -and
        $jproc.StartTime.ToUniversalTime().Ticks.ToString() -eq $record.Start) {
        return $record
    }
}
function Test-McManager($Record) {
    if (!$Record.ManagerPid) { return $false }
    $controller = Get-Process -Id $Record.ManagerPid -ErrorAction SilentlyContinue
    return ($controller -and $controller.StartTime.ToUniversalTime().Ticks.ToString() -eq $Record.ManagerStart)
}
function Enter-McLock {
    Initialize-McFolder
    try { $h = [IO.File]::Open("$State\server.lock",'OpenOrCreate','ReadWrite','None') }
    catch { throw 'Сервер уже работает или занят обслуживанием. Второй запуск отменён.' }
    try {
        $running = Get-McSession
        if ($running) { throw "Сервер PID $($running.JavaPid) ещё работает. Проверьте DIAGNOSTICS.bat и дождитесь завершения Java." }
        $ipProps=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
        $udp=$Server.core -in 'Bedrock','PocketMine-MP','PowerNukkitX'
        $listeners=if ($udp){$ipProps.GetActiveUdpListeners()}else{$ipProps.GetActiveTcpListeners()}
        if ($listeners | Where-Object Port -eq $ServerPort) { throw "Порт $ServerPort занят. Чужой процесс оставлен без изменений." }
        $worldLock = Join-Path $Root "$LevelName\session.lock"
        if ([IO.File]::Exists($worldLock)) { [IO.File]::Open($worldLock,'Open','ReadWrite','None').Dispose() }
        return $h
    } catch { $h.Dispose(); throw }
}
function Send-McRequest([string]$Text) {
    $s = Get-McSession
    if (!$s) { throw 'Сервер не запущен через START.' }
    if (!(Test-McManager $s)) { throw "Окно управления закрыто. Дождитесь сохранения мира и проверьте DIAGNOSTICS.bat. PID $($s.JavaPid)." }
    if (!$s.Ready -and $Text -ne 'stop') { throw 'Идёт запуск. Дождитесь сообщения о готовности.' }
    $request = "$State\$($s.Id)-$([guid]::NewGuid().ToString('N')).req"
    Save-McText $request $Text
    for ($i=0; $i -lt 600; $i++) {
        if ([IO.File]::Exists("$request.reply")) {
            $answer = [IO.File]::ReadAllText("$request.reply")
            [IO.File]::Delete("$request.reply")
            if ($answer -ne 'OK') { throw $answer }
            return $s
        }
        if ($i % 5 -eq 4 -and !(Test-McManager $s) -and ![IO.File]::Exists("$request.reply")) {
            throw 'Окно управления закрылось. Проверьте завершение сохранения в logs\latest.log.'
        }
        Start-Sleep -Milliseconds 200
    }
    throw 'Нет подтверждения за 120 с. Проверьте окно сервера и logs\latest.log. Принудительной остановки не было.'
}
function Get-McPlan([int]$Radius) {
    if ($Radius -lt 16 -or $Radius -gt 1000000) { throw 'Допустим радиус от 16 до 1 000 000 блоков.' }
    $chunks = [math]::Ceiling([math]::PI * [math]::Pow($Radius/16.0,2))
    $reserve = [math]::Ceiling($chunks*64KB*1.10 + 256MB)
    $used = (Get-ChildItem -LiteralPath "$Root\world" -File -Recurse | Measure-Object -Property Length -Sum).Sum
    [pscustomobject]@{Radius=$Radius; Chunks=$chunks; Low=$chunks*16KB; High=$reserve;
        MinHours=$chunks/120/3600; MaxHours=$chunks/30/3600; Required=20GB+2*$reserve+$used+512MB; Free=Get-McFree}
}
