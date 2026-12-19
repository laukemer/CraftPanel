# Crossplay is deliberately opt-in. No address, JAR URL or digest supplied by the UI is trusted.
function Get-CrossplayAddresses {
    foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -notin 'Ethernet','Wireless80211','GigabitEthernet') {continue}
        foreach ($u in $nic.GetIPProperties().UnicastAddresses) {
            $ip=$u.Address.ToString()
            if ($ip -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') {$ip}
        }
    }
}
function Test-CrossplayBinding($request) {
    $port=[int]$request.port
    if ($request.address -isnot [string] -or $request.address -cnotin @(Get-CrossplayAddresses) -or $port -lt 1024 -or $port -gt 65535 -or $port -eq $ServerPort) {
        throw 'Нужны частный адрес этого ПК и отдельный порт Bedrock от 1024 до 65535.'
    }
    $ips=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    if (($ips.GetActiveTcpListeners()+$ips.GetActiveUdpListeners()) | Where-Object Port -eq $port) {
        throw "Порт $port уже занят. Укажите свободный порт TCP и UDP."
    }
    $props=Read-MetaText "$Root\server.properties"
    $auth=[regex]::Matches($props,'(?im)^[ \t]*online-mode\b[^\r\n]*')
    if ($auth.Count -ne 1 -or $auth[0].Value -cnotmatch '^online-mode=true\s*$') {
        throw 'Сначала включите online-mode в настройках Java-сервера.'
    }
}
function Get-GeyserBuild([string]$project,[string]$platform) {
    $base="https://download.geysermc.org/v2/projects/$project/versions"
    $b=Get-ContentHttp "$base/latest/builds/latest"
    $f=$b.downloads.$platform
    if ($b.project_id -cne $project -or $b.version -notmatch '^\d+\.\d+\.\d+$' -or $b.build -notmatch '^\d+$' -or $b.channel -ne 'default' -or
        $f.name -ine "$project-$platform.jar" -or $f.sha256 -notmatch '^[a-f0-9]{64}$') {
        throw "Нет проверяемой сборки $project для $platform."
    }
    return @{title=$b.project_name;label="$($b.version)-b$($b.build)";name=$f.name;hash=$f.sha256;deps=@();
        url="$base/$($b.version)/builds/$($b.build)/downloads/$platform"}
}
function Get-CrossplayPlan {
    $isMod=$cp.core -eq 'fabric'
    $platform=if($isMod){'fabric'}else{'spigot'}
    $geyser=Get-GeyserBuild 'geyser' $platform
    # Match the exact build to the publisher's Java protocol and platform annotations.
    $endpoint='https://api.modrinth.com/v2/project/wKkoqHrH/version?limit=1&loaders='
    $protocol=@(Get-ContentHttp ($endpoint+'%5B%22fabric%22%5D'))[0]
    $target=if($isMod){$protocol}else{@(Get-ContentHttp ($endpoint+'%5B%22spigot%22%5D'))[0]}
    if ($target.version_number -cne $geyser.label -or $protocol.version_number -cne $geyser.label -or !$protocol.game_versions) {
        throw 'GeyserMC и Modrinth пока показывают разные выпуски. Повторите проверку позже.'
    }
    $java=@($protocol.game_versions)[0]
    if ($Version -notin $target.game_versions -or ($isMod -and $Version -notin $protocol.game_versions)) {
        throw "Geyser $($geyser.label) не подтверждает совместимость с $Core $Version. Текущий протокол Java — $java. Установка отменена."
    }
    $config=if($isMod){'config/Geyser-Fabric/config.yml'}else{'plugins/Geyser-Spigot/config.yml'}
    $files=@($geyser)
    if ($isMod) {
        $gate=@(Get-ContentReleases modrinth bWrNNfkb)[0]
        if (!$gate) {throw "Нет стабильного Floodgate для Fabric $Version."}
        $files+=$gate
        $dependency='P7dR8mSH'
    } else {
        $files+=Get-GeyserBuild 'floodgate' 'spigot'
        $dependency=if($Version -notin $protocol.game_versions){'P1OZGk5p'}
    }
    if ($dependency) {
        $lib=@(Get-ContentReleases modrinth $dependency)[0]
        if (!$lib) {throw 'Нет стабильной зависимости Fabric API или ViaVersion для этого сервера.'}
        if (!$isMod -and $java -notin (Get-ContentHttp "https://api.modrinth.com/v2/version/$($lib.rel)").game_versions) {
            throw "ViaVersion не подтверждает поддержку Java Edition $java."
        }
        $files+=$lib
    }
    if (@($files | Where-Object {$_.deps.Count}).Count) {throw 'Список зависимостей изменился. Проверьте выпуски вручную.'}
    return @{files=$files;config=$config;java=$java;proof=($files.hash -join '.');beta=($target.version_type -ne 'release')}
}
function Test-CrossplayLoader([string]$path) {
    $z=[IO.Compression.ZipFile]::OpenRead($path)
    try { $m=(Read-ContentEntry ($z.GetEntry('fabric.mod.json')) | ConvertFrom-Json) }
    finally {$z.Dispose()}
    $loader=[string]$m.depends.fabricloader
    if (!$loader -or $loader -eq '*') {return}
    $installed=(Read-MetaText (Get-ContentPath '.craftpanel/engine.json') | ConvertFrom-Json).build
    if ($loader -notmatch '^>=(\d+\.\d+\.\d+)$' -or !$installed -or [version]$installed -lt [version]$Matches[1]) {
        throw "Для $($m.id) требуется Fabric Loader $loader. Проверьте сборку ядра в CraftPanel."
    }
}
function Invoke-Crossplay($request) {
    if ($request.op -notin 'crossplayCheck','crossplayInstall') {throw 'Неизвестная операция.'}
    if ($Core -notin 'Fabric','Paper','Purpur','Spigot' -or $Server.major -lt 21) {throw 'Требуется совместимый сервер Paper, Purpur, Spigot или Fabric с Java 21 или новее.'}
    $install=$request.op -eq 'crossplayInstall'
    if ($install -and ($request.confirm -cne 'BEDROCK_LAN' -or !$request.proof)) {throw 'Подтвердите установку и открытие игрового порта в LAN.'}
    $cp=New-ContentContext $Root $Version $Core
    if ($install) {$lock=Enter-McLock}
    try {
        if ($install) {Test-CrossplayBinding $request}
        Read-ContentInventory
        foreach ($item in $cp.inventory.Values) {
            if ($item.jarId -match '^(geyser|floodgate)' -or $item.name -match '^(geyser|floodgate)') {
                throw 'Обнаружен Geyser или Floodgate. Новая установка не требуется. Проверьте каталог и настройки существующих компонентов.'
            }
        }
        $plan=Get-CrossplayPlan
        if ([IO.File]::Exists((Get-ContentPath $plan.config))) {throw "Уже существует $($plan.config). Старая конфигурация сохранена."}
        if (!$install) {
            return @{proof=$plan.proof;beta=$plan.beta;java=$plan.java;config=$plan.config;addresses=@(Get-CrossplayAddresses | Sort-Object -Unique)
                files=@($plan.files | ForEach-Object {"$($_.title) $($_.label)"})}
        }
        if ($request.proof -isnot [string] -or $request.proof -cne $plan.proof) {throw 'Сборки изменились. Повторите проверку совместимости.'}
        Start-ContentBatch
        try {
            foreach ($file in $plan.files) {
                if ($file.source -eq 'modrinth') {
                    $path=Save-ContentDownload $file
                } else {
                    $path=New-ContentScratch
                    Get-ContentHttp $file.url $path
                    if ((Get-ContentHash $path $file.hash) -ne $file.hash) {throw "Ошибка SHA-256 для $($file.name)."}
                }
                if ($cp.core -eq 'fabric') {Test-CrossplayLoader $path}
                Add-ContentJar $file $path
            }
            Test-CrossplayBinding $request
            $ip=$request.address
            $port=[int]$request.port
            $tmp=New-ContentScratch
            $yaml=@"
config-version: 12
bedrock:
  address: "$ip"
  port: $port
  clone-remote-port: false
  transport: nethernet
  signaling:
    mode: builtin
    advertise-addresses:
      - "$ip"
    stun-discovery: false
java:
  auth-type: floodgate
"@
            [IO.File]::WriteAllText($tmp,$yaml)
            Add-ContentWrite $plan.config $tmp $null
            $null=Complete-ContentInstall
            return "После запуска Bedrock будет доступен на $ip (TCP и UDP $port), если это разрешено брандмауэром. Проверьте журнал Geyser. Конфигурация — $($plan.config). Никому не передавайте key.pem и архивы с этим ключом."
        } finally {Clear-ContentScratch}
    } finally {if ($install) {$lock.Dispose()}}
}
