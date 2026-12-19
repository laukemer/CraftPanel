. "$PSScriptRoot\Common.ps1"
. "$PSScriptRoot\Archive.ps1"

function Write-McNotice([string]$Message) {
    Write-Information -InformationAction Continue -MessageData $Message
}

function ConvertTo-McSeed([string]$Text) {
    $number=0L
    if ($Text -match '^[+-]?[0-9]+$' -and ![long]::TryParse($Text,[ref]$number)) {
        throw 'Числовой сид должен помещаться в диапазон от -9223372036854775808 до 9223372036854775807.'
    }
    # Экранирование Java properties. Сид никогда не передаётся в командную строку.
    return [regex]::Replace($Text,'[^a-zA-Z0-9+_.-]',{param($m) '\u{0:x4}' -f [int][char]$m.Value})
}

function Invoke-McGeneration([string]$Folder,[string]$Properties) {
    foreach ($n in 'server.jar','fabric-server-launch.jar','fabric-server-launcher.properties','eula.txt','libraries','mods','config') {
        Copy-Item -LiteralPath (Join-Path $Root $n) -Destination $Folder -Recurse
    }
    $null=New-Item -ItemType Directory -Path "$Folder\tools","$Folder\world"
    Copy-Item -LiteralPath "$Root\tools\guard" -Destination "$Folder\tools" -Recurse
    if ([IO.Directory]::Exists("$Root\world\datapacks")) {
        Copy-Item -LiteralPath "$Root\world\datapacks" -Destination "$Folder\world" -Recurse
    }
    # Временный сервер доступен только на этом ПК. Основной конфиг не меняется.
    $localOnly=@('server-ip=127.0.0.1','server-port=0','online-mode=true','white-list=true',
        'enable-query=false','enable-rcon=false','management-server-enabled=false','enable-status=false')
    Save-McText "$Folder\server.properties" ($Properties + [Environment]::NewLine + ($localOnly -join [Environment]::NewLine))
    $info=[Diagnostics.ProcessStartInfo]::new($Java,'-Xms1G -Xmx5G -XX:+UseZGC -XX:ActiveProcessorCount=6 -cp tools\guard;fabric-server-launch.jar ServerConsole nogui')
    $info.WorkingDirectory=$Folder
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($info)
    try {
        $stdout=$proc.StandardOutput.ReadToEndAsync()
        $stderr=$proc.StandardError.ReadToEndAsync()
        $proc.StandardInput.Write('seed')
        # При EOF ServerConsole добавляет перевод строки, chunky pause, save-all flush и stop.
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(180000)) { throw "Генерация не завершена. Проверьте $Folder\logs\latest.log" }
        if ($proc.ExitCode -ne 0) {
            Save-McText "$Folder\generation.log" ($stdout.Result + [Environment]::NewLine + $stderr.Result)
            throw "Ошибка Java. Проверьте $Folder\generation.log"
        }
    } finally { $proc.Dispose() }
    $log=Get-Content -LiteralPath "$Folder\logs\latest.log" -Encoding UTF8
    if (($log -match '/(ERROR|FATAL)\]') -or !($log -match 'Done \(') -or !($log -match 'Saved the game') -or
        !($log -match 'Saving worlds') -or ![IO.File]::Exists("$Folder\world\level.dat")) {
        throw "Новый мир не прошёл проверку. Старый мир сохранён. См. $Folder\logs\latest.log"
    }
    $seedLine=$log -match 'Seed: \[-?[0-9]+\]'
    if (!$seedLine) { throw "Не удалось проверить сид. См. $Folder\logs\latest.log" }
    $actual=[long]($seedLine[0] -replace '^.*Seed: \[(-?[0-9]+)\].*$','$1')
    if ($Properties -match '(?m)^level-seed=([+-]?[0-9]+)\r?$' -and [long]$Matches[1] -ne $actual) {
        throw 'Сид сгенерированного мира не совпал с выбранным. Замена отменена.'
    }
    Write-McNotice "Сид нового мира  $actual"
}

function Invoke-McRegeneration {
    $flag=Join-Path $State 'update.pending'
    if (Test-Path -LiteralPath $flag) { throw 'Есть незавершённая операция. Проверьте state\update.pending.' }
    $world=Join-Path $Root 'world'
    $file=Join-Path $Root 'server.properties'
    $original=[IO.File]::ReadAllText($file)
    if (![IO.File]::Exists("$world\level.dat") -or $original -notmatch '(?m)^level-name=world\r?$' -or
        [regex]::Matches($original,'(?m)^level-seed=').Count -ne 1) { throw 'Проверьте world\level.dat, level-name и level-seed.' }
    if (!(Select-String -Quiet -LiteralPath "$Root\eula.txt" -Pattern '^eula=true$') -or
        (Get-FileHash -LiteralPath "$Root\server.jar").Hash -ne '1B7108022D738AA558AE4834CC361F9FC0082F63B9D4962F21B191866E62465D') {
        throw 'Проверьте принятие EULA и версию server.jar.'
    }
    Write-McNotice 'Новый мир начнётся с нуля, включая инвентари и прогресс игроков. Права OP и настройки сервера сохранятся.'
    $choice=Read-Host '1 — случайный сид, 2 — свой сид, Enter — отмена'
    if ($choice -notin '1','2') { Write-McNotice 'Отменено.'; return }
    $seed=''
    if ($choice -eq '2') {
        $value=Read-Host 'Введите число или текст сида'
        if ([string]::IsNullOrWhiteSpace($value)) { Write-McNotice 'Пустой сид. Отменено.'; return }
        $seed=ConvertTo-McSeed $value.Trim()
        Write-McNotice "Выбран сид $($value.Trim())"
    } else { Write-McNotice 'Выбран случайный сид.' }
    if ((Read-Host 'Для замены мира после резервного копирования введите RESET') -cne 'RESET') {
        Write-McNotice 'Отменено. Мир не изменён.'
        return
    }

    $archive=New-McBackup
    $old=Join-Path $BackupRoot ('world-' + [IO.Path]::GetFileNameWithoutExtension($archive))
    # Короткий путь оставляет место для длинных имён библиотек в Windows PowerShell.
    $temp=Join-Path $State ('g-' + [guid]::NewGuid().ToString('N').Substring(0,8))
    $null=New-Item -ItemType Directory -Path $temp
    $updated=$original -replace '(?m)^level-seed=[^\r\n]*',("level-seed=" + $seed)
    Write-McNotice 'Создаю и проверяю мир в отдельной папке. Не закрывайте окно.'
    Invoke-McGeneration $temp $updated
    if ((Get-McSession) -or [IO.File]::ReadAllText($file) -cne $original) { throw 'Во время подготовки изменилось состояние сервера.' }
    if ([IO.File]::Exists("$world\session.lock")) { [IO.File]::Open("$world\session.lock",'Open','ReadWrite','None').Dispose() }
    $fresh=Join-Path $temp 'world'
    if ((Resolve-Path -LiteralPath $world).Path -ne "$Root\world" -or (Resolve-Path -LiteralPath $fresh).Path -ne "$temp\world" -or
        (Split-Path -Parent $old) -ne "$Root\backups" -or (Test-Path -LiteralPath $old)) { throw 'Проверьте пути миров.' }
    # START уже проверяет этот маркер. При прерывании между переименованиями запуск останется заблокирован.
    Save-McText $flag (@{Action='REGENERATE_WORLD';Backup=$archive;Old=$old;New=$fresh} | ConvertTo-Json)
    $saved=$false
    $swapped=$false
    try {
        [IO.Directory]::Move($world,$old)
        $saved=$true
        [IO.Directory]::Move($fresh,$world)
        $swapped=$true
        Save-McText $file $updated
    } catch {
        if ($swapped) { [IO.Directory]::Move($world,$fresh) }
        if ($saved) { [IO.Directory]::Move($old,$world) }
        [IO.File]::Delete($flag)
        throw
    }
    [IO.File]::Delete($flag)
    Write-McNotice "Мир готов. Старая папка сохранена в $old"
    Write-McNotice 'Сервер остановлен. Запустите нужный профиль START.'
    if ((Resolve-Path -LiteralPath $temp).Path -eq $temp -and (Split-Path -Parent $temp) -eq "$Root\state" -and
        (Split-Path -Leaf $temp) -match '^g-[a-f0-9]{8}$' -and !(Test-Path -LiteralPath $fresh)) {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction Continue
    }
}

try {
    $lock=Enter-McLock
    try { Invoke-McRegeneration } finally { $lock.Dispose() }
} catch {
    Write-Warning $_.Exception.Message
    exit 1
}
