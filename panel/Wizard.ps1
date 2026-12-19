# CraftPanel's Windows PowerShell 5.1 provisioning module.
# Never accept download URLs, executables, loader flags or raw properties from the WebView.
$script:WizardBase = Join-Path $env:LOCALAPPDATA 'CraftPanel'
$script:WizardUtf = [Text.UTF8Encoding]::new($false)
$script:WizardVersion=if($PanelVersion){$PanelVersion}elseif([IO.File]::Exists("$PSScriptRoot\version.txt")){[IO.File]::ReadAllText("$PSScriptRoot\version.txt").Trim()}else{'dev'}
$script:WizardAgent = "CraftPanel/$script:WizardVersion (Windows desktop)"
. "$PSScriptRoot\VersionHistory.ps1"
$script:NoEngineCache=$false
$script:WizardSources = @('piston-meta.mojang.com','piston-data.mojang.com','launcher.mojang.com','meta.fabricmc.net',
    'api.purpurmc.org','fill.papermc.io','fill-data.papermc.io','files.minecraftforge.net','maven.minecraftforge.net',
    'maven.neoforged.net','api.adoptium.net','api.github.com','github.com','release-assets.githubusercontent.com','objects.githubusercontent.com','hub.spigotmc.org')
. "$PSScriptRoot\Engines.ps1"
function Test-WizardCancel {
    if($script:WizardProgressFile -and [IO.File]::Exists($script:WizardProgressFile+'.cancel')){throw 'Установка отменена.'}
}
function Set-WizardProgress([string]$Label,[int]$Percent) {
    if (!$script:WizardProgressFile) { return }
    if($Percent -lt 100){Test-WizardCancel}
    try {
        $json=ConvertTo-Json -InputObject @{label=$Label; percent=$Percent} -Compress
        [IO.File]::WriteAllText($script:WizardProgressFile,$json,$script:WizardUtf)
    } catch { }
}
function Get-WizardData([string]$Url,[string]$OutFile='', [string]$Hash='', [string]$Algorithm='SHA256', [int]$MaxMB=10, [string]$Label='',[int]$Start=0,[int]$End=0) {
    $uri=[uri]$Url
    $response=$null
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::SystemDefault
    for ($i=0;$i -lt 7;$i++) {
        if (!$uri.IsAbsoluteUri -or $uri.Scheme -cne 'https' -or $uri.Port -ne 443 -or $uri.UserInfo -or $uri.Host -notin $script:WizardSources) { throw 'Источник загрузки не разрешён.' }
        $web=[Net.HttpWebRequest]::Create($uri)
        $web.AllowAutoRedirect=$false
        $web.UserAgent=if($uri.Host -in 'fill.papermc.io','fill-data.papermc.io'){$script:WizardPaperAgent}else{$script:WizardAgent}
        if($EngineCatalogState -and !$OutFile){$web.Timeout=18000;$web.ReadWriteTimeout=18000}
        else{$web.Timeout=35000; $web.ReadWriteTimeout=60000}
        try { $response=$web.GetResponse() } catch { throw "Не удалось получить данные с $($uri.Host). $($_.Exception.Message)" }
        if ([int]$response.StatusCode -eq 200) { break }
        $next=$response.Headers['Location']; $response.Dispose(); $response=$null
        if (!$next) { throw "Ошибка загрузки с $($uri.Host)" }
        $uri=[uri]::new($uri,$next)
    }
    if (!$response) { throw 'Слишком много перенаправлений.' }
    $target=$null
    try {
        $length=$response.ContentLength
        if ($length -gt $MaxMB*1MB) { throw 'Файл превышает лимит размера.' }
        if ($OutFile) { $target=[IO.File]::Open($OutFile,'CreateNew','Write','None') }
        else { $target=[IO.MemoryStream]::new() }
        $stream=$response.GetResponseStream()
        $buffer=New-Object 'byte[]' 131072
        $last=$Start-1
        while (($read=$stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            Test-WizardCancel
            if ($target.Position+$read -gt $MaxMB*1MB) { throw 'Превышен лимит загрузки.' }
            $target.Write($buffer,0,$read)
            if ($Label -and $length -gt 0) {
                $pct=[int]($Start+($End-$Start)*$target.Position/$length)
                if ($last -ne $pct) { Set-WizardProgress $Label $pct; $last=$pct }
            }
        }
        if (!$target.Length -or ($length -gt 0 -and $length -ne $target.Length)) { throw 'Загрузка прервана. Попробуйте ещё раз.' }
        if (!$OutFile) { $body=$script:WizardUtf.GetString($target.ToArray()) }
    } finally {
        if ($target) { $target.Dispose() }
        $response.Dispose()
    }
    if ($Hash) {
        if ($OutFile) { $actual=(Get-FileHash -LiteralPath $OutFile -Algorithm $Algorithm).Hash }
        else {
            $ms=[IO.MemoryStream]::new($script:WizardUtf.GetBytes($body))
            try { $actual=(Get-FileHash -InputStream $ms -Algorithm $Algorithm).Hash } finally { $ms.Dispose() }
        }
        if ($actual -ne $Hash.Trim()) { throw "Не совпала контрольная сумма $Algorithm с $($uri.Host). Установка остановлена." }
    }
    if (!$OutFile) { return $body }
}
function Get-WizardJson([string]$Url) {
    ConvertFrom-Json -InputObject (Get-WizardData $Url) -ErrorAction Stop
}
function Test-WizardPath([string]$Path) {
    if (!$Path -or $Path -notmatch '^[A-Za-z]:[\\/]' -or $Path -match '[\x00-\x1f]') { throw 'Нужна локальная папка Windows.' }
    $p=[IO.DirectoryInfo]::new([IO.Path]::GetFullPath($Path))
    if (!$p.Parent -or !$p.Exists -or [IO.DriveInfo]::new($p.Root.Name).DriveType -notin 'Fixed','Removable') { throw 'Выберите папку на локальном диске.' }
    while ($p) {
        if ($p.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Ссылки и точки подключения каталогов не поддерживаются.' }
        $p=$p.Parent
    }
}
function Test-WizardJava([string]$Folder,[int]$Major,[switch]$Jdk) {
    try {
        $java=Join-Path $Folder 'bin\java.exe'
        if (![IO.File]::Exists($java) -or ![IO.File]::Exists("$Folder\release")) { return $false }
        if ($Jdk -and ![IO.File]::Exists("$Folder\bin\javac.exe")) { return $false }
        $info=[IO.File]::ReadAllText("$Folder\release")
        $pattern=if ($Major -eq 8) { '(?:1\.)?8' } else { [string]$Major }
        if ($info -notmatch ('(?m)^JAVA_VERSION="'+$pattern+'(?:[."]|-)') -or $info -notmatch '(?m)^OS_ARCH="(?:amd64|x86_64)"') { return $false }
        Test-WizardPath "$Folder\bin"
        if ([IO.File]::GetAttributes($java) -band [IO.FileAttributes]::ReparsePoint) { return $false }
        $sig=Get-AuthenticodeSignature -LiteralPath $java
        return ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -match 'CN=(Eclipse Foundation|Oracle America|Oracle Corporation|Microsoft Corporation|BellSoft|Azul Systems|Amazon)')
    } catch { return $false }
}
function Expand-WizardJdk([string]$Archive,[string]$Folder) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $size=0L
        foreach ($e in $zip.Entries) {
            $size+=$e.Length
            if ($size -gt 2GB -or $e.FullName -match '(^/|\\|:|(^|/)\.\.?(/|$)|//|[. ](/|$))' -or $e.FullName.Length -gt 200) { throw 'Неверный архив Java.' }
        }
    } finally { $zip.Dispose() }
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive,$Folder)
}
function Remove-WizardStage([string]$Base,[string]$Path) {
    $parent=[IO.Path]::GetFullPath($Base).TrimEnd('\')
    $actual=[IO.Path]::GetFullPath($Path)
    if (![IO.Directory]::Exists($actual)) { return }
    if ([IO.Path]::GetDirectoryName($actual) -ne $parent -or [IO.Path]::GetFileName($actual) -notmatch '^\.cp-[a-f0-9]{12}$') { throw 'Не удалось проверить временную папку.' }
    Test-WizardPath $actual
    if ((Get-ChildItem -LiteralPath $actual -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1)) { throw 'Ссылка во временной папке. Проверьте её вручную.' }
    Remove-Item -LiteralPath $actual -Recurse -Force
}
function WizardGetJava {
    param([ValidateRange(8,99)][int]$Major,[switch]$Install,[switch]$Jdk,[switch]$List)
    $cache=Join-Path $script:WizardBase 'Java'
    $places=@("$cache\$Major")
    if ($env:JAVA_HOME) { $places+=$env:JAVA_HOME }
    $bases=@("$env:ProgramFiles\Eclipse Adoptium","$env:ProgramFiles\Java","$env:ProgramFiles\Microsoft","$env:ProgramFiles\Zulu",
        "$env:USERPROFILE\Desktop\сервер\runtime")
    if ($Root -and $Root -match '^[A-Za-z]:\\') { $bases+=Join-Path $Root 'runtime' }
    foreach ($base in $bases) {
        if ([IO.Directory]::Exists($base)) {
            $places+=$base
            $places+=@(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Where-Object Name -Match '^(?:jdk|jre|zulu|java)' | Select-Object -ExpandProperty FullName)
        }
    }
    if($List){$places=@($places|Select-Object -Unique)}
    foreach ($loc in $places) {
        if (Test-WizardJava $loc $Major -Jdk:$Jdk) {
            $exe=Join-Path $loc 'bin\java.exe'
            if(!$List){return $exe}
            $exe
        }
    }
    if($List){return}
    if (!$Install) { return }
    $null=[IO.Directory]::CreateDirectory($cache)
    Test-WizardPath $cache
    if (Test-Path -LiteralPath "$cache\$Major") { throw "Установленная Java $Major не прошла проверку. Проверьте $cache\$Major." }
    $stage=Join-Path $cache ('.cp-'+[guid]::NewGuid().ToString('N').Substring(0,12))
    $null=New-Item -ItemType Directory -Path $stage
    try {
        Set-WizardProgress 'Загрузка Java' 8
        $data=Get-WizardJson "https://api.adoptium.net/v3/assets/latest/$Major/hotspot?architecture=x64&image_type=jdk&os=windows&vendor=eclipse"
        $pkg=@($data)[0].binary.package
        if ($pkg.link -notmatch "^https://github\.com/adoptium/temurin$Major-binaries/releases/download/.+\.zip$" -or $pkg.checksum -notmatch '^[0-9a-f]{64}$') { throw 'Нет проверенного JDK для этой версии Java.' }
        Get-WizardData $pkg.link "$stage\jdk.zip" $pkg.checksum SHA256 460 'Загрузка Java' 8 29
        Set-WizardProgress 'Проверка Java' 30
        Expand-WizardJdk "$stage\jdk.zip" "$stage\extract"
        $folders=@(Get-ChildItem -LiteralPath "$stage\extract" -Directory)
        if ($folders.Count -ne 1 -or !(Test-WizardJava $folders[0].FullName $Major -Jdk)) { throw 'Неверная подпись или версия Java.' }
        [IO.Directory]::Move($folders[0].FullName,"$cache\$Major")
        return "$cache\$Major\bin\java.exe"
    } finally { Remove-WizardStage $cache $stage }
}

function Get-WizardTemplates {
    @(
        @{id='custom';title='Своя конфигурация';desc='Выберите ядро и настройте всё с нуля.';core='Vanilla';heap=4}
        @{id='classic';title='Классическое выживание';desc='Обычный мир с деревнями, данжами и стандартными правилами.';core='Vanilla';heap=3}
        @{id='plus';title='Ваниль+';desc='Исследуйте новые руины, поселения и небольшие постройки.';core='Fabric';heap=4;projects=@('fabric-api','structory')}
        @{id='fast';title='Оптимизированное';desc='Оптимизация тиков и памяти без изменения механик мира.';core='Fabric';heap=4;projects=@('fabric-api','lithium','ferrite-core');sim=6}
        @{id='friends';title='С друзьями';desc='Восемь мест, белый список и выключенный PvP. После запуска добавьте друзей в список.';core='Vanilla';heap=3;players=8;pvp=$false;whitelist=$true}
        @{id='smp';title='Общий мир · SMP';desc='Приватные точки дома для игроков и защищённый спавн.';core='Purpur';heap=5;projects=@('homes-paper');spawn=32}
        @{id='rpg';title='RPG-выживание';desc='Развивайте характеристики, навыки и способности AuraSkills.';core='Purpur';heap=5;projects=@('auraskills')}
        @{id='tech';title='Техническое';desc='Исследуйте механики и проверяйте фермы с инструментами Carpet.';core='Fabric';heap=5;projects=@('fabric-api','carpet','lithium')}
        @{id='sky';title='SkyBlock';desc='Остров в пустоте, дерево и стартовый сундук с лавой и льдом.';core='Vanilla';heap=3;versions=@('1.21.1');pack='CraftPanel SkyBlock';world='flat';spawn=0}
        @{id='one';title='OneBlock';desc='Один источник ресурсов в пустоте. Сломайте центральный блок, чтобы получить следующий.';core='Vanilla';heap=3;versions=@('1.21.1');pack='CraftPanel OneBlock';world='flat';spawn=0}
        @{id='hard';title='Хардкор';desc='Сложный режим, одна жизнь и мир, который придётся беречь.';core='Vanilla';heap=4;hardcore=$true;difficulty='hard'}
        @{id='modded';title='Модовое выживание';desc='Новые постройки и инструменты Carpet с оптимизациями Lithium.';core='Fabric';heap=6;projects=@('fabric-api','lithium','carpet','structory')}
        @{id='chaos';title='Анархия';desc='PvP, высокая сложность и открытый спавн. Проверка аккаунтов остаётся включённой.';core='Vanilla';heap=5;spawn=0;difficulty='hard'}
        @{id='build';title='Творческий';desc='Строительство на плоскости с WorldEdit для операторов.';core='Purpur';heap=4;projects=@('worldedit');mode='creative';world='flat';pvp=$false}
    )
}
function Get-WizardVersions([switch]$Experimental,[switch]$Archive) {
    $manifest=Get-EngineMeta $script:GameManifest
    $list=@(foreach($row in $manifest.versions){
        if($row.id -cnotmatch $script:EngineGameId){continue}
        if($row.type -cne 'release' -and !($Experimental -and $row.type -ceq 'snapshot')){continue}
        # Mojang supplies only a client for releases through 1.2.4. The history browser
        # keeps those entries and verifies downloads.server for the exact selection.
        if($row.id -match '^1\.(?:0|1|2\.[1-4])$'){continue}
        if(!$Archive -and (Get-GameBaseline $row.id) -lt [version]'1.18.2'){continue}
        if($EngineCatalogState -and $EngineCatalogState.beta -and $row.type -cne 'release'){$EngineCatalogState.beta[$row.id]=$true}
        $row
    })
    if (!$list.Count) { throw 'Не удалось прочитать список релизов Minecraft.' }
    return $list
}
function Get-WizardCore([string]$Game,[string]$Kind,[string]$Contact,[string]$Build='',[string]$Custom='') {
    Resolve-EngineFile $Game $Kind $Contact $Build $Custom
}
function Test-WizardJar([string]$Path) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $jar=[IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $manifest=$jar.GetEntry('META-INF/MANIFEST.MF')
        if (!$manifest -or $manifest.Length -gt 3MB) { throw 'Нет манифеста JAR.' }
        $r=[IO.StreamReader]::new($manifest.Open())
        try { if ($r.ReadToEnd() -notmatch '(?im)^Main-Class:\s+[\w.$]+') { throw 'Нет точки входа сервера.' } } finally { $r.Dispose() }
    } finally { $jar.Dispose() }
}
function Start-WizardInstaller([string]$Folder,[string]$Java,[string]$Params,[string]$Kind) {
    $psi=[Diagnostics.ProcessStartInfo]::new($Java,$Params)
    $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
    $psi.WorkingDirectory=$Folder
    $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true
    $psi.EnvironmentVariables['JAVA_HOME']=Split-Path -Parent (Split-Path -Parent $Java)
    $psi.EnvironmentVariables['PATH']=(Split-Path -Parent $Java)+';'+$env:PATH
    foreach ($var in 'JDK_JAVA_OPTIONS','JAVA_TOOL_OPTIONS','_JAVA_OPTIONS','CURSEFORGE_API_KEY') { $psi.EnvironmentVariables.Remove($var) }
    $p=[Diagnostics.Process]::Start($psi)
    try {
        $stdout=$p.StandardOutput.ReadToEndAsync()
        $stderr=$p.StandardError.ReadToEndAsync()
        $p.WaitForExit()
        if ($p.ExitCode -ne 0) {
            $summary=($stdout.Result + [Environment]::NewLine + $stderr.Result).Trim()
            if ($summary.Length -gt 1100) { $summary=$summary.Substring($summary.Length-1100) }
            throw "Ошибка установщика $Kind ($($p.ExitCode)). $summary"
        }
    } finally { $p.Dispose() }
}
function Install-WizardCore([string]$Folder,[string]$Kind,[string]$Game,[string]$Java,$Files) {
    Set-WizardProgress 'Загрузка ядра' 35
    $fix=Get-GameLogFix $Game $Kind
    if($fix.file -and !$Files.custom){
        $dir=Join-Path $Folder '.craftpanel'
        $null=[IO.Directory]::CreateDirectory($dir)
        Test-WizardPath $dir
        Get-WizardData "https://launcher.mojang.com/v1/objects/$($fix.sha1)/$($fix.file)" (Join-Path $dir $fix.file) $fix.sha1 SHA1 1
        $Files.mojangLog=$true
    }
    if($Files.custom){
        [IO.File]::Copy($Files.custom,"$Folder\server.jar")
        if((Get-FileHash "$Folder\server.jar").Hash -ne $Files.hash){throw 'Содержимое JAR изменилось.'}
        Test-WizardJar "$Folder\server.jar"
        return
    }
    switch ($Kind) {
        {$_ -in $script:EngineNative}{Install-EngineNative $Folder $Kind $Files}
        'Quilt' {
            Get-WizardData $Files.vanilla.url "$Folder\server.jar" $Files.vanilla.sha1 SHA1 200 'Minecraft' 35 50
            Test-WizardJar "$Folder\server.jar"
            Get-WizardData $Files.url "$Folder\installer.jar" $Files.hash SHA256 35 'Quilt Installer' 50 58
            Test-WizardJar "$Folder\installer.jar"
            Start-WizardInstaller $Folder $Java "-jar installer.jar install server $Game $($Files.build) --install-dir=." $Kind
            Test-WizardJar "$Folder\quilt-server-launch.jar"
            [IO.File]::Delete("$Folder\installer.jar")
        }
        'Banner' {
            Install-WizardCore $Folder 'Fabric' $Game $Java $Files.base
            Get-WizardData $Files.url "$Folder\mods\banner.jar" $Files.hash SHA256 90 'Banner' 65 70
        }
        'Fabric' {
            Get-WizardData $Files.vanilla.url "$Folder\server.jar" $Files.vanilla.sha1 SHA1 200 'Загрузка Minecraft' 35 60
            Test-WizardJar "$Folder\server.jar"
            Get-WizardData $Files.url "$Folder\fabric-server-launch.jar" '' SHA256 10 'Загрузка Fabric' 60 65
            Test-WizardJar "$Folder\fabric-server-launch.jar"
            [IO.File]::WriteAllText("$Folder\fabric-server-launcher.properties",'serverJar=server.jar'+[Environment]::NewLine,$script:WizardUtf)
        }
        {$_ -in 'Spigot','CraftBukkit'} {
            $tools=Join-Path $Folder ('.cp-'+[guid]::NewGuid().ToString('N').Substring(0,12))
            $null=New-Item -ItemType Directory -Path $tools
            Get-WizardData $Files.url "$tools\BuildTools.jar" $Files.hash $Files.algorithm 25 'Загрузка BuildTools' 35 42
            Test-WizardJar "$tools\BuildTools.jar"
            Set-WizardProgress "Сборка $Kind" 45
            Start-WizardInstaller $tools $Java "-jar BuildTools.jar --rev $Game --compile $($Kind.ToUpperInvariant())" $Kind
            $jar=Join-Path $tools "$($Kind.ToLowerInvariant())-$Game.jar"
            Test-WizardJar $jar
            [IO.File]::Move($jar,"$Folder\server.jar")
            Remove-WizardStage $Folder $tools
        }
        {$_ -in 'Forge','NeoForge'} {
            Get-WizardData $Files.url "$Folder\installer.jar" $Files.hash $Files.algorithm 100 'Загрузка установщика' 35 48
            Test-WizardJar "$Folder\installer.jar"
            Set-WizardProgress 'Установка загрузчика и библиотек' 52
            Start-WizardInstaller $Folder $Java '-jar installer.jar --installServer' $Kind
            if (![IO.File]::Exists((Join-Path $Folder $Files.argFile))) { throw "Установщик $Kind не создал файл запуска $($Files.argFile)." }
            [IO.File]::Delete("$Folder\installer.jar")
        }
        default {
            Get-WizardData $Files.url "$Folder\server.jar" $Files.hash $Files.algorithm 240 'Загрузка ядра' 35 67
            Test-WizardJar "$Folder\server.jar"
        }
    }
    if ($Kind -in 'Fabric','Forge','NeoForge','Quilt','Arclight','Mohist') { $null=[IO.Directory]::CreateDirectory("$Folder\mods") }
    if ($Kind -in 'Paper','Purpur','Spigot','CraftBukkit','Pufferfish','Leaves','Folia','Sponge','Mohist','Arclight','Banner','Velocity','BungeeCord','Waterfall','PocketMine-MP','PowerNukkitX') { $null=[IO.Directory]::CreateDirectory("$Folder\plugins") }
}
function New-WizardIsland([string]$Folder,[bool]$OneBlock) {
    $pack=Join-Path $Folder 'world\datapacks\craftpanel_island'
    $tags="$pack\data\minecraft\tags\function"
    $fn="$pack\data\craftpanel\function"
    $null=[IO.Directory]::CreateDirectory($tags); $null=[IO.Directory]::CreateDirectory($fn)
    [IO.File]::WriteAllText("$pack\pack.mcmeta",'{"pack":{"pack_format":48,"description":"CraftPanel Islands 1.21.1"}}',$script:WizardUtf)
    [IO.File]::WriteAllText("$tags\load.json",'{"values":["craftpanel:load"]}',$script:WizardUtf)
    [IO.File]::WriteAllText("$tags\tick.json",'{"values":["craftpanel:tick"]}',$script:WizardUtf)
    $load=@('execute unless data storage craftpanel:island ready run forceload add 8 8')
    $tick=@('execute unless data storage craftpanel:island ready if loaded 8 80 8 run function craftpanel:setup')
    $init=@('setworldspawn 8 81 8','gamerule spawnRadius 0')
    if ($OneBlock) {
        $init+=@('fill 7 80 7 9 80 9 minecraft:oak_planks','setblock 8 80 8 minecraft:grass_block','setblock 8 79 8 minecraft:bedrock','scoreboard objectives add cp_resource dummy')
        $tick+='execute if loaded 8 80 8 if block 8 80 8 minecraft:air run function craftpanel:next'
        [IO.File]::WriteAllLines("$fn\next.mcfunction",[string[]]@(
            'execute store result score #draw cp_resource run random value 1..100',
            'execute if score #draw cp_resource matches 1..24 run setblock 8 80 8 minecraft:dirt',
            'execute if score #draw cp_resource matches 25..48 run setblock 8 80 8 minecraft:oak_log',
            'execute if score #draw cp_resource matches 49..63 run setblock 8 80 8 minecraft:stone',
            'execute if score #draw cp_resource matches 64..70 run setblock 8 80 8 minecraft:coal_ore',
            'execute if score #draw cp_resource matches 71..79 run setblock 8 80 8 minecraft:iron_ore',
            'execute if score #draw cp_resource matches 80..84 run setblock 8 80 8 minecraft:gold_ore',
            'execute if score #draw cp_resource matches 85..93 run setblock 8 80 8 minecraft:melon',
            'execute if score #draw cp_resource matches 94..97 run setblock 8 80 8 minecraft:gravel',
            'execute if score #draw cp_resource matches 98..99 run setblock 8 80 8 minecraft:obsidian',
            'execute if score #draw cp_resource matches 100 run setblock 8 80 8 minecraft:diamond_ore'
        ),$script:WizardUtf)
    } else {
        $init+=@('fill 5 78 5 11 79 11 minecraft:dirt','fill 5 80 5 11 80 11 minecraft:grass_block','setblock 8 77 8 minecraft:bedrock',
            'fill 8 84 8 12 85 12 minecraft:oak_leaves','fill 9 86 9 11 86 11 minecraft:oak_leaves','fill 10 81 10 10 85 10 minecraft:oak_log',
            'setblock 6 81 6 minecraft:chest','item replace block 6 81 6 container.0 with minecraft:lava_bucket','item replace block 6 81 6 container.1 with minecraft:ice 2',
            'item replace block 6 81 6 container.2 with minecraft:melon_seeds 2','item replace block 6 81 6 container.3 with minecraft:bread 4','item replace block 6 81 6 container.4 with minecraft:oak_sapling')
    }
    $init+=@('data modify storage craftpanel:island ready set value 1b','forceload remove 8 8')
    [IO.File]::WriteAllLines("$fn\load.mcfunction",[string[]]$load,$script:WizardUtf)
    [IO.File]::WriteAllLines("$fn\setup.mcfunction",[string[]]$init,$script:WizardUtf)
    [IO.File]::WriteAllLines("$fn\tick.mcfunction",[string[]]$tick,$script:WizardUtf)
}
function ConvertTo-WizardString([string]$Value) {
    [regex]::Replace($Value,'[^\x21-\x7e]|[\\:=]',{param($m) '\u{0:x4}' -f [int][char]$m.Value})
}
function Get-WizardInteger($Value,[int]$Lo,[int]$Hi,[string]$Label) {
    if ([string]$Value -notmatch '^\d{1,6}$' -or [int]$Value -lt $Lo -or [int]$Value -gt $Hi) { throw "$Label — от $Lo до $Hi." }
    return [int]$Value
}
function Test-WizardRequest($Req) {
    $tpl=Get-WizardTemplates | Where-Object id -CEQ $Req.template | Select-Object -First 1
    if (!$tpl -or ($tpl.id -ne 'custom' -and $tpl.core -cne $Req.core) -or ($tpl.versions -and $Req.version -cnotin $tpl.versions)) { throw 'Шаблон не соответствует версии или ядру.' }
    if ($Req.core -cnotin $script:WizardCores -or $Req.version -cnotmatch $script:EngineGameId) { throw 'Проверьте версию и ядро.' }
    if ([string]::IsNullOrWhiteSpace($Req.name) -or $Req.name.Length -gt 60 -or $Req.name -match '[\x00-\x1f]') { throw 'Введите название до 60 символов.' }
    if ($Req.motd.Length -gt 128 -or $Req.motd -match '[\x00-\x1f]') { throw 'Описание должно быть в одну строку до 128 знаков.' }
    if ($Req.seed.Length -gt 128 -or $Req.seed -match '[\x00-\x1f]') { throw 'Сид должен быть в одну строку до 128 знаков.' }
    $n=0L
    if ($Req.seed -match '^[+-]?\d+$' -and ![long]::TryParse($Req.seed,[ref]$n)) { throw 'Числовой сид выходит за пределы 64-битного целого.' }
    if ($Req.game -cnotin 'survival','creative','adventure','spectator' -or $Req.diff -cnotin 'peaceful','easy','normal','hard' -or $Req.world -cnotin 'normal','flat','large_biomes','amplified') { throw 'Проверьте настройки мира.' }
    foreach ($b in 'pvp','whitelist','hardcore','structures','flight','forceMode','localOnly','hidden','installJava','allowBeta') {
        if ($Req.$b -isnot [bool]) { throw "Проверьте $b." }
    }
    if ($Req.hardcore -and ($Req.game -ne 'survival' -or $Req.diff -ne 'hard')) { throw 'В хардкоре нужны выживание и высокая сложность.' }
    if ($tpl.pack -and ($Req.world -ne 'flat' -or $Req.structures -or [int]$Req.spawn -ne 0)) { throw 'Для острова нужна плоскость без структур и защиты спавна.' }
    $null=Get-WizardInteger $Req.heap 1 128 'Память'
    if($null -ne $Req.minHeap){$null=Get-WizardInteger $Req.minHeap 0 $Req.heap 'Стартовая память'}
    if($null -ne $Req.cpu){$null=Get-WizardInteger $Req.cpu 0 128 'Процессоры'}
    if($Req.gc -and $Req.gc -cnotin 'auto','g1','zgc'){throw 'Неизвестный сборщик мусора.'}
    if([int]$Req.cpu -gt 0 -and [int]$Req.major -lt 11){throw 'Настройка числа процессоров доступна с Java 11.'}
    if($Req.gc -eq 'zgc' -and [int]$Req.major -lt 16){throw 'ZGC требует Java 16 или новее.'}
    if(!$Req.major -and $Req.gc -in 'g1','zgc'){throw 'Для этой сборки настройки Java недоступны.'}
    if($Req.jarPath -and $Req.template -ne 'custom'){throw 'Выберите собственный сервер.'}
    $null=Get-WizardInteger $Req.port 1024 65535 'Порт'
    $null=Get-WizardInteger $Req.players 1 500 'Слоты'
    $features=Get-GameFeatures $Req.version
    if(($Req.game -in 'adventure','spectator' -and !$features[$Req.game]) -or
       ($Req.world -in 'large_biomes','amplified' -and !$features[$Req.world])){throw 'Выбранный режим или генерация недоступны для этой версии Minecraft.'}
    $null=Get-WizardInteger $Req.view 3 $features.maxView 'Дальность'
    if($features.simulation){$null=Get-WizardInteger $Req.sim 3 $Req.view 'Симуляция'}
    $null=Get-WizardInteger $Req.spawn 0 10000 'Защита спавна'
    $null=Get-WizardInteger $Req.idle 0 10080 'Простой'
    $null=Get-WizardInteger $Req.opLevel 1 4 'Уровень оператора'
    $network=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    $listeners=if($Req.core -in $script:EngineUDP){$network.GetActiveUdpListeners()}else{$network.GetActiveTcpListeners()}
    if (($listeners | Where-Object Port -eq $Req.port)) { throw "Порт $($Req.port) занят. Укажите свободный порт." }
    return $tpl
}
function Write-WizardConfig([string]$Folder,$Req,$Template) {
    if($Req.core -in $script:EngineUDP -or $Req.core -in $script:EngineProxy){return Write-EngineSpecialConfig $Folder $Req}
    $motd=if ($Req.motd) { $Req.motd } else { $Req.name }
    $map=[ordered]@{
        'motd'=ConvertTo-WizardString $motd
        'server-port'=[int]$Req.port
        'server-ip'=$(if ($Req.localOnly) { '127.0.0.1' } else { '' })
        'max-players'=[int]$Req.players
        'white-list'=$Req.whitelist
        'enforce-whitelist'=$Req.whitelist
        'gamemode'=$Req.game
        'difficulty'=$Req.diff
        'hardcore'=$Req.hardcore
        'level-name'='world'
        'level-seed'=ConvertTo-WizardString $Req.seed
        'level-type'=('minecraft\:'+$Req.world)
        'generate-structures'=$Req.structures
        'view-distance'=[int]$Req.view
        'simulation-distance'=[int]$Req.sim
        'allow-flight'=$Req.flight
        'force-gamemode'=$Req.forceMode
        'spawn-protection'=[int]$Req.spawn
        'op-permission-level'=[int]$Req.opLevel
        'player-idle-timeout'=[int]$Req.idle
        'hide-online-players'=$Req.hidden
        'online-mode'=$true
        'enable-status'=$true
        'enable-query'=$false
        'enable-rcon'=$false
    }
    $gameVersion=Get-GameBaseline $Req.version
    $features=Get-GameFeatures $Req.version
    $keys=@{simulation='simulation-distance';spawn='spawn-protection';forceMode='force-gamemode';hidden='hide-online-players';idle='player-idle-timeout';opLevel='op-permission-level'}
    foreach($key in $keys.Keys){if(!$features[$key]){$map.Remove($keys[$key])}}
    if($gameVersion -lt [version]'1.13'){$map.Remove('enforce-whitelist')}
    if($gameVersion -lt [version]'1.16'){$map.Remove('enable-status')}
    if($gameVersion -lt [version]'1.18'){
        $map['level-type']=@{normal='default';flat='flat';large_biomes='largeBiomes';amplified='amplified'}[$Req.world]
        if($gameVersion -lt [version]'1.13'){
            $map.gamemode=@{survival=0;creative=1;adventure=2;spectator=3}[$Req.game]
            $map.difficulty=@{peaceful=0;easy=1;normal=2;hard=3}[$Req.diff]
        }
    }
    if ($gameVersion -lt [version]'1.21.9') { $map.pvp=$Req.pvp }
    elseif (!$Req.pvp) { [IO.File]::WriteAllText("$Folder\.craftpanel-pvp-off",'Apply gamerule pvp false once on first start.',$script:WizardUtf) }
    if ($Template.pack) {
        $map['generator-settings']='{"biome":"minecraft:plains","layers":[{"height":1,"block":"minecraft:air"}],"features":false,"lakes":false}'
        New-WizardIsland $Folder ($Template.id -eq 'one')
    }elseif($Req.world -eq 'flat' -and $gameVersion -ge [version]'1.18'){
        $map['generator-settings']='{"biome":"minecraft:plains","layers":[{"height":1,"block":"minecraft:bedrock"},{"height":2,"block":"minecraft:dirt"},{"height":1,"block":"minecraft:grass_block"}],"features":false,"lakes":false}'
    }
    $lines=foreach ($k in $map.Keys) {
        $v=$map[$k]
        if ($v -is [bool]) { $v=$v.ToString().ToLowerInvariant() }
        "$k=$v"
    }
    [IO.File]::WriteAllLines("$Folder\server.properties",[string[]]$lines,$script:WizardUtf)
}

function New-WizardServer($Req,[string]$Destination) {
    if ($Req.eula -isnot [bool] -or !$Req.eula) { throw 'Для создания сервера необходимо принять Minecraft EULA.' }
    if (!$Destination -or ![string]::Equals($Destination.TrimEnd('\'),([string]$Req.path).TrimEnd('\'),[StringComparison]::OrdinalIgnoreCase)) { throw 'Повторно выберите папку через проводник.' }
    Test-WizardPath $Destination
    $base=[IO.Path]::GetFullPath($Destination).TrimEnd('\')
    if ($base.Length -gt 110) { throw 'Выберите более короткий путь, до 110 символов.' }
    if ([IO.Directory]::GetFileSystemEntries($base).Length -ne 0) { throw 'Папка не пуста. Выберите другую папку.' }
    Set-WizardProgress 'Проверка настроек' 2
    $tpl=Test-WizardRequest $Req
    $script:NoEngineCache=$true
    $files=Get-WizardCore $Req.version $Req.core $Req.contact $Req.build $Req.jarPath
    if ([string]$files.build -cne [string]$Req.build -or ($files.major -and $Req.major -notin @(Get-EngineRuntimes $Req.core $files.major $Req.version)) -or (!$files.major -and [int]$Req.major -ne 0)) { throw 'Доступная сборка изменилась. Вернитесь к выбору версии.' }
    if ($files.major -and $Req.major -lt 16 -and $Req.gc -eq 'zgc'){throw 'Выберите другой сборщик мусора для старой Java.'}
    if ($files.beta -and !$Req.allowBeta) { throw 'Подтвердите установку бета-версии.' }
    $java=if($files.major){WizardGetJava -Major ([int]$Req.major) -Jdk:($Req.core -in 'Spigot','CraftBukkit') -Install:$Req.installJava}else{''}
    if ($files.major -and !$java) { throw "Для этой сборки нужна Java $($files.major). Разрешите её загрузку." }
    $stage=Join-Path $base ('.cp-'+[guid]::NewGuid().ToString('N').Substring(0,12))
    $null=New-Item -ItemType Directory -Path $stage
    $preserve=$false
    try {
        Test-WizardPath $stage
        Install-WizardCore $stage $Req.core $Req.version $java $files
        Set-WizardProgress 'Установка компонентов' 72
        if ($tpl.projects) {
            . "$PSScriptRoot\Content.ps1"
            $null=Install-ContentBundle -ServerRoot $stage -GameVersion $Req.version -ServerCore $Req.core -Projects $tpl.projects
        }
        if($Req.pack){. "$PSScriptRoot\Packs.ps1";$null=Install-PanelPack $stage $Req}
        Set-WizardProgress 'Подготовка мира' 91
        Write-WizardConfig $stage $Req $tpl
        if($Req.theme){. "$PSScriptRoot\Themes.ps1";$null=Install-PanelTheme $stage $Req}
        Save-EngineDescriptor $stage $Req $files
        [IO.File]::WriteAllText("$stage\eula.txt",'eula=true'+[Environment]::NewLine,$script:WizardUtf)
        Test-WizardPath $stage
        if ([IO.Directory]::GetFileSystemEntries($base).Length -ne 1 -or
            (Get-ChildItem -LiteralPath $stage -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1)) { throw 'Во время установки содержимое папки изменилось.' }
        Set-WizardProgress 'Сохранение файлов' 96
        $moved=[Collections.Generic.List[string]]::new()
        try {
            foreach ($child in (Get-ChildItem -LiteralPath $stage -Force)) {
                $child.MoveTo((Join-Path $base $child.Name))
                $moved.Add($child.Name)
            }
        } catch {
            $reason=$_.Exception.Message
            $preserve=$true
            foreach ($name in $moved) { (Get-Item -LiteralPath (Join-Path $base $name) -Force).MoveTo((Join-Path $stage $name)) }
            $preserve=$false
            throw $reason
        }
        Set-WizardProgress 'Сервер создан' 100
        return [pscustomobject]@{
            path=$base; name=$Req.name.Trim(); java=$java; jar=$files.jar; argFile=$files.argFile
            version=$Req.version; core=$Req.core; major=$Req.major; heap=[int]$Req.heap; port=[int]$Req.port
        }
    } finally { if (!$preserve) { Remove-WizardStage $base $stage } }
}
function Invoke-WizardOperation($Req) {
    switch -Exact ($Req.op) {
        'wizardMeta' {
            $EngineCatalogState=@{force=($Req.force -eq $true);offline=$false;seen=@{}}
            if($Req.history -eq $true){return Get-GameHistory $Req}
            if($Req.java -eq $true){
                $info=Get-EngineMeta 'https://api.adoptium.net/v3/info/available_releases'
                return @{java=@($info.available_releases|Where-Object {$_ -in 8..99});lts=@($info.available_lts_releases|Where-Object {$_ -in 8..99});offline=$EngineCatalogState.offline}
            }
            $versions=@(Get-WizardVersions -Experimental:($Req.experimental -eq $true) | ForEach-Object {$_.id})
            return @{versions=$versions;templates=@(Get-WizardTemplates);cores=$script:WizardCores;offline=$EngineCatalogState.offline}
        }
        'wizardBuilds' {
            if($Req.probe -eq $true){return Get-HistoryEngine $Req}
            return Get-EngineChoices $Req
        }
        'wizardCheck' {
            $f=Get-WizardCore $Req.version $Req.core $Req.contact $Req.pickedBuild $Req.jarPath
            $runtimes=@(foreach($major in Get-EngineRuntimes $Req.core $f.major $Req.version){
                $exe=WizardGetJava -Major $major -Jdk:($Req.core -in 'Spigot','CraftBukkit')
                @{major=$major;installed=[bool]$exe}
            })
            return @{build=$f.build;major=$f.major;beta=$f.beta;installed=(!$f.major -or $runtimes[0].installed);runtimes=$runtimes;features=(Get-GameFeatures $Req.version)}
        }
        {$_ -in 'wizardCreate','wizardProgress','wizardCancel'} {
            if ($Req.job -cnotmatch '^[a-f0-9]{32}$') { throw 'Неверный номер установки.' }
            $folder=Join-Path $script:WizardBase 'Wizard'
            $null=[IO.Directory]::CreateDirectory($folder)
            Test-WizardPath $folder
            $file=Join-Path $folder ($Req.job+'.json')
            if ($Req.op -eq 'wizardCancel'){
                if([IO.File]::Exists($file) -and ![IO.File]::Exists($file+'.cancel')){[IO.File]::Open($file+'.cancel','CreateNew').Dispose()}
                return 'Отмена запрошена.'
            }
            if ($Req.op -eq 'wizardProgress') {
                try { return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file))) } catch { return @{} }
            }
            if (Test-Path -LiteralPath $file) { throw 'Эта установка уже выполняется.' }
            $script:WizardProgressFile=$file
            try { return New-WizardServer $Req $Root }
            finally {
                $script:WizardProgressFile=$null
                if([IO.File]::Exists($file+'.cancel')){[IO.File]::Delete($file+'.cancel')}
                if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
            }
        }
        default { throw 'Неизвестная операция мастера.' }
    }
}
