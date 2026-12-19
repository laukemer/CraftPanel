$Utf=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\VersionHistory.ps1"
$PanelVersion=[IO.File]::ReadAllText("$PSScriptRoot\version.txt").Trim()
$ServiceHome=Join-Path $env:LOCALAPPDATA 'CraftPanel'
$RegistryPath=Join-Path $ServiceHome 'servers'
$null=[IO.Directory]::CreateDirectory($RegistryPath)
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression
function Assert-PlainPath([string]$Path) {
    $canon=[IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($canon -notmatch '^[A-Za-z]:\\[^:]+$' -or $canon -ne $Path.TrimEnd('\') -or ![IO.Directory]::Exists($canon)) { throw 'Выберите существующую локальную папку вне корня диска.' }
    $walk=[IO.DirectoryInfo]::new($canon)
    while($walk) {
        if ($walk.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Папка сервера не должна быть ссылкой.'}
        $walk=$walk.Parent
    }
    foreach($reserved in $env:WINDIR,$env:ProgramFiles,$PSScriptRoot,$ServiceHome) {
        if ($canon -eq $reserved -or $canon.StartsWith($reserved+'\',[StringComparison]::OrdinalIgnoreCase)) {throw 'Выберите отдельную папку для сервера.'}
    }
    foreach($child in 'logs\console.log','logs\java-stderr.log','logs\latest.log','logs\panel-launch.log','server.properties','eula.txt','logs','backups','state','config','mods','plugins','world','libraries','runtime','.craftpanel') {
        $p=Join-Path $canon $child
        if ((Test-Path -LiteralPath $p) -and ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint)) {throw "Обнаружена ссылка $child."}
    }
    return $canon
}
function Read-MetaText($path,$limit=131072) {
    if (![IO.File]::Exists($path)) {return ''}
    $item=[IO.FileInfo]::new($path)
    if ($item.Length -gt $limit -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw "Неподходящий файл $($item.Name)."}
    return [IO.File]::ReadAllText($path)
}
function Get-ServerFile([string]$Id) {
    if ($Id -cnotmatch '^[0-9a-f]{32}$') {throw 'Выберите сервер в библиотеке.'}
    return "$RegistryPath\$Id.json"
}
function Get-Registered([string]$Id) {
    $data=Read-MetaText (Get-ServerFile $Id)
    if (!$data){ throw 'Сервер не найден в библиотеке.' }
    return ($data|ConvertFrom-Json)
}
function Save-Registered($entry) {
    $file=Get-ServerFile $entry.id
    $staging=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    [IO.File]::WriteAllText($staging,($entry |ConvertTo-Json -Depth 6),$Utf)
    if ([IO.File]::Exists($file)){[IO.File]::Replace($staging,$file,[System.Management.Automation.Language.NullString]::Value)}
    else {[IO.File]::Move($staging,$file)}
}
function Test-Legacy([string]$path) {
    foreach($file in 'tools\guard\ServerConsole.class','tools\versions.json','tools\PanelProfiles.ps1','runtime\jdk-25.0.5.1+2\bin\java.exe','config\DistantHorizons.toml','fabric-server-launch.jar','server.jar'){
        if(![IO.File]::Exists("$path\$file")){return $false}
    }
    return $true
}
function Get-Library {
    foreach ($f in [IO.Directory]::GetFiles($RegistryPath,'*.json')) {
        $id=[IO.Path]::GetFileNameWithoutExtension($f)
        $entry=Get-Registered $id
        $running=$false
        $present=[IO.Directory]::Exists($entry.path)
        if ($present){
            $sessionPath=if($entry.legacy){'state\session.json'}else{'.craftpanel\session.json'}
            try {
                $active=Read-MetaText (Join-Path $entry.path $sessionPath) | ConvertFrom-Json
                if ($active.JavaPid) {
                    $proc=Get-Process -Id $active.JavaPid -ErrorAction SilentlyContinue
                    $running=($proc -and $proc.ProcessName -in 'java','bedrock_server','php' -and $proc.StartTime.ToUniversalTime().Ticks.ToString() -eq $active.Start)
                }
            } catch {}
        }
        [pscustomobject]@{id=$id;name=$entry.name;path=$entry.path;core=$entry.core;version=$entry.version;legacy=$entry.legacy;port=$entry.port;running=$running;present=$present;heap=$entry.heap}
    }
}
function Read-JarInfo($path) {
    $out=@{}
    if(![IO.File]::Exists($path)){return $out}
    $zip=[IO.Compression.ZipFile]::OpenRead($path)
    try{
        foreach ($name in 'version.json','META-INF/versions.list','META-INF/MANIFEST.MF','install.properties'){
            $z=$zip.GetEntry($name)
            if (!$z -or $z.Length -gt 262144){continue}
            $r=[IO.StreamReader]::new($z.Open())
            try {$str=$r.ReadToEnd()} finally {$r.Dispose()}
            if ($name -eq 'version.json'){
                $meta=$str|ConvertFrom-Json
                $out.version=$meta.id;$out.java=$meta.java_version
            } elseif($name -eq 'META-INF/versions.list' -and $str -match '\t([\w.-]+)\t') { $out.version=$Matches[1] }
            elseif($name -eq 'install.properties' -and $str -match '(?m)^game-version=([\w.-]+)'){$out.version=$Matches[1]}
            elseif($name -eq 'META-INF/MANIFEST.MF'){
                if($str -match '(?im)^(?:Main-Class|Implementation-Title):.*?(purpur|paper|fabric|spigot|neoforge|forge|quilt|folia)'){$out.core=$Matches[1]}
                elseif($str -match '(?im)^Main-Class: net.minecraft.'){$out.core='Vanilla'}
                if (!$out.version -and $str -match 'MC:\s*([\d.]+)'){$out.version=$Matches[1]}
            }
        }
        if($zip.GetEntry('net/minecraft/server/Main.class') -and !$out.core){$out.core='Vanilla'}
    } finally {$zip.Dispose()}
    return $out
}
function Get-RequiredJava([string]$mc) {
    if($mc -cnotmatch $script:EngineGameId){ throw 'Уточните номер релиза Minecraft.' }
    $n=Get-GameBaseline $mc
    if($n.Major -ge 26){return 25}
    if($n -ge [version]'1.20.5'){return 21}
    if($n -ge [version]'1.18'){return 17}
    if($n -ge [version]'1.17'){return 16}
    return 8
}
function Get-ServerProperty($text,$key,$fallback) {
    if($text -match ('(?m)^'+[regex]::Escape($key)+'=([^\r\n]*)')){
        $value=$Matches[1].Trim()
        if($key -eq 'server-ip'){return $value.Replace('\:',':')}
        return $value
    }
    return $fallback
}
function Test-WorldName([string]$n) {
    return ($n -cmatch '^[\p{L}\d _.-]{1,90}$' -and $n -notmatch '^[ ]|[. ]$|^\.\.?$|^(?:backups|logs|libraries|config|plugins|mods|runtime|cache|\.craftpanel|state|crash-reports)$|^restored-|^(?:con|nul|prn|aux|com[1-9]|lpt[1-9])(?:\.|$)')
}
function Get-LevelName($text) {
    $n=ConvertFrom-PanelText (Get-ServerProperty $text 'level-name' 'world')
    if (!(Test-WorldName $n)){throw 'Неподдерживаемый путь мира.'}
    return $n
}
function Inspect-Server([string]$path,$proposal) {
    $Root=Assert-PlainPath $path
    $legacy=Test-Legacy $Root
    $props=Read-MetaText "$Root\server.properties"
    $port=[int](Get-ServerProperty $props 'server-port' 25565)
    $heap=4;$jar='';$argFile='';$core='';$v='';$required=0
    $files=@(Get-ChildItem -LiteralPath $Root -File)
    $jars=@($files|Where-Object {$_.Name -match '^[\p{L}0-9_. +()-]+\.jar$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $_.Name -notmatch 'installer|sources|javadoc'}|ForEach-Object {$_.Name})
    foreach ($bat in @($files | Where-Object Extension -in '.bat','.cmd','.sh'|Select-Object -First 16)) {
        if($bat.Length -gt 32768 -or ($bat.Attributes -band [IO.FileAttributes]::ReparsePoint)){continue}
        $line=Read-MetaText $bat.FullName
        if($line -match '-Xmx(\d{1,5})([GM])'){$heap=if($Matches[2] -eq 'M'){[math]::Ceiling([int]$Matches[1]/1024)}else{[int]$Matches[1]}}
        if($line -match '-jar\s+["'']?(?:\.\\)?([\p{L}0-9_. +()-]+?\.jar)' -and $Matches[1] -in $jars){$jar=$Matches[1];break}
    }
    if ($proposal.jar -and $proposal.core -notin 'Bedrock','PocketMine-MP') {
        if($proposal.jar -notin $jars){throw 'Выберите JAR из папки сервера.'}
        $jar=[string]$proposal.jar
    }
    foreach($pair in @(@('minecraftforge\forge','Forge'),@('neoforged\neoforge','NeoForge'))){
        $loc="$Root\libraries\net\$($pair[0])"
        if(!$proposal.jar -and [IO.Directory]::Exists($loc)){
            $target=Get-ChildItem -LiteralPath $loc -Directory | Where-Object { $_.Name -match '^[\w.-]+$' -and [IO.File]::Exists("$($_.FullName)\win_args.txt") } |Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($target){
                $argFile="libraries/net/$($pair[0].Replace('\','/'))/$($target.Name)/win_args.txt";$core=$pair[1];$jar=''
                if($target.Name -match '^(\d+\.\d+(?:\.\d+)?)-'){$v=$Matches[1]}
                elseif($target.Name -match '^(2[01])\.(\d+)\.'){$v='1.'+$Matches[1];if([int]$Matches[2] -gt 0){$v+='.'+$Matches[2]}}
                break
            }
        }
    }
    $settings=Read-MetaText "$Root\.craftpanel\engine.json"
    $engine=if($settings){ConvertFrom-Json -InputObject $settings}
    $label=if($proposal.core){$proposal.core}else{$engine.core}
    if($engine -and !$proposal.jar){
        if($label -in 'Fabric','Banner' -and 'fabric-server-launch.jar' -in $jars){$jar='fabric-server-launch.jar'}
        elseif($label -eq 'Quilt' -and 'quilt-server-launch.jar' -in $jars){$jar='quilt-server-launch.jar'}
        elseif(!$argFile -and 'server.jar' -in $jars){$jar='server.jar'}
    }
    if ($label -in 'Bedrock','PocketMine-MP'){
        $argFile='';$core=$label
        $jar=if($label -eq 'Bedrock'){'bedrock_server.exe'}else{'PocketMine-MP.phar'}
        if(![IO.File]::Exists("$Root\$jar")){throw "Не найден файл $jar."}
        $v=$engine.game
    }elseif (!$argFile) {
        if(!$jar){$jar=$jars | Where-Object {$_ -match 'fabric|paper|purpur|spigot|forge|folia|quilt'} | Select-Object -First 1}
        if(!$jar -and 'server.jar' -in $jars){$jar='server.jar'}
        if(!$jar){$jar=$jars|Select-Object -First 1}
        if(!$jar){throw 'Не найден серверный JAR или win_args.txt Forge. Выберите папку сервера.'}
        $info=Read-JarInfo "$Root\$jar"
        $core=$info.core;$v=$info.version;$required=$info.java
        if($jar -match '(purpur|paper|fabric|spigot|neoforge|forge|quilt|folia)'){$core=$Matches[1]}
        if(!$v -and $jar -match '(?<!\d)(1\.\d{1,2}(?:\.\d{1,2})?|2[6-9]\.\d{1,2}(?:\.\d{1,2})?)(?=[-+_.])'){$v=$Matches[1]}
        if($jar -ne 'server.jar' -and 'server.jar' -in $jars -and !$v){$info=Read-JarInfo "$Root\server.jar";$v=$info.version;$required=$info.java}
    }
    if(!$v -and [IO.Directory]::Exists("$Root\versions")){
        $v=Get-ChildItem -LiteralPath "$Root\versions" -Directory | Where-Object Name -Match '^\d+\.\d+(\.\d+)?$' |Sort-Object LastWriteTime -Descending|Select-Object -First 1 -ExpandProperty Name
    }
    if(!$v -and [IO.File]::Exists("$Root\logs\latest.log")){
        $hit=Get-Content -LiteralPath "$Root\logs\latest.log" -Encoding UTF8 -TotalCount 200 | Select-String 'Starting minecraft server version ([\d.]+)|Loading Minecraft ([\d.]+) with'|Select-Object -First 1
        if($hit){$v=$hit.Matches[0].Groups[1].Value+$hit.Matches[0].Groups[2].Value}
    }
    $allowed='Vanilla','CraftBukkit','Spigot','Paper','Purpur','Pufferfish','Folia','Leaves','Fabric','Quilt','Forge','NeoForge','Sponge','Mohist','Arclight','Magma','Banner','Velocity','BungeeCord','Waterfall','Bedrock','PocketMine-MP','PowerNukkitX','Bukkit'
    if($engine -and $engine.core -in $allowed -and $engine.game -cmatch $script:EngineGameId){
        $core=$engine.core;$v=$engine.game;$heap=[int]$engine.heap
    }
    if($proposal.core){$core=[string]$proposal.core}
    $core=($allowed|Where-Object {$_ -eq $core}|Select-Object -First 1)
    if(!$core){$core='Vanilla'}
    if($proposal.version){if($proposal.version -ne $v){$required=0};$v=$proposal.version}
    if($legacy){$core='Fabric';$v='26.4';$jar='fabric-server-launch.jar';$argFile='';$heap=6;$required=25}
    if(!$required -and $v -cmatch $script:EngineGameId){
        if($engine.game -ceq $v -and $engine.core -ceq $core -and $engine.minimumJava -in 8..99){$required=[int]$engine.minimumJava}
        else{$required=Get-RequiredJava $v}
    }
    if ($core -in 'Paper','Purpur' -and $v -match '^1\.2\d(?:\.\d+)?$'){$required=[math]::Max([int]$required,21)}
    if(!$legacy -and $core -in 'Velocity','BungeeCord','Waterfall','PowerNukkitX'){$required=25}
    if(!$legacy -and $core -in 'Bedrock','PocketMine-MP'){$required=0}
    if(!$legacy -and $engine -and $engine.game -ceq $v -and $engine.core -ceq $core -and $engine.major -in 8..99 -and $engine.major -ge $required -and $required){$required=[int]$engine.major}
    if($proposal.heap -and !$legacy){$heap=[int]$proposal.heap}
    if($heap -notin 1..128){throw 'Допустимый лимит памяти от 1 до 128 ГБ.'}
    $name=Split-Path -Leaf $Root
    if ($proposal.name){$name=([string]$proposal.name).Trim()}
    if(!$name -or $name.Length -gt 80 -or $name -match '[\x00-\x1f]'){throw 'Укажите название до 80 символов.'}
    $java=''
    if ($legacy){$java="$Root\runtime\jdk-25.0.5.1+2\bin\java.exe"}
    elseif($core -eq 'Bedrock'){$java="$Root\bedrock_server.exe"}
    elseif($core -eq 'PocketMine-MP'){$java="$Root\bin\php\php.exe"}
    elseif ($required -and [IO.File]::Exists("$PSScriptRoot\Wizard.ps1")){
        . "$PSScriptRoot\Wizard.ps1"
        $java=WizardGetJava -Major ([int]$required) -Install:$false
    }
    return [pscustomobject]@{id=[guid]::NewGuid().ToString('N');name=$name;version=[string]$v;core=$core;jar=[string]$jar;argFile=$argFile;heap=[int]$heap;path=$Root;legacy=$legacy;port=$port;java=[string]$java;major=[int]$required;jars=$jars}
}
function Get-Inventory($path) {
    $worlds=@(Get-ChildItem -LiteralPath $path -Directory | Where-Object { (Test-WorldName $_.Name) -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and [IO.File]::Exists("$($_.FullName)\level.dat") -and !([IO.File]::GetAttributes("$($_.FullName)\level.dat") -band [IO.FileAttributes]::ReparsePoint) }| ForEach-Object {$_.Name})
    $result=@{worlds=$worlds}
    foreach($kind in 'mods','plugins'){
        $result[$kind]=@()
        if([IO.Directory]::Exists("$path\$kind")){$result[$kind]=@(Get-ChildItem -LiteralPath "$path\$kind" -File -Filter '*.jar'|ForEach-Object {$_.Name})}
    }
    $result.configs=@(Get-ChildItem -LiteralPath $path -File |Where-Object Extension -in '.properties','.yml','.toml','.yaml'|ForEach-Object {$_.Name})
    if([IO.Directory]::Exists("$path\config")){
        $result.configs+=@(Get-ChildItem -LiteralPath "$path\config" -File|Where-Object Extension -in '.properties','.yml','.toml','.json','.yaml','.conf' | ForEach-Object {'config/'+$_.Name})
    }
    return $result
}
