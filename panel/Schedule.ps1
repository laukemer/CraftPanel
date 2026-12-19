function Write-JobLog($message){
    $file="$(Get-PolicyPath).log"
    $lines=@(Read-PanelTail $file 90)
    $lines+=("$(Get-Date -Format 'dd.MM HH:mm:ss')  "+($message -replace '[\r\n]',' '))
    Save-McText $file ($lines -join [Environment]::NewLine)
}
function Test-ScheduleCommand([string]$line){
    if($line.Length -gt 300 -or $line -match '[\x00-\x1f]' -or $line -notmatch '^(say|tellraw|title|time|weather|list|difficulty|save-all|whitelist list|tick query|gamerule|effect|give|clear|tp|scoreboard|gamemode|worldborder|experience|playsound)( |$)'){throw 'Команда отсутствует в списке разрешённых для планировщика.'}
}
function Invoke-Schedule($req){
    $path=Get-PolicyPath
    $gate=[IO.File]::Open("$path.timer",'OpenOrCreate','ReadWrite','None')
    try{
        $policy=Get-PanelPolicy
        if($req.op -eq 'scheduleSave'){
            $busy=[IO.File]::Open("$path.busy",'OpenOrCreate','ReadWrite','None')
            try{
                foreach($k in 'backupAt','startAt','commandAt'){
                    if($req.$k -and $req.$k -notmatch '^([01]\d|2[0-3]):[0-5]\d$'){throw 'Выберите время в формате ЧЧ:ММ.'}
                    $policy.$k=[string]$req.$k
                }
                $policy.command=([string]$req.command).Trim().TrimStart('/')
                if($policy.commandAt){Test-ScheduleCommand $policy.command}else{$policy.command=''}
                if($req.restart -isnot [bool] -or $req.local -isnot [bool] -or $req.confirm -cne 'SCHEDULE'){throw 'Подтвердите параметры запуска.'}
                $policy.restart=$req.restart;$policy.local=$req.local
                Save-PanelPolicy $policy
                Save-McText "$path.tick" '{}'
                Write-JobLog 'Настройки расписания сохранены.'
                return 'Расписание сохранено. Оставьте CraftPanel открытым.'
            }finally{$busy.Dispose()}
        }
        if(!$policy.restart -and !$policy.backupAt -and !$policy.startAt -and !$policy.commandAt){return}
        $clock=Get-Date
        $day=$clock.ToString('yyyyMMdd')
        $stamp=$clock.ToString('HH:mm')
        $temp=@{session='';mode='';local=$false;tries=0;last=0L;startAt='';commandAt='';backupAt=''}
        $past=Read-MetaText "$path.tick"
        if($past){
            $prior=$past|ConvertFrom-Json
            foreach($k in @($temp.Keys)){if($null -ne $prior.$k){$temp[$k]=$prior.$k}}
        }
        $old=$temp |ConvertTo-Json -Compress
        try{
            $s=Get-McSession
            if($s -and $s.Ready){
                $temp.session=$s.Id;$temp.mode=$s.Mode;$temp.local=($Server.legacy -and $s.Address -eq '127.0.0.1')
                if(($clock.Ticks-$temp.last) -gt [timespan]::FromMinutes(10).Ticks){$temp.tries=0}
            }
            $due=$policy.startAt -eq $stamp -and $temp.startAt -ne $day
            $crash=$policy.restart -and !$s -and $temp.session -and $temp.session -ne (Read-MetaText "$path.stop")
            if($due){$temp.startAt=$day}
            if($crash -and (Read-PanelTail "$Root\logs\console.log" 25) -match 'Stopping server|Stopping the server|Shutting down proxy'){
                $temp.session='';$crash=$false
            }
            if($crash -and ($temp.tries -ge 3 -or $clock.Ticks-$temp.last -lt [timespan]::FromSeconds(60).Ticks)){$crash=$false}
            if(!$s -and ($due -or $crash)){
                $mode=if(!$Server.legacy){'MANAGED'}elseif($crash){$temp.mode}elseif($Server.tuning){'TUNED'}else{'PERFORMANCE'}
                $local=if($crash){[bool]$temp.local}else{$Server.legacy -and $policy.local}
                $temp.last=$clock.Ticks
                if($crash){$temp.tries++}
                Save-McText "$path.tick" ($temp|ConvertTo-Json -Compress)
                $null=Start-PanelServer $mode $local
                $s=Get-McSession
                Write-JobLog $(if($crash){'Сервер перезапущен после сбоя.'}else{'Сервер запущен по расписанию.'})
            }
            if($policy.commandAt -eq $stamp -and $temp.commandAt -ne $day){
                $temp.commandAt=$day
                if($s.Ready){
                    Test-ScheduleCommand $policy.command
                    Save-McText "$path.tick" ($temp|ConvertTo-Json -Compress)
                    $null=Send-McRequest "console $($policy.command)"
                    Write-JobLog 'Команда отправлена. Ответ доступен в консоли.'
                }else{Write-JobLog 'Команда пропущена — сервер выключен.'}
            }
            if($policy.backupAt -eq $stamp -and $temp.backupAt -ne $day){
                $temp.backupAt=$day
                Save-McText "$path.tick" ($temp|ConvertTo-Json -Compress)
                $result=Invoke-Vault @{op='scheduledBackup';session=$s.Id}
                Write-JobLog $result
            }
        }catch{Write-JobLog $_.Exception.Message;throw}
        finally{
            $new=$temp |ConvertTo-Json -Compress
            if($old -cne $new){Save-McText "$path.tick" $new}
        }
    }finally{$gate.Dispose()}
}
