param([string]$Sid,[string]$Job)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
. "$PSScriptRoot\Library.ps1"
$Server=Get-Registered $Sid
$Root=Assert-PlainPath $Server.path
$env:CRAFT_PATH=$Root
$env:CRAFT_MODE=if($Server.legacy){'original'}else{'managed'}
$ServerPort=if($Server.core -in 'Velocity','BungeeCord','Waterfall'){[int]$Server.port}else{[int](Get-ServerProperty (Read-MetaText "$Root\server.properties") 'server-port' $Server.port)}
. "$PSScriptRoot\native\Common.ps1"
. "$PSScriptRoot\Network.ps1"
Initialize-Network
$intent=Read-NetData intent
if($Job -cnotmatch '^[a-f0-9]{32}$' -or $intent.job -cne $Job){exit 1}
$session=Get-McSession
if(!$session -or $session.Id -cne $intent.session){exit 1}
$cfg=Get-NetSettings
$target=Get-NetTarget $session

function Test-NetActive{
    $current=Get-McSession
    return ($current -and $current.Id -ceq $session.Id -and (Read-NetData intent).job -ceq $Job)
}
function Wait-NetInterval([int]$seconds){
    for($i=0;$i -lt $seconds;$i++){
        if(!(Test-NetActive)){return}
        Start-Sleep -Seconds 1
    }
}
function Set-NetState($phase,$message,$address=''){
    Save-NetData status @{phase=$phase;message=$message;address=$address;method=$cfg.method;job=$Job}
    if($message -ne $script:lastNotice){Write-NetEvent $message;$script:lastNotice=$message}
}
function Request-NatPmp($card,[int]$lifetime,[int]$external){
    # RFC 6886. Only the private default gateway, one game port, and a short lease.
    if($card.gw -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)'){throw 'Не найден домашний шлюз NAT-PMP.'}
    $op=if($NetProtocol -eq 'udp'){1}else{2}
    [byte[]]$msg=0,$op,0,0,($ServerPort -shr 8),($ServerPort -band 255),($external -shr 8),($external -band 255),0,0,0,$lifetime
    $client=[Net.Sockets.UdpClient]::new([Net.IPEndPoint]::new([ipaddress]$card.ip,0))
    try{
        $client.Connect([ipaddress]$card.gw,5351)
        $end=[Net.IPEndPoint]::new([ipaddress]::Any,0)
        $client.Client.ReceiveTimeout=1200
        $null=$client.Send($msg,$msg.Length)
        $res=$client.Receive([ref]$end)
        if($res.Length -ne 16 -or $res[0] -ne 0 -or $res[1] -ne (128+$op) -or $res[2] -or $res[3] -or $res[8] -ne $msg[4] -or $res[9] -ne $msg[5]){throw 'Маршрутизатор отказал в NAT-PMP.'}
        $port=256*[int]$res[10]+$res[11]
        $ttl=16777216*[long]$res[12]+65536*[long]$res[13]+256*[long]$res[14]+$res[15]
        if($lifetime -and (!$port -or !$ttl)){throw 'Порт не назначен.'}
        return @{port=$port;ttl=$ttl}
    }finally{$client.Dispose()}
}
function Start-NatPmp {
    $card=Get-HomeInterface @(Get-NetInterfaces)
    if(!$card){throw 'Шлюз не найден.'}
    $listeners=if($NetProtocol -eq 'udp'){Get-NetUDPEndpoint -LocalPort $ServerPort -OwningProcess $session.JavaPid}else{Get-NetTCPConnection -LocalPort $ServerPort -State Listen -OwningProcess $session.JavaPid}
    if(!($listeners|Where-Object {$_.LocalAddress -in @($card.ip,'0.0.0.0','::')})){throw 'Сервер доступен только локально. Выберите привязку LAN.'}
    $lease=$null
    try{
        while(Test-NetActive){
            $lease=Request-NatPmp $card 120 $cfg.remote
            $ip=if($cfg.domain){$cfg.domain}else{(Read-NetData public).v4}
            Set-NetState 'active' "NAT-PMP · порт $($lease.port) · $NetProtocol" (Get-NetFormat $ip $lease.port)
            Wait-NetInterval ([Math]::Max(1,[Math]::Min(55,[int]($lease.ttl/2))))
            if(Test-NetActive){Confirm-NetServer $session $cfg}
        }
    }finally{
        if($lease){
            try{$null=Request-NatPmp $card 0 0;Write-NetEvent 'Проброс NAT-PMP удалён'}
            catch{Write-NetEvent "Роутер не подтвердил закрытие. Срок аренды $($lease.ttl) с. Проверьте роутер."}
        }
    }
}
function Open-NetPipe{
    $security=[IO.Pipes.PipeSecurity]::new()
    $security.SetAccessRuleProtection($true,$false)
    $security.AddAccessRule([IO.Pipes.PipeAccessRule]::new([Security.Principal.WindowsIdentity]::GetCurrent().User,'FullControl','Allow'))
    $script:pipeName='CraftPanel-'+[guid]::NewGuid().ToString('N')
    return [IO.Pipes.NamedPipeServerStream]::new($script:pipeName,'Out',1,'Byte','Asynchronous',4096,4096,$security)
}
function Get-NetLine($p){
    $read=$p.StandardOutput.ReadLineAsync()
    if(!$read.Wait(5000) -or !$read.Result){throw 'Нет ответа агента.'}
    return ($read.Result|ConvertFrom-Json)
}
function Start-NetAgent{
    $m=[string]$cfg.method
    $exe=Get-NetBinary $m
    Assert-NetBinary $exe $m
    $targetPair=Get-NetFormat $target $ServerPort
    $psi=[Diagnostics.ProcessStartInfo]::new($exe)
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$NetHome
    $psi.RedirectStandardOutput=$true;$psi.RedirectStandardInput=$true;$psi.RedirectStandardError=$true
    $psi.EnvironmentVariables.Clear()
    foreach($name in 'SystemRoot','WINDIR','TEMP','TMP','APPDATA','LOCALAPPDATA','USERPROFILE','PROGRAMDATA','HOMEDRIVE','HOMEPATH'){if([Environment]::GetEnvironmentVariable($name)){$psi.EnvironmentVariables[$name]=[Environment]::GetEnvironmentVariable($name)}}
    $psi.EnvironmentVariables['PATH']="$env:WINDIR\System32"
    $remote=[int]$cfg.remote;$ctrl=[int]$cfg.control
    $gateway=[string]$cfg.gateway
    if($m -in 'frp','ssh' -and (!(Test-NetName $gateway) -or $ctrl -lt 1 -or $ctrl -gt 65535 -or $remote -lt 1024 -or $remote -gt 65535)){throw 'Некорректный адрес VPS.'}
    if($NetProtocol -eq 'udp' -and $m -in 'ngrok','ssh'){throw 'Протокол UDP не поддерживается.'}
    $proc=$null;$pipe=$null;$public='';$conf=$null
    try{
        switch -CaseSensitive ($m){
            playit {
                $route=Get-PlayitRoute $target
                $secret=Protect-NetSecret playit ''
                $pipe=Open-NetPipe
                $ready=$pipe.BeginWaitForConnection($null,$null)
                $psi.Arguments="--ipc stdio --secret-path \\.\pipe\$pipeName"
            }
            ssh {
                if($cfg.login -notmatch '^[a-z_][a-z0-9_-]{0,31}$'){throw 'Проверьте логин.'}
                $psi.Arguments="-F none -v -N -T -o BatchMode=yes -o StrictHostKeyChecking=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=8 -o ServerAliveInterval=20 -o ServerAliveCountMax=3 -p $ctrl -R 0.0.0.0:$remote"+":$targetPair $($cfg.login)@$gateway"
            }
            frp {
                $conf="$NetHome\$Job.toml"
                Save-McText $conf @"
serverAddr = "$gateway"
serverPort = $ctrl
auth.method = "token"
auth.token = "{{ .Envs.CP_FRP_TOKEN }}"
transport.tls.enable = true
log.disablePrintColor = true
[[proxies]]
name = "craftpanel-$Sid"
type = "$NetProtocol"
localIP = "$target"
localPort = $ServerPort
remotePort = $remote
"@
                $psi.EnvironmentVariables['CP_FRP_TOKEN']=Protect-NetSecret frp ''
                $psi.Arguments="-c $Job.toml"
            }
            ngrok {
                $conf="$NetHome\$Job.yml"
                Save-McText $conf "version: '3'`nagent:`n  web_addr: false`n  update_check: false"
                $psi.EnvironmentVariables['NGROK_AUTHTOKEN']=Protect-NetSecret ngrok ''
                $psi.Arguments="tcp $targetPair --config $Job.yml --log stdout --log-format json"
            }
            default {throw 'Неверный тип.'}
        }
        if(!(Test-NetActive)){return}
        Confirm-NetServer $session $cfg
        $proc=[Diagnostics.Process]::Start($psi)
        if($m -eq 'ssh'){
            $pending=$proc.StandardError.ReadLineAsync()
            $proc.BeginOutputReadLine()
        }else{$proc.BeginErrorReadLine()}
        if($m -eq 'playit'){
            if(!$ready.AsyncWaitHandle.WaitOne(6000)){throw 'Нет связи с агентом.'}
            $pipe.EndWaitForConnection($ready)
            $bytes=[Text.Encoding]::ASCII.GetBytes($secret)
            $pipe.Write($bytes,0,$bytes.Length)
            $pipe.Dispose();$pipe=$null
            $hello=Get-NetLine $proc
            if($hello.message_kind -ne 'hello'){throw 'Несовместимый протокол.'}
            $i=0
        }elseif($m -ne 'ssh'){
            $pending=$proc.StandardOutput.ReadLineAsync()
        }
        if($proc.WaitForExit(1000)){throw 'Агент не запущен.'}
        $last=[datetime]::MinValue
        while((Test-NetActive) -and !$proc.HasExited){
            if($m -eq 'playit'){
                $i++
                $proc.StandardInput.WriteLine('{"ipc_version":3,"request_id":'+$i+',"request":{"type":"get_state"}}')
                $response=(Get-NetLine $proc).data.response
                if($response.type -ne 'state'){throw 'Нет статуса.'}
                $phase=$response.data.state
                if($phase -eq 'running'){
                    $t=@($response.data.data.tunnels|Where-Object {!$_.is_disabled})
                    if($t.Count -ne 1 -or $t[0].id -ne $route.id -or $t[0].destination -ne $targetPair){throw 'Назначение туннеля изменилось.'}
                    $public=$route.address
                }elseif($phase -eq 'starting'){$public=''}else{throw 'Агент не готов.'}
            }
            if($m -ne 'playit'){
                # A child process may still be authenticating or retrying after a network outage.
                # Publish its address only after it acknowledges the actual game forward.
                for($j=0;$j -lt 100 -and $pending.IsCompleted;$j++){
                    if($null -eq $pending.Result){throw 'Агент закрыл поток состояния.'}
                    $line=$pending.Result
                    if($m -eq 'ngrok'){
                        if($line -match 'tcp://([A-Za-z0-9.-]+:\d{1,5})'){$public=$Matches[1]}
                        if($line -match 'session closed|reconnecting|failed to reconnect'){$public=''}
                    }elseif($m -eq 'frp'){
                        if($line -match "\[craftpanel-$Sid\] start proxy success\s*$"){$public=Get-NetFormat $gateway $remote}
                        elseif($line -match 'try to connect to server|connect to server error|start error|login to server failed|start proxy error'){$public=''}
                    }elseif($m -eq 'ssh' -and $line -match '^debug1: remote forward success'){
                        $public=Get-NetFormat $gateway $remote
                    }
                    $pending=if($m -eq 'ssh'){$proc.StandardError.ReadLineAsync()}else{$proc.StandardOutput.ReadLineAsync()}
                }
            }
            if($public){Set-NetState 'active' "Агент запущен · $m" $public}else{Set-NetState 'waiting' "Ожидание адреса · $m"}
            Wait-NetInterval 2
            if(([datetime]::UtcNow-$last).TotalSeconds -ge 35 -and (Test-NetActive)){Confirm-NetServer $session $cfg;$last=[datetime]::UtcNow}
        }
        if(Test-NetActive){throw 'Подключение потеряно.'}
    }finally{
        if($pipe){$pipe.Dispose()}
        if($proc){
            if(!$proc.HasExited){$proc.StandardInput.Close();if(!$proc.WaitForExit(1200)){$proc.Kill();$proc.WaitForExit(2000)|Out-Null}}
            $proc.Dispose()
        }
        if($conf -and [IO.File]::Exists($conf)){[IO.File]::Delete($conf)}
    }
}
$guard=[IO.File]::Open("$NetHome\worker.lock",'OpenOrCreate','ReadWrite','None')
try{
    if(!(Test-NetActive)){exit 1}
    Save-NetData worker @{job=$Job;pid=$PID;start=(Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks.ToString()}
    $failures=0
    while(Test-NetActive){
        try{
            Confirm-NetServer $session $cfg
            Set-NetState 'waiting' "Подключение · $($cfg.method)"
            if($cfg.method -eq 'nat'){Start-NatPmp}else{Start-NetAgent}
        }catch{
            if(!(Test-NetActive)){break}
            $failures++
            $hint=switch($cfg.method){
                'playit' {'Проверьте привязку и адрес единственного туннеля Playit.'}
                'ssh' {'Проверьте ключ SSH, known_hosts и GatewayPorts на VPS.'}
                'nat' {'Нужны привязка LAN и роутер с NAT-PMP.'}
                'frp' {'Проверьте адрес FRPS, токен и порт VPS.'}
                default {'Проверьте доступность игрового порта, агент и ключ.'}
            }
            $delay=[int][Math]::Min(60,5*[Math]::Pow(2,[Math]::Min(4,$failures-1)))
            Set-NetState 'retry' "$hint Повтор через $delay с."
            Wait-NetInterval $delay
        }
    }
}finally{
    try{Set-NetState 'off' 'Подключение остановлено';Save-NetData worker @{}}finally{$guard.Dispose()}
}
