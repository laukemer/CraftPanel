# Signed or pinned vendor downloads. Never execute a binary from an imported server folder.
function Get-NetBinary([string]$method) {
    switch -CaseSensitive ($method){
        playit {return "$NetHome\playitd.exe"}
        ngrok {return "$NetHome\ngrok.exe"}
        frp {return "$NetHome\frpc.exe"}
        ssh {return "$env:WINDIR\System32\OpenSSH\ssh.exe"}
        default {throw 'Неизвестный агент.'}
    }
}
function Assert-NetBinary($path,$method){
    if(![IO.File]::Exists($path) -or ([IO.File]::GetAttributes($path) -band 1024)){throw 'Сначала установите агент.'}
    if($method -eq 'playit'){
        if((Get-FileHash -LiteralPath $path).Hash -ne '7b39d362b045b929e93c52a389172bfc0f323c4e0578255854391a9478d0b636'){throw 'Не совпадает SHA-256 Playit.'}
    }elseif($method -eq 'frp'){
        if((Get-FileHash -LiteralPath $path).Hash -ne (Protect-NetSecret frpHash '')){throw 'Не совпадает SHA-256 FRP.'}
    }elseif($method -eq 'ngrok'){
        $sig=Get-AuthenticodeSignature -LiteralPath $path
        if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'CN="?ngrok(,|\s| inc)'){throw 'Подпись ngrok не подтверждена.'}
    }
}
function Install-NetBinary($method){
    if(Get-NetWorker){throw 'Остановите подключение перед установкой.'}
    $dest=Get-NetBinary $method
    switch -CaseSensitive ($method){
        playit {$url='https://github.com/playit-cloud/playit-agent/releases/download/v2.1.1/playitd-windows-x86_64-signed.exe'}
        ngrok {$url='https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-windows-amd64.zip';$entry='ngrok.exe'}
        frp {$url='https://github.com/fatedier/frp/releases/download/v0.72.1/frp_0.72.1_windows_amd64.zip';$entry='frp_0.72.1_windows_amd64/frpc.exe'}
        default{throw 'OpenSSH устанавливается через дополнительные компоненты Windows.'}
    }
    $base="$NetHome\$([guid]::NewGuid().ToString('N'))"
    $target=if($method -eq 'playit'){"$base.exe"}else{"$base.zip"}
    try{
        $r=[Net.HttpWebRequest]::Create($url)
        $r.UserAgent="CraftPanel/$PanelVersion";$r.Timeout=50000;$r.ReadWriteTimeout=20000
        $resp=$r.GetResponse()
        try{
            if($resp.ResponseUri.Scheme -ne 'https' -or $resp.ContentLength -gt 100MB){throw 'Недопустимый ответ сайта.'}
            $stream=$resp.GetResponseStream();$out=[IO.File]::Open($target,'CreateNew','Write','None')
            try{
                $buf=New-Object byte[] 65536
                while(($n=$stream.Read($buf,0,$buf.Length)) -gt 0){if($out.Length+$n -gt 100MB){throw 'Слишком большой файл.'};$out.Write($buf,0,$n)}
            }finally{$out.Dispose();$stream.Dispose()}
        }finally{$resp.Dispose()}
        if($method -ne 'playit'){
            if($method -eq 'frp' -and (Get-FileHash -LiteralPath $target).Hash -ne 'a84999c49c57a6a984b294b569b4432529a526d3772e213da21eb8a2802f4e25'){throw 'Ошибка SHA-256 архива FRP.'}
            $zip=[IO.Compression.ZipFile]::OpenRead($target)
            try{
                $file=$zip.GetEntry($entry)
                if(!$file -or $file.Length -gt 150MB){throw 'Файл агента не найден в архиве.'}
                [IO.Compression.ZipFileExtensions]::ExtractToFile($file,"$base.exe")
            }finally{$zip.Dispose()}
            if($method -eq 'frp'){Protect-NetSecret frpHash (Get-FileHash -LiteralPath "$base.exe").Hash}
        }
        Assert-NetBinary "$base.exe" $method
        if([IO.File]::Exists($dest)){
            if([IO.File]::GetAttributes($dest) -band 1024){throw 'Ссылка вместо агента.'}
            [IO.File]::Replace("$base.exe",$dest,[Management.Automation.Language.NullString]::Value)
        }else{[IO.File]::Move("$base.exe",$dest)}
        Write-NetEvent "Агент проверен и установлен · $method"
    }finally{
        foreach($ext in '.zip','.exe'){if([IO.File]::Exists($base+$ext)){[IO.File]::Delete($base+$ext)}}
    }
}
function Invoke-NetHttp([string]$url,$body=$null,[string]$key=''){
    # No redirect of credentials. Never include a URL, response body or token in failure reports.
    try{
        $r=[Net.HttpWebRequest]::Create($url)
        $r.Timeout=7000;$r.ReadWriteTimeout=7000;$r.AllowAutoRedirect=$false;$r.UserAgent="CraftPanel/$PanelVersion"
        if($key){$r.Headers['Authorization']='Agent-Key '+$key}
        if($null -ne $body){
            $r.Method='POST';$r.ContentType='application/json'
            $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $body -Compress))
            $r.ContentLength=$bytes.Length
            $send=$r.GetRequestStream();try{$send.Write($bytes,0,$bytes.Length)}finally{$send.Dispose()}
        }
        $resp=$r.GetResponse()
        try{
            if([int]$resp.StatusCode -ne 200 -or $resp.ContentLength -gt 1MB){throw 'HTTP'}
            $stream=$resp.GetResponseStream()
            $out=[IO.MemoryStream]::new()
            try{
                $buf=New-Object byte[] 8192
                while(($n=$stream.Read($buf,0,$buf.Length)) -gt 0){if($out.Length+$n -gt 1MB){throw 'Limit'};$out.Write($buf,0,$n)}
                return [Text.Encoding]::UTF8.GetString($out.ToArray()).Trim()
            }finally{$stream.Dispose();$out.Dispose()}
        }finally{$resp.Dispose()}
    }catch{throw 'Сетевой сервис не ответил. Проверьте подключение и доступ к аккаунту.'}
}
function Invoke-Playit($route,$body,$secret=''){
    $result=(Invoke-NetHttp ('https://api.playit.gg/'+$route) $body $secret)|ConvertFrom-Json
    if($result.status -ne 'success'){throw 'Playit не подтвердил операцию. Проверьте настройки в личном кабинете.'}
    return $result.data
}
function Invoke-NetClaim($req){
    if(Get-NetWorker){throw 'Сначала остановите активное подключение.'}
    if($req.confirm -ceq 'LINK'){
        $bytes=New-Object byte[] 5
        $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
        try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
        $code=([BitConverter]::ToString($bytes)).Replace('-','').ToLowerInvariant()
        $null=Invoke-Playit 'claim/setup' @{code=$code;agent_type='assignable';version='playit 2.1.1'}
        Protect-NetSecret claim $code
        return @{url=('https://playit.gg/claim/'+$code)}
    }
    if($req.confirm -cne 'FINISH'){throw 'Завершите привязку в браузере.'}
    $code=Protect-NetSecret claim ''
    $status=Invoke-Playit 'claim/setup' @{code=$code;agent_type='assignable';version='playit 2.1.1'}
    if($status -ne 'UserAccepted'){throw 'Привязка ещё не подтверждена. Одобрите новый агент Playit в браузере.'}
    $answer=Invoke-Playit 'claim/exchange' @{code=$code}
    if($answer.secret_key -notmatch '^[0-9a-f]{16,512}$'){throw 'Ключ Playit не получен.'}
    Protect-NetSecret playit $answer.secret_key
    Save-NetData 'claim-credential' @{}
    Write-NetEvent 'Агент Playit привязан'
    return @{linked=$true}
}
function Get-PlayitRoute($target){
    $data=Invoke-Playit 'v1/agents/rundata' @{} (Protect-NetSecret playit '')
    $routes=@($data.tunnels|Where-Object {!$_.disabled_reason})
    if($routes.Count -ne 1 -or $data.pending.Count){throw 'Настройте ровно один активный туннель на выделенном агенте Playit. Не добавляйте другие службы.'}
    $route=$routes[0]
    $fields=@{}
    foreach($f in $route.agent_config.fields){$fields[$f.name]=$f.value}
    $ip=if($fields.local_ip){$fields.local_ip}else{'127.0.0.1'}
    $port=if($fields.local_port){[int]$fields.local_port}elseif($route.display_address -match ':(\d+)$'){[int]$Matches[1]}else{0}
    if($route.port_type -ne $NetProtocol -or $route.port_count -ne 1 -or $route.tunnel_type -match 'http|nethernet' -or $ip -ne $target -or $port -ne $ServerPort){
        throw "Укажите в Playit игровой туннель $NetProtocol на $(Get-NetFormat $target $ServerPort). Проверьте локальный порт."
    }
    $address=[string]$route.display_address
    if($address -notmatch '^[a-z0-9.-]{3,253}(:\d{1,5})?$'){throw 'Проверьте адрес у Playit.'}
    return @{address=$address;id=[string]$route.id}
}
function Get-NetPublic{
    $result=@{v4='';v6='';date=Get-Date -Format 'dd.MM HH:mm'}
    foreach($domain in 'api','api6'){
        try{
            $addr=[ipaddress]::Parse((Invoke-NetHttp "https://$domain.ipify.org"))
            if($addr.AddressFamily -eq 'InterNetwork'){$result.v4=$addr.ToString()}else{$result.v6=$addr.ToString()}
        }catch{}
    }
    if(!$result.v4 -and !$result.v6){throw 'ipify не ответил. Попробуйте позже.'}
    Save-NetData public $result
    Write-NetEvent 'Публичный IP обновлён через ipify'
    return $result
}
function Test-NetExternal($req){
    $address=[string]$req.address
    $public=Read-NetData public;$cfg=Get-NetSettings
    $worker=Get-NetWorker
    $live=if($worker){Read-NetData status}
    if($live.job -cne $worker.job){$live=$null}
    $port6=if($cfg.method -eq 'direct'){Get-IPv6GamePort (Get-McSession) $public}else{0}
    $allow=@(Get-NetCandidates $cfg $public $live $port6)
    if(!$address -or $address -notin $allow -or $address -notmatch '^[a-z0-9.\[\]:-]{3,270}$' -or (Test-NetPrivate $address)){throw 'Сначала получите публичный адрес сервера.'}
    $base=if($NetProtocol -eq 'udp'){'https://api.mcsrvstat.us/bedrock/3/'}else{'https://api.mcsrvstat.us/3/'}
    $data=(Invoke-NetHttp ($base+[Uri]::EscapeDataString($address)))|ConvertFrom-Json
    if($data.online -isnot [bool]){throw 'Сервис не подтвердил результат проверки.'}
    $message=if($data.online){'Minecraft отвечает извне по данным mcsrvstat.us. Возможен кеш.'}else{'Нет ответа извне · проверьте маршрут и запросы статуса'}
    Write-NetEvent $message
    return $message
}
function Update-NetDomain{
    $cfg=Get-NetSettings
    if($cfg.duck -notmatch '^[a-z0-9][a-z0-9-]{0,60}$'){throw 'Сохраните поддомен DuckDNS.'}
    $k=Protect-NetSecret duck ''
    $response=Invoke-NetHttp ('https://www.duckdns.org/update?domains='+$cfg.duck+'&token='+[uri]::EscapeDataString($k)+'&ip=')
    if($response -ne 'OK'){throw 'DuckDNS отклонил обновление. Проверьте домен и токен.'}
    Write-NetEvent 'IPv4 домена DuckDNS обновлён'
    return $cfg.duck+'.duckdns.org'
}
