# Local game status. Only a verified listener of this exact server may receive the probe.
# External diagnostics are opt-in and handled separately by Test-NetExternal.
function Get-GameListener($session,[int]$port,[string]$target) {
    if(!$session -or !$session.JavaPid -or $port -lt 1 -or $port -gt 65535){return $false}
    $ip=[ipaddress]::Parse($target)
    if(![ipaddress]::IsLoopback($ip) -and $target -notin @((Get-NetInterfaces).ip)){return $false}
    $allowed=@($target,'::')
    if($ip.AddressFamily -eq 'InterNetwork'){$allowed+='0.0.0.0'}
    $listeners=if($NetProtocol -eq 'udp'){
        Get-NetUDPEndpoint -LocalPort $port -OwningProcess $session.JavaPid -ErrorAction SilentlyContinue
    }else{
        Get-NetTCPConnection -LocalPort $port -State Listen -OwningProcess $session.JavaPid -ErrorAction SilentlyContinue
    }
    return [bool]($listeners|Where-Object {$_.LocalAddress -in $allowed})
}

function Get-BedrockReply([string]$target,[int]$port){
    # RakNet UnconnectedPing -> UnconnectedPong. Validate both timestamp and magic.
    $ip=[ipaddress]::Parse($target)
    $socket=[Net.Sockets.UdpClient]::new($ip.AddressFamily)
    try{
        $socket.Connect($ip,$port)
        $socket.Client.ReceiveTimeout=1700
        $socket.Client.SendTimeout=1000
        $sender=[Net.IPEndPoint]::new($ip,0)
        $stamp=[BitConverter]::GetBytes([Net.IPAddress]::HostToNetworkOrder([datetimeoffset]::UtcNow.ToUnixTimeMilliseconds()))
        $magic=[byte[]]@(0,255,255,0,254,254,254,254,253,253,253,253,18,52,86,120)
        $guid=[guid]::NewGuid().ToByteArray()
        [byte[]]$packet=@(1)+$stamp+$magic+$guid[0..7]
        $null=$socket.Send($packet,$packet.Length)
        [byte[]]$reply=$socket.Receive([ref]$sender)
        if($reply.Length -lt 40 -or $reply[0] -ne 28 -or [BitConverter]::ToString($reply,1,8) -ne [BitConverter]::ToString($stamp) -or
            [BitConverter]::ToString($reply,17,16) -ne [BitConverter]::ToString($magic)){throw 'Неверный ответ RakNet.'}
        $len=256*[int]$reply[33]+$reply[34]
        if($len -ne $reply.Length-35 -or $len -gt 4096){throw 'Неверная длина ответа Bedrock.'}
        $parts=$Utf.GetString($reply,35,$len).Split(';')
        if($parts.Length -lt 6 -or $parts[0] -notin 'MCPE','MCEE' -or $parts[2] -notmatch '^\d+$'){throw 'Неизвестный ответ Bedrock.'}
        return $parts[3]
    }finally{$socket.Dispose()}
}

function Get-LocalGameCheck($session,$target,$bound) {
    $result=@{state='stopped';message='Сервер остановлен. Запустите его для проверки.';time=Get-Date -Format 'HH:mm:ss'}
    if(!$session){
        if(@($bound).Count){$result.state='conflict';$result.message='Порт занят другим процессом. Выберите свободный порт или остановите этот процесс.'}
        return $result
    }
    if(!$session.Ready){$result.state='starting';$result.message='Сервер запускается. Повторите проверку после загрузки.';return $result}
    if(!(Get-GameListener $session $ServerPort $target)){
        $result.state='conflict';$result.message='Процесс сервера не слушает указанный адрес и порт. Проверьте привязку.'
        return $result
    }
    if($NetProtocol -eq 'tcp' -and (Get-ServerProperty (Read-MetaText "$Root\server.properties") 'enable-status' 'true') -eq 'false'){
        $result.state='disabled';$result.message='Порт принадлежит серверу. Ответ на запрос статуса отключён в server.properties.'
        return $result
    }
    $sw=[Diagnostics.Stopwatch]::StartNew()
    try{
        if($NetProtocol -eq 'udp'){$edition='Bedrock';$release=Get-BedrockReply $target $ServerPort}
        else{$edition='Java';$release=(Get-McStatus $target).version.name}
        if(!$release -or $release -isnot [string]){throw 'Нет версии.'}
        $result.state='ready'
        $result.message="Minecraft $edition отвечает на этом ПК"
        $result.elapsed=[long]$sw.ElapsedMilliseconds
        $clean=($release -replace '[\x00-\x1f]',' ').Trim()
        $result.version=$clean.Substring(0,[Math]::Min(64,$clean.Length))
    }catch{
        $result.state='timeout';$result.message='Порт принадлежит серверу, но Minecraft не ответил на запрос статуса. Проверьте журнал и настройки сервера.'
    }
    return $result
}

function Get-NetCandidates($cfg,$public,$live,[int]$port6){
    # Do not advertise home addresses when using an intermediary. A NAT-PMP router
    # may have assigned a different port, so only the live response is valid.
    if($live.address -and $live.method -eq $cfg.method -and $live.phase -eq 'active'){$live.address}
    if($cfg.method -eq 'direct'){
        if($public.v4){Get-NetFormat $public.v4 $cfg.remote}
        if($public.v6 -and $port6){Get-NetFormat $public.v6 $port6}
    }
    if($cfg.method -in 'direct','external' -and $cfg.domain){Get-NetFormat $cfg.domain $cfg.remote}
    if($cfg.method -in 'frp','ssh' -and $cfg.domain -and $live.phase -eq 'active'){Get-NetFormat $cfg.domain $cfg.remote}
}
function Get-IPv6GamePort($session,$public){
    if(!$session.Ready -or !$public.v6){return 0}
    $port=if($Server.core -eq 'Bedrock'){[int](Get-ServerProperty (Read-MetaText "$Root\server.properties") 'server-portv6' 19133)}else{$ServerPort}
    if(Get-GameListener $session $port $public.v6){return $port}
    return 0
}
