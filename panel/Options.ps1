# Only these properties may leave this process or be edited by the UI.
$Schema=[ordered]@{
    'motd'=@('Описание сервера','Основные',256)
    'max-players'=@('Максимум игроков','Основные',1,500)
    'gamemode'=@('Игровой режим','Основные','survival','creative','adventure','spectator')
    'difficulty'=@('Сложность','Основные','peaceful','easy','normal','hard')
    'hardcore'=@('Хардкор','Основные')
    'force-gamemode'=@('Задавать режим при входе','Основные')
    'allow-flight'=@('Разрешить полёт','Основные')
    'spawn-protection'=@('Защита спавна, блоков','Основные',0,10000)
    'player-idle-timeout'=@('Отключать за простой, мин · 0 выкл.','Основные',0,10080)
    'online-mode'=@('Проверять аккаунты Minecraft','Доступ')
    'enforce-secure-profile'=@('Требовать защищённый профиль','Доступ')
    'white-list'=@('Белый список','Доступ')
    'enforce-whitelist'=@('Отключать исключённых из списка','Доступ')
    'hide-online-players'=@('Скрывать имена в списке серверов','Доступ')
    'broadcast-console-to-ops'=@('Сообщать операторам о командах','Доступ')
    'op-permission-level'=@('Уровень прав новых операторов','Доступ',1,4)
    'function-permission-level'=@('Уровень прав функций','Доступ',1,4)
    'enable-code-of-conduct'=@('Запрашивать согласие с правилами','Доступ')
    'chat-spam-threshold-seconds'=@('Порог спама в чате, с','Доступ',0,3600)
    'command-spam-threshold-seconds'=@('Порог спама командами, с','Доступ',0,3600)
    'generate-structures'=@('Генерировать структуры','Генерация')
    'level-type'=@('Тип нового мира','Генерация','minecraft:normal','minecraft:flat','minecraft:large_biomes','minecraft:amplified','minecraft:single_biome_surface')
    'max-world-size'=@('Размер мира, блоков','Генерация',1,29999984)
    'region-file-compression'=@('Сжатие регионов','Генерация','deflate','lz4','none')
    'entity-broadcast-range-percentage'=@('Дальность сущностей, %','Система',10,1000)
    'max-tick-time'=@('Лимит одного тика, мс · −1 выкл.','Система',-1,2147483647)
    'max-chained-neighbor-updates'=@('Цепочка обновлений блоков','Система',-1,2147483647)
    'network-compression-threshold'=@('Сжатие сети, байт · −1 выкл.','Система',-1,2147483647)
    'rate-limit'=@('Лимит пакетов · 0 выкл.','Система',0,2147483647)
    'use-native-transport'=@('Нативный транспорт','Система')
    'accepts-transfers'=@('Принимать переносы игроков','Система')
    'resource-pack'=@('HTTPS-адрес набора','Ресурсы',2048)
    'resource-pack-id'=@('UUID набора','Ресурсы',36)
    'resource-pack-sha1'=@('SHA-1 набора','Ресурсы',40)
    'resource-pack-prompt'=@('Приглашение к установке (JSON)','Ресурсы',512)
    'require-resource-pack'=@('Требовать установку набора','Ресурсы')
    'bug-report-link'=@('HTTPS-адрес для ошибок','Ресурсы',2048)
}
function ConvertFrom-PanelText([string]$Value) {
    return [regex]::Replace($Value,'\\(?:u[0-9A-Fa-f]{4}|.)',{
        param($m)
        if ($m.Length -eq 6) { return [char][convert]::ToInt32($m.Value.Substring(2),16) }
        return $m.Value.Substring(1)
    })
}
function Get-PanelProperties {
    $out=@{}
    if (!$Server.legacy){
        $out=@{'server-port'=[string]$ServerPort;motd=$Server.name;'max-players'='20';'view-distance'='10';'simulation-distance'='10';gamemode='survival';difficulty='easy';hardcore='false';'white-list'='false';'online-mode'='true';'spawn-protection'='16'}
        if(![IO.File]::Exists("$Root\server.properties")){return $out}
    }
    foreach ($line in [IO.File]::ReadAllLines("$Root\server.properties")) {
        if ($line -match '^([\w-]+)=(.*)$' -and $Schema.Contains($Matches[1])) {
            $out[$Matches[1]]=ConvertFrom-PanelText $Matches[2]
        }
    }
    return $out
}
function Test-PanelValue([string]$Name,[string]$Value) {
    $spec=$Schema[$Name]
    if (!$spec -or $Value -match '[\x00-\x1f]') { throw "Недопустимый параметр $Name" }
    $errorText="Проверьте поле «$($spec[0])»."
    if ($spec.Count -eq 2) {
        if ($Value -cnotin 'true','false') { throw $errorText }
    } elseif ($spec.Count -eq 3) {
        if ($Value.Length -gt $spec[2]) { throw $errorText }
        if ($Value) {
            switch ($Name) {
                'resource-pack-id' { if ($Value -notmatch '^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$') { throw $errorText } }
                'resource-pack-sha1' { if ($Value -notmatch '^[a-f0-9]{40}$') { throw $errorText } }
                'resource-pack-prompt' { $null=ConvertFrom-Json -InputObject $Value -ErrorAction Stop }
                {$_ -in 'resource-pack','bug-report-link'} { if ($Value -notmatch '^https://[^\s]+$' -or ![Uri]::IsWellFormedUriString($Value,'Absolute')) { throw $errorText } }
            }
        }
    } elseif ($spec[2] -is [int]) {
        if ($Value -notmatch '^-?\d{1,10}$' -or [long]$Value -lt $spec[2] -or [long]$Value -gt $spec[3]) { throw $errorText }
        if ($Name -eq 'max-tick-time' -and [long]$Value -ne -1 -and [long]$Value -lt 1000) { throw 'Минимальное время тика 1000 мс.' }
    } elseif ($Value -cnotin $spec[2..($spec.Count-1)]) { throw $errorText }
}
function Save-PanelOptions($Request) {
    $guard=Enter-McLock
    try {
        if (Test-Path -LiteralPath "$State\update.pending") { throw 'Сначала завершите обслуживание.' }
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        if ($Request.op -eq 'profile') {
            $mode=[string]$Request.mode
            if (!$Profiles.ContainsKey($mode)) { throw 'Неизвестный профиль' }
            foreach ($key in $Profiles[$mode].Keys) {
                if ([string]$Profiles[$mode][$key] -cne [string]$Request.before.$key) { throw 'Профиль изменён извне. Обновите страницу.' }
            }
            $old=ConvertTo-Json $Profiles -Depth 4
            Set-McProfileValues $mode $Request.values
            Save-McText "$Root\backups\profiles-$stamp.json" $old
            Save-McText $ProfilePath (ConvertTo-Json $Profiles -Depth 4)
            return "Профиль $mode сохранён. Изменения вступят в силу при запуске."
        }
        $path="$Root\server.properties"
        $data=Read-MetaText $path
        $current=Get-PanelProperties
        foreach ($item in $Request.values.PSObject.Properties) {
            $key=$item.Name
            $value=[string]$item.Value
            Test-PanelValue $key $value
            if ($current[$key] -cne $Request.before.$key) { throw 'Настройки изменились извне. Обновите страницу.' }
            $pattern='(?m)^'+[regex]::Escape($key)+'=[^\r\n]*'
            if (!$Server.legacy -and ![regex]::IsMatch($data,$pattern)) { $data+=[Environment]::NewLine+$key+'='+[Environment]::NewLine }
            if ([regex]::Matches($data,$pattern).Count -ne 1) { throw "Значение $key отсутствует или встречается дважды." }
            $value=[regex]::Replace($value,'[^\x21-\x7e]|[\\:=]',{param($m) '\u{0:x4}' -f [int][char]$m.Value})
            $data=[regex]::Replace($data,$pattern,($key+'='+$value.Replace('$','$$')))
        }
        if ([IO.File]::Exists($path)){[IO.File]::Copy($path,"$Root\backups\settings-$stamp.properties")}
        if (!$Server.legacy -and $Request.values.'server-port'){$Server.port=[int]$Request.values.'server-port';Save-Registered $Server}
        Save-McText $path $data
        return 'Настройки сохранены. Предыдущий файл находится в backups.'
    } finally { $guard.Dispose() }
}
