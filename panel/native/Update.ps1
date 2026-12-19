param([switch]$CheckOnly)
. "$PSScriptRoot\Common.ps1"
. "$PSScriptRoot\Archive.ps1"
$ProgressPreference='SilentlyContinue'
$agent='LocalMinecraftSetup/1.0 (manual game server setup; https://openai.com/codex/)'
$manifest=Join-Path $Root 'tools\versions.json'
$modsDir=Join-Path $Root 'mods'
function Test-McCandidate([string]$Folder) {
    $location=Join-Path $State ('check-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $location
    foreach ($n in 'server.jar','fabric-server-launch.jar','fabric-server-launcher.properties','libraries','eula.txt','config') {
        Copy-Item -LiteralPath (Join-Path $Root $n) -Destination $location -Recurse
    }
    Copy-Item -LiteralPath $Folder -Destination "$location\mods" -Recurse
    $props=@('server-ip=127.0.0.1','server-port=25565','white-list=true','online-mode=true','enable-rcon=false','enable-query=false','management-server-enabled=false','view-distance=6','simulation-distance=5','level-name=probe')
    [IO.File]::WriteAllLines("$location\server.properties",$props,$Utf)
    $info=[Diagnostics.ProcessStartInfo]::new($Java,'-Xms2G -Xmx5G -XX:+UseZGC -XX:ActiveProcessorCount=8 -jar fabric-server-launch.jar nogui')
    $info.WorkingDirectory=$location
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$true
    $proc=[Diagnostics.Process]::Start($info)
    $log=Join-Path $location 'logs\latest.log'
    $ready=$false
    try {
        for ($i=0; $i -lt 240; $i++) {
            if ($proc.WaitForExit(500)) { break }
            if ([IO.File]::Exists($log) -and (Select-String -Quiet -LiteralPath $log -Pattern 'Done \(')) { $ready=$true; break }
        }
        if ($ready) {
            Start-Sleep 3
            $proc.StandardInput.WriteLine('spark tps')
            $proc.StandardInput.WriteLine('chunky selection')
            $proc.StandardInput.WriteLine('save-all flush')
            Start-Sleep 4
        }
    } finally {
        if (!$proc.HasExited) { $proc.StandardInput.WriteLine('stop'); $null=$proc.WaitForExit(90000) }
    }
    if (!$ready -or !$proc.HasExited -or $proc.ExitCode -ne 0) { throw "Не пройден запуск или остановка. См. $location" }
    $lines=Get-Content -LiteralPath $log -Encoding UTF8
    if (($lines -match '/(ERROR|FATAL)\]') -or !($lines -match 'TPS from last') -or !($lines -match '\[Chunky\]') -or !($lines -match 'Saved the game')) { throw "Проверка не прошла. См. $log" }
    Write-Information -InformationAction Continue -MessageData "Тест запуска и сохранения пройден в $location"
}
function Get-McRelease($item) {
    $id=$item.project
    if ($id -notmatch '^[A-Za-z0-9]{8}$') { throw 'Неверный ID проекта.' }
    $url="https://api.modrinth.com/v2/project/$id/version?game_versions=%5B%2226.4%22%5D"
    $result=Invoke-RestMethod -Uri $url -UserAgent $agent -TimeoutSec 35
    $candidate=$result | Where-Object {
        $_.project_id -eq $id -and $_.version_type -eq 'release' -and $_.loaders -contains 'fabric' -and $_.game_versions -contains '26.4'
    } | Sort-Object { [DateTimeOffset]$_.date_published } -Descending | Select-Object -First 1
    if (!$candidate) { throw "Релиз не найден для $id." }
    if ($candidate.id -eq $item.release -or [DateTimeOffset]$candidate.date_published -le [DateTimeOffset]$item.date) { return $item }
    $f=$candidate.files | Where-Object primary | Select-Object -First 1
    if ($f.url -notlike "https://cdn.modrinth.com/data/$id/versions/*" -or $f.filename -notmatch '^[\w.\-+]+\.jar$' -or $f.hashes.sha512 -notmatch '^[a-f0-9]{128}$') {throw "Некорректный файл $id"}
    foreach ($d in $candidate.dependencies) {
        if ($d.dependency_type -eq 'required' -and $d.project_id -notin $current.project) { throw "Новая зависимость $($d.project_id). Ручная проверка обязательна." }
    }
    [pscustomobject]@{slug=$item.slug;project=$id;release=$candidate.id;version=$candidate.version_number;date=([DateTimeOffset]$candidate.date_published).ToUniversalTime().ToString('o');filename=$f.filename;sha512=$f.hashes.sha512;sha1=$f.hashes.sha1;size=$f.size;url=$f.url}
}
function Invoke-McUpdate {
    if ([IO.File]::Exists("$State\update.pending")) { throw 'Предыдущая установка не закончена. Изучите state\update.pending.' }
    $current=@([IO.File]::ReadAllText($manifest) | ConvertFrom-Json | ForEach-Object {$_})
    # Локальный мод не публикуется на Modrinth. Проверяем и переносим его без обновления.
    $pingFile='TrailPing-1.1.0+mc26.4-fabric.jar'
    $pingHash='6A02A54A8F6CEF31642096740EA6FE63C2DCDE6350ED474DCA68DFE5CEF47074ED4510B8C05A13C0FB7C67A0E80640CAA05F78CBA58DCBE12DB7059B3312AC83'
    $pingPath=Join-Path $modsDir $pingFile
    if (!(Test-Path -LiteralPath $pingPath -PathType Leaf) -or (Get-FileHash -LiteralPath $pingPath -Algorithm SHA512).Hash -ne $pingHash) { throw 'Проверьте файл Trail Ping. Обновление отменено.' }
    if ($current.Count -ne 7 -or @(Get-ChildItem -LiteralPath $modsDir -Force).Count -ne ($current.Count + 1)) { throw 'Состав mods изменился. Автоматическая замена отменена.' }
    $new=@()
    foreach ($item in $current) {
        if ($item.filename -notmatch '^[\w.\-+]+\.jar$' -or (Get-FileHash -LiteralPath "$modsDir\$($item.filename)" -Algorithm SHA512).Hash -ne $item.sha512) { throw "Проверьте $($item.slug). Файл изменился." }
        $r=Get-McRelease $item
        $new+=$r
        Write-Information -InformationAction Continue -MessageData "$($item.slug)   $($item.version) -> $($r.version)"
    }
    $changes=@($new | Where-Object { $_.release -notin $current.release })
    if (!$changes.Count) { Write-Information -InformationAction Continue -MessageData 'Стабильных обновлений модов Fabric для 26.4 нет.'; return }
    if ($CheckOnly) { Write-Information -InformationAction Continue -MessageData "Найдено обновлений $($changes.Count). Файлы не изменены."; return }
    if ((Read-Host 'Оставить Minecraft 26.4, обновить перечисленные моды после копии и теста? Введите YES') -ne 'YES') { return }
    $snapshot=New-McBackup
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $stage=Join-Path $Root "mods-new-$stamp"
    $old=Join-Path $Root "mods-old-$stamp"
    $null=New-Item -ItemType Directory -Path $stage
    foreach ($i in $new) {
        $path=Join-Path $stage $i.filename
        if ($i.release -in $current.release) { Copy-Item -LiteralPath "$modsDir\$($i.filename)" -Destination $path }
        else { Invoke-WebRequest -UseBasicParsing -Uri $i.url -UserAgent $agent -TimeoutSec 150 -OutFile $path }
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA512).Hash -ne $i.sha512) { throw "Ошибка SHA-512 $path" }
    }
    Copy-Item -LiteralPath $pingPath -Destination $stage
    if ((Get-FileHash -LiteralPath (Join-Path $stage $pingFile) -Algorithm SHA512).Hash -ne $pingHash) { throw 'Ошибка при копировании Trail Ping.' }
    Test-McCandidate $stage
    foreach ($p in $modsDir,$stage) {
        $dir=Get-Item -LiteralPath $p -Force
        if ($dir.Parent.FullName -ne $Root -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Небезопасный путь.'}
    }
    $flag=Join-Path $State 'update.pending'
    Save-McText $flag "Previous = $old, candidate = $stage, backup = $snapshot"
    Rename-Item -LiteralPath $modsDir -NewName (Split-Path $old -Leaf)
    try {
        Rename-Item -LiteralPath $stage -NewName 'mods'
        Save-McText $manifest (ConvertTo-Json -InputObject $new -Depth 7)
    } catch {
        if (Test-Path -LiteralPath $modsDir) { Rename-Item -LiteralPath $modsDir -NewName (Split-Path $stage -Leaf) }
        Rename-Item -LiteralPath $old -NewName 'mods'
        [IO.File]::Delete($flag)
        throw
    }
    [IO.File]::Delete($flag)
    Write-Information -InformationAction Continue -MessageData "Готово. Предыдущий набор сохранён в $old. Сверьте версии Fabric API и DH на клиенте."
}
$lock=$null
try {
    if (!$CheckOnly) { $lock=Enter-McLock }
    Invoke-McUpdate
} finally { if ($lock) { $lock.Dispose() } }
