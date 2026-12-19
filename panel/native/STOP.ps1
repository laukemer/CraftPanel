. "$PSScriptRoot\Common.ps1"
$s = Get-McSession
if (!$s) {
    $holders = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    if ($holders | Where-Object Port -eq 25565) { throw 'Порт занят вне диспетчера. Чужой процесс оставлен в покое.' }
    Write-Information -InformationAction Continue -MessageData 'Сервер уже остановлен.'
    return
}
Write-Information -InformationAction Continue -MessageData 'Ожидаю завершения сохранения мира и выхода Java...'
if (Test-McManager $s) {
    $s = Send-McRequest 'stop'
} elseif ($s.ManagerPid) {
    Write-Warning 'Окно управления закрылось. Проверяю автоматическое сохранение мира.'
} else {
    throw "Старый запуск без окна управления. Проверьте DIAGNOSTICS.bat. PID $($s.JavaPid)."
}
for ($i=0; $i -lt 600; $i++) {
    $current=Get-McSession
    if (!$current -or $current.Id -ne $s.Id) {
        Start-Sleep -Seconds 1
        $lines = Get-Content -LiteralPath $Latest -Tail 100 -Encoding UTF8
        if (!($lines -match 'Saved the game') -or !($lines -match 'Saving worlds') -or ($lines -match '/(ERROR|FATAL)\]')) {
            throw 'Java завершилась, проверьте сообщения сохранения в logs\latest.log.'
        }
        Write-Information -InformationAction Continue -MessageData 'Мир сохранён. Сервер остановлен.'
        return
    }
    Start-Sleep -Milliseconds 500
}
throw 'Сохранение длится больше пяти минут. Проверьте logs\latest.log. Java принудительно не завершалась.'
