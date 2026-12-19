param([switch]$FunctionsOnly,[switch]$DeferredContext)
. "$PSScriptRoot\Common.ps1" -DeferredContext:$DeferredContext
function Read-StatusInt($stream) {
    $v=0
    for ($i=0; $i -lt 5; $i++) {
        $b=$stream.ReadByte()
        if ($b -lt 0) { throw 'Сервер закрыл соединение.' }
        $v=$v -bor (($b -band 127) -shl (7*$i))
        if ($b -lt 128) {return $v}
    }
    throw 'Некорректный VarInt.'
}
function Get-McStatus([string]$ip) {
    $parsed=[Net.IPAddress]::Parse($ip)
    $c=[Net.Sockets.TcpClient]::new($parsed.AddressFamily)
    try {
        $c.ReceiveTimeout=4000
        $c.SendTimeout=4000
        if (!$c.ConnectAsync($parsed,$ServerPort).Wait(4000)) {throw 'Тайм-аут TCP.'}
        $stream=$c.GetStream()
        $name=[Text.Encoding]::ASCII.GetBytes($ip)
        # 26.4, protocol 778, destination port 25565, status handshake and request
        [byte[]]$hello=@(0,138,6,$name.Length)+$name+@(($ServerPort -shr 8),($ServerPort -band 255),1)
        [byte[]]$data=@($hello.Length)+$hello+@(1,0)
        $stream.Write($data,0,$data.Length)
        $len=Read-StatusInt $stream
        if ($len -lt 3 -or $len -gt 1048576 -or (Read-StatusInt $stream) -ne 0) {throw 'Неверный ответ статуса Minecraft.'}
        $size=Read-StatusInt $stream
        if ($size -le 0 -or $size -ge $len) {throw 'Неверная длина статуса.'}
        $buf=[byte[]]::new($size)
        for ($offset=0; $offset -lt $size;) {
            $got=$stream.Read($buf,$offset,$size-$offset)
            if (!$got) { throw 'Ответ прерван.' }
            $offset+=$got
        }
        return $Utf.GetString($buf) | ConvertFrom-Json
    } finally { $c.Dispose() }
}
if ($FunctionsOnly -or $DeferredContext) { return }
$ip=Get-McIp
$mem=(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1KB
Write-Information -InformationAction Continue -MessageData ('Свободно ОЗУ {0:N1} ГиБ, диск {1:N1} ГиБ.' -f ($mem/1GB),((Get-McFree)/1GB))
Write-Information -InformationAction Continue -MessageData "Адрес следующего запуска $($ip):25565"
Get-NetFirewallProfile -PolicyStore ActiveStore | Format-Table Name,Enabled,DefaultInboundAction
$fw=Get-NetFirewallRule -Name $RuleName -PolicyStore ActiveStore -ErrorAction SilentlyContinue
if ($fw) {
    $address=$fw | Get-NetFirewallAddressFilter
    $port=$fw | Get-NetFirewallPortFilter
    $ifname=($fw | Get-NetFirewallInterfaceFilter).InterfaceAlias
    $binary=($fw | Get-NetFirewallApplicationFilter).Program
    Write-Information -InformationAction Continue -MessageData "Правило Windows   $ifname   $($address.LocalAddress)   $($address.RemoteAddress)   $($port.Protocol) $($port.LocalPort)"
    if ($fw.Enabled -ne 'True' -or $fw.Action -ne 'Allow' -or $fw.Direction -ne 'Inbound' -or $address.LocalAddress -ne $ip -or $binary -ne $Java -or $port.LocalPort -ne 25565 -or $port.Protocol -ne 'TCP' -or $address.RemoteAddress -notin '26.0.0.0/8','26.0.0.0/255.0.0.0' -or $ifname -ne (Get-NetAdapter | Where-Object InterfaceDescription -eq 'Famatech Radmin VPN Ethernet Adapter').Name) {
        Write-Warning 'Правило не соответствует текущей конфигурации. Проверьте Radmin и FIREWALL_RADMIN.bat.'
    }
} else { Write-Warning 'Нет правила для Radmin. Проверьте FIREWALL_RADMIN.bat.' }
$s=Get-McSession
if (!$s) {
    if (Get-NetTCPConnection -State Listen -LocalPort 25565 -ErrorAction SilentlyContinue) {
        Write-Warning 'Порт 25565 занят без подтверждённой сессии. Проверьте процесс перед запуском.'
    } else { Write-Information -InformationAction Continue -MessageData 'Управляемый сервер остановлен.' }
    return
}
$addr=$s.Address
if ($addr -ne '127.0.0.1' -and $addr -ne $ip) { throw 'Адрес Radmin сменился. Выполните штатный перезапуск.' }
Write-Information -InformationAction Continue -MessageData "Профиль $($s.Mode)    $($addr):25565    PID $($s.JavaPid)"
$managed=Test-McManager $s
if (!$managed) { Write-Warning 'Окно управления закрыто. Java ещё работает. Проверьте сохранение мира в logs\latest.log.' }
$l=@(Get-NetTCPConnection -State Listen -LocalPort 25565 -OwningProcess $s.JavaPid -ErrorAction SilentlyContinue)
if (!$l.Count) { Write-Information -InformationAction Continue -MessageData 'Java запускается или завершает работу. Порт закрыт.'; return }
if ($l.Count -ne 1 -or $l[0].LocalAddress -ne $addr) { throw 'Неверная привязка порта.' }
$reply=Get-McStatus $addr
Write-Information -InformationAction Continue -MessageData "Локальный запрос Minecraft   $($reply.version.name)   протокол $($reply.version.protocol)   онлайн $($reply.players.online)/$($reply.players.max)"
if ($reply.version.protocol -ne 778) { throw 'Ожидался протокол версии 26.4.' }
$proc=Get-Process -Id $s.JavaPid
Write-Information -InformationAction Continue -MessageData ('Рабочий набор Java {0:N0} МиБ' -f ($proc.WorkingSet64/1MB))
if (!$managed -or !$s.Ready) { return }
$null=Send-McRequest 'stats'
Start-Sleep -Seconds 2
Get-Content -LiteralPath $Latest -Tail 50 -Encoding UTF8 | Select-String 'Average time per tick|Percentiles:|TPS from|Tick durations|[0-9]\.[0-9]+/|[0-9]\.[0-9]+, |CPU usage|% +\((system|process)\)' |
    Select-Object -Last 9 | ForEach-Object { Write-Information -InformationAction Continue -MessageData ($_.Line -replace '^.*?System chat: ','') }
Write-Information -InformationAction Continue -MessageData 'Проверка с этого ПК не подтверждает соединение с другого компьютера.'
