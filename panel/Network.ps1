# Local network preferences and agent state deliberately live outside server backups.
function Initialize-Network {
    if($Server.id -cnotmatch '^[a-f0-9]{32}$'){throw 'Сервер не выбран.'}
    $script:NetHome=Join-Path $env:LOCALAPPDATA "CraftPanel\Network\$($Server.id)"
    $dir=[IO.DirectoryInfo]::new($script:NetHome)
    while($dir){if($dir.Exists -and ($dir.Attributes -band 1024)){throw 'Ссылка в сетевой папке.'};$dir=$dir.Parent}
    $null=[IO.Directory]::CreateDirectory($script:NetHome)
    $script:NetProtocol=if($Server.core -match 'Bedrock|PocketMine|PowerNukkit|^BDS$'){'udp'}else{'tcp'}
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
}
function Read-NetData($name) {
    $path=Join-Path $NetHome "$name.json"
    if(![IO.File]::Exists($path)){return}
    for($i=0;$i -lt 6;$i++){
        try{
            if([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint){throw 'Недопустимая ссылка в данных сети.'}
            $stream=[IO.File]::Open($path,'Open','Read',([IO.FileShare]::Read -bor [IO.FileShare]::Delete))
            try{
                if($stream.Length -gt 64000){throw 'Слишком большой файл параметров сети.'}
                $reader=[IO.StreamReader]::new($stream)
                try{$text=$reader.ReadToEnd()}finally{$reader.Dispose()}
            }finally{$stream.Dispose()}
            break
        }catch [IO.IOException]{
            if(![IO.File]::Exists($path)){return}
            if($i -eq 5){throw}
            Start-Sleep -Milliseconds 45
        }
    }
    if($text){return ($text|ConvertFrom-Json)}
}
function Save-NetData($name,$data){
    Save-McText "$NetHome\$name.json" (ConvertTo-Json -InputObject $data -Depth 6 -Compress)
}
function Write-NetEvent($message){
    try{
        $lines=@((Read-NetData events).lines |Where-Object {$_}|Select-Object -Last 29)
        $lines+=(Get-Date -Format 'dd.MM HH:mm:ss')+' · '+$message
        Save-NetData events @{lines=$lines}
    }catch{}
}
function Protect-NetSecret($key,[string]$plain){
    Add-Type -AssemblyName System.Security
    $salt=[Text.Encoding]::UTF8.GetBytes("CraftPanel.$($Server.id).$key")
    if($plain){
        if($plain -notmatch '^[a-zA-Z0-9_=/+.-]{8,512}$'){throw 'Проверьте формат ключа.'}
        $v=[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($plain),$salt,'CurrentUser')
        Save-NetData ($key+'-credential') @{value=[Convert]::ToBase64String($v)}
    }else{
        $v=(Read-NetData ($key+'-credential')).value
        if(!$v){throw 'Сначала привяжите аккаунт или введите ключ.'}
        return [Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($v),$salt,'CurrentUser'))
    }
}
function Get-NetSettings{
    $cfg=Read-NetData settings
    if(!$cfg){$cfg=[pscustomobject]@{method='playit';auto=$false;gateway='';login='';remote=25565;control=22;domain='';wan='';duck='';port=0}}
    return $cfg
}
function Test-NetName([string]$value){
    if($value -match '^[\d.]+$'){
        $ip=$null
        return ($value -match '^(?:\d{1,3}\.){3}\d{1,3}$' -and [ipaddress]::TryParse($value,[ref]$ip) -and $ip.ToString() -ceq $value)
    }
    if($value.Length -gt 253 -or $value -notmatch '^(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$'){return $false}
    return $true
}
function Test-NetPrivate([string]$endpoint){
    if($endpoint -match '^\[([^\]]+)\](?::\d+)?$'){$addr=$Matches[1]}
    else{$addr=$endpoint -replace '^([^:]+):\d+$','$1'}
    $ip=$null
    if(![ipaddress]::TryParse($addr,[ref]$ip)){return ($addr -match '(^|\.)localhost$|\.(local|internal|lan)$' -or !(Test-NetName $addr))}
    if($ip.IsIPv4MappedToIPv6){$ip=$ip.MapToIPv4()}
    if($ip.AddressFamily -eq 'InterNetworkV6'){return ($ip.ToString() -notmatch '^[23]' -or $ip.ToString() -match '^2001:db8:')}
    return $ip.ToString() -match '^(?:0\.|10\.|127\.|169\.254\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|22[4-9]\.|2[3-5]\d\.|24\d\.|25[0-5]\.)'
}
function Get-NetFormat([string]$ip,[int]$port){
    if(!$ip){return ''}
    if($ip.Contains(':')){return "[$ip]:$port"}
    return "$ip"+':'+$port
}
function Get-NetInterfaces{
    foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
        if($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback'){continue}
        $info=$nic.GetIPProperties()
        $gw=$info.GatewayAddresses|Where-Object {$_.Address.AddressFamily -eq 'InterNetwork'}|Select-Object -First 1
        foreach($u in $info.UnicastAddresses){
            if($u.Address.AddressFamily -eq 'InterNetwork' -and $u.Address.ToString() -notlike '169.254.*'){
                [pscustomobject]@{ip=$u.Address.ToString();gw=[string]$gw.Address;name=$nic.Name;family=4}
            }elseif($u.Address.AddressFamily -eq 'InterNetworkV6' -and $u.Address.ToString() -match '^[23]'){
                [pscustomobject]@{ip=$u.Address.ToString();gw='';name=$nic.Name;family=6}
            }
        }
    }
}
function Get-HomeInterface($addresses){
    $private='^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)'
    $cards=@($addresses | Where-Object {$_.family -eq 4 -and $_.gw -match $private -and $_.ip -match $private -and $_.name -notmatch 'Radmin|Hamachi|ZeroTier|Tailscale|VPN|WireGuard'})
    return $cards|Select-Object -First 1
}
function Get-NetTarget($session) {
    $ip=[string]$session.Address
    if(!$ip){$ip=if($Server.legacy){try{Get-McIp}catch{'127.0.0.1'}}else{$ServerIP}}
    if(!$ip -or $ip -in '0.0.0.0','::','localhost'){$ip='127.0.0.1'}
    $addr=$null
    if(![Net.IPAddress]::TryParse($ip,[ref]$addr)){throw 'Некорректный адрес привязки.'}
    return $addr.ToString()
}
function Confirm-NetServer($session,$cfg){
    if(!$session -or !$session.Ready -or !(Test-McManager $session)){throw 'Сначала запустите сервер через CraftPanel.'}
    if($ServerPort -lt 1024 -or $ServerPort -gt 65535 -or $cfg.port -ne $ServerPort -or $cfg.proto -ne $NetProtocol){throw 'Изменился порт или протокол. Заново подтвердите подключение.'}
    if(!(Get-GameListener $session $ServerPort (Get-NetTarget $session))){throw 'Игровой порт не подтверждён для процесса этого сервера.'}
    $txt=Read-MetaText "$Root\server.properties"
    if($txt -match '(?im)^\s*(enable-rcon|management-server-enabled)\s*=\s*(?:true|on|1)'){throw 'Перед публикацией отключите RCON и удалённое управление.'}
    $online=(Get-ServerProperty $txt 'online-mode' 'true') -eq 'true'
    if($Server.core -eq 'PocketMine-MP'){
        $online=((Get-ServerProperty $txt 'online-mode' 'true') -in 'true','on','1' -and (Get-ServerProperty $txt 'xbox-auth' 'true') -in 'true','on','1')
    }
    if(!$online -and !$cfg.allowOffline){throw 'Сервер без проверки аккаунтов. Заново подтвердите риск подмены имени.'}
}
function Get-NetWorker{
    $record=Read-NetData worker
    if(!$record.pid){return}
    $p=Get-Process -Id $record.pid -ErrorAction SilentlyContinue
    if($p -and $p.ProcessName -eq 'powershell' -and $p.StartTime.ToUniversalTime().Ticks.ToString() -eq $record.start){return $record}
}
function Start-NetworkWorker($cfg,$s){
    Confirm-NetServer $s $cfg
    if(Get-NetWorker){throw 'Подключение уже запущено. Сначала остановите его.'}
    if($cfg.method -notin 'nat','playit','ngrok','ssh','frp'){throw 'Для этого режима запуск не требуется.'}
    $job=[guid]::NewGuid().ToString('N')
    Save-NetData intent @{job=$job;session=$s.Id}
    $p=Start-Process -FilePath "$PSHOME\powershell.exe" -WorkingDirectory $PSScriptRoot -ArgumentList "-NoLogo -NoProfile -NonInteractive -File .\NetworkRunner.ps1 -Sid $($Server.id) -Job $job" -WindowStyle Hidden -PassThru
    for($i=0;$i -lt 40;$i++){
        if($p.WaitForExit(100)){throw 'Контроллер подключения остановлен. Проверьте журнал сети.'}
        if((Get-NetWorker).job -eq $job){return}
    }
    Save-NetData intent @{job=''}
    throw 'Контроллер не ответил вовремя.'
}
function Start-NetworkAuto {
    try{
        Initialize-Network
        $c=Get-NetSettings
        if($c.auto -and !(Get-NetWorker)){Start-NetworkWorker $c (Get-McSession)}
    }catch{Write-NetEvent 'Автозапуск пропущен. Проверьте порт, разрешения и тип подключения.'}
}
function Stop-NetworkAuto{
    Initialize-Network
    if(!(Read-NetData intent).job -and !(Get-NetWorker)){return}
    Save-NetData intent @{job=''}
    for($i=0;$i -lt 50;$i++){
        if(!(Get-NetWorker)){return}
        Start-Sleep -Milliseconds 200
    }
    throw 'Завершается сетевое подключение. Дождитесь сообщения в журнале.'
}
function Get-NetDiagnostics([bool]$check){
    $cfg=Get-NetSettings
    $s=Get-McSession
    $ips=@(Get-NetInterfaces)
    $ip=Get-NetTarget $s
    $worker=Get-NetWorker
    $state=if($worker){Read-NetData status}
    if($state.job -cne $worker.job){$state=$null}
    $all=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    $listen=if($NetProtocol -eq 'udp'){$all.GetActiveUdpListeners()}else{$all.GetActiveTcpListeners()}
    $bound=@($listen | Where-Object Port -eq $ServerPort|ForEach-Object {$_.Address.ToString()})
    $firewall='unknown'
    try{$fw=New-Object -ComObject HNetCfg.FwPolicy2
        $profiles=@(1,2,4|Where-Object {$_ -band $fw.CurrentProfileTypes})
        if($profiles.Count){$firewall=if($profiles|Where-Object {!$fw.FirewallEnabled($_)}){'off'}else{'on'}}
    }catch{}
    $installed=@{}
    foreach($key in 'playit','ngrok','ssh','frp'){$installed[$key]=[IO.File]::Exists((Get-NetBinary $key))}
    $known=@{}
    foreach($key in 'playit','ngrok','frp','duck'){$known[$key]=[bool](Read-NetData ($key+'-credential')).value}
    $public=Read-NetData public
    $local=(Get-HomeInterface $ips).ip
    $game=if($check){Get-LocalGameCheck $s $ip $bound}
    $ipv6=if($cfg.method -eq 'direct'){Get-IPv6GamePort $s $public}else{0}
    $candidates=@(Get-NetCandidates $cfg $public $state $ipv6|Select-Object -Unique)
    $route=if($cfg.wan -match '^100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.'){'shared'}
        elseif($cfg.wan -and (Test-NetPrivate $cfg.wan)){'private'}
        elseif($cfg.wan -and $public.v4){if($cfg.wan -eq $public.v4){'match'}else{'different'}}
        else{'unknown'}
    return @{
        game=$game;candidates=$candidates;route=$route;ipv6=$ipv6;running=[bool]$s
        cfg=$cfg;protocol=$NetProtocol;port=$ServerPort;target=$ip;local=$local;addresses=$ips;bound=$bound;firewall=$firewall
        service=[bool]$worker;live=$state;known=$known;installed=$installed;public=$public;events=@((Read-NetData events).lines|Where-Object {$_})
        localOnly=((Get-ServerProperty (Read-MetaText "$Root\server.properties") 'server-ip' '') -in '127.0.0.1','localhost','::1')
        restricted=($Server.core -match 'Velocity|Bungee|Waterfall|PocketMine|PowerNukkit')
    }
}

function Save-NetSettings($req){
    if(Get-NetWorker){throw 'Остановите активное подключение.'}
    $m=[string]$req.method
    if($m -cnotin 'playit','nat','direct','ngrok','frp','ssh','external'){throw 'Неизвестный режим сети.'}
    if($NetProtocol -eq 'udp' -and $m -in 'ngrok','ssh'){throw 'Для Bedrock требуется UDP.'}
    $cfg=@{method=$m;gateway=[string]$req.gateway;login=[string]$req.login;remote=[int]$req.remote;control=[int]$req.control;domain=[string]$req.domain;wan=[string]$req.wan;duck=[string]$req.duck
        auto=($req.auto -is [bool] -and $req.auto);port=[int]$ServerPort;proto=$NetProtocol;allowOffline=($req.offline -ceq 'RISK')}
    if($cfg.auto -and ($req.confirm -cne 'AUTO' -or $m -in 'direct','external')){throw 'Подтвердите автозапуск.'}
    if(($cfg.domain -and !(Test-NetName $cfg.domain)) -or ($cfg.duck -and $cfg.duck -notmatch '^[a-z0-9][a-z0-9-]{0,60}$')){throw 'Укажите домен без протокола и порта.'}
    if($m -eq 'external' -and !$cfg.domain){throw 'Введите адрес, выданный провайдером туннеля.'}
    if($cfg.wan -and (!(Test-NetName $cfg.wan) -or $cfg.wan -notmatch '^(?:\d{1,3}\.){3}\d{1,3}$')){throw 'Проверьте WAN IPv4.'}
    if($cfg.remote -lt 1024 -or $cfg.remote -gt 65535 -or $cfg.control -lt 1 -or $cfg.control -gt 65535){throw 'Проверьте номера портов.'}
    if(($cfg.gateway -and !(Test-NetName $cfg.gateway)) -or ($m -in 'ssh','frp' -and !$cfg.gateway)){throw 'Введите адрес своего VPS.'}
    if(($cfg.login -and $cfg.login -notmatch '^[a-z_][a-z0-9_-]{0,31}$') -or ($m -eq 'ssh' -and !$cfg.login)){throw 'Проверьте имя SSH.'}
    if($req.credential -and $m -in 'frp','ngrok'){Protect-NetSecret $m $req.credential}
    if($req.ddns){Protect-NetSecret 'duck' $req.ddns}
    Save-NetData settings $cfg
    Write-NetEvent "Сохранён способ подключения · $m"
}
function Set-NetBinding($request){
    if($Server.legacy -or $Server.core -match 'Bedrock|Velocity|Bungee|Waterfall|PocketMine|PowerNukkit' -or $request.confirm -cnotin 'LAN','LOCAL'){throw 'Для этого сервера используйте текущую привязку.'}
    $guard=Enter-McLock
    try{
        $file="$Root\server.properties"
        $data=Read-MetaText $file
        if(!$data -or [regex]::Matches($data,'(?m)^server-ip=').Count -gt 1){throw 'Проверьте server.properties.'}
        if($request.confirm -ceq 'LAN' -and $data -match '(?im)^\s*(enable-rcon|management-server-enabled)\s*=\s*true'){throw 'Отключите RCON и удалённое управление.'}
        if(Get-NetWorker){throw 'Остановите туннель перед сменой привязки.'}
        if($request.confirm -ceq 'LOCAL'){
            $cfg=Get-NetSettings
            if($cfg.auto){
                $cfg.auto=$false
                Save-NetData settings $cfg
                Write-NetEvent 'Автозапуск туннеля отключён для локальной игры.'
            }
        }
        $value=if($request.confirm -ceq 'LAN'){''}else{'127.0.0.1'}
        if($data -notmatch '(?m)^server-ip='){$data+=[Environment]::NewLine+'server-ip='}
        [IO.File]::Copy($file,"$Root\backups\bind-$([guid]::NewGuid().ToString('N')).properties")
        Save-McText $file ([regex]::Replace($data,'(?m)^server-ip=[^\r\n]*','server-ip='+$value))
        Write-NetEvent 'Привязка игрового порта изменена. Применится при запуске.'
    }finally{$guard.Dispose()}
}
. "$PSScriptRoot\NetworkCheck.ps1"
. "$PSScriptRoot\NetworkServices.ps1"
function Invoke-NetworkOperation($req){
    Initialize-Network
    switch -CaseSensitive ($req.op){
        netStatus {return Get-NetDiagnostics ($req.check -is [bool] -and $req.check)}
        netSave {Save-NetSettings $req;return 'Сохранено'}
        netBind {Set-NetBinding $req;return 'Изменено'}
        netInstall {if($req.confirm -cne 'DOWNLOAD'){throw 'Не подтверждено.'};Install-NetBinary $req.method;return 'Проверено и установлено'}
        netClaim {return Invoke-NetClaim $req}
        netAgentInfo {return Get-PlayitRoute (Get-NetTarget (Get-McSession))}
        netPublic {if($req.confirm -cne 'IP'){throw 'Нет согласия.'};return Get-NetPublic}
        netProbe {if($req.confirm -cne 'CHECK'){throw 'Нет согласия.'};return Test-NetExternal $req}
        netMap {if($req.confirm -cne 'DDNS'){throw 'Нет согласия.'};return Update-NetDomain}
        netControl {
            if($req.confirm -ceq 'STOP'){Stop-NetworkAuto;return 'Остановлено'}
            if($req.confirm -ceq 'FORGET'){
                if(Get-NetWorker){throw 'Остановите подключение.'}
                $key=[string]$req.method
                if($key -cnotin 'playit','ngrok','frp','duck'){throw 'Неизвестный сервис.'}
                Save-NetData ($key+'-credential') @{}
                Write-NetEvent "Ключ удалён из CraftPanel · $key"
                return 'Удалено'
            }
            $cfg=Get-NetSettings
            if($req.confirm -cne 'PUBLIC' -or $req.method -cne $cfg.method){throw 'Повторно подтвердите публикацию.'}
            Start-NetworkWorker $cfg (Get-McSession)
            return 'Контроллер запущен'
        }
        default{throw 'Неизвестная операция сети.'}
    }
}
