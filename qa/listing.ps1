# Windows PowerShell 5.1. The real bridge runs with a private registry.
param([string]$PanelDirectory="$PSScriptRoot\..\panel")
$ErrorActionPreference='Stop'
$root=Join-Path $PSScriptRoot ('listing-'+[guid]::NewGuid().ToString('N'))
$local=$env:LOCALAPPDATA
$env:LOCALAPPDATA="$root\user"
$dir="$root\server"
$id=[guid]::NewGuid().ToString('N')
$registry="$env:LOCALAPPDATA\CraftPanel\servers"
$null=[IO.Directory]::CreateDirectory($registry)
$null=[IO.Directory]::CreateDirectory($dir)
$utf=[Text.UTF8Encoding]::new($false)
# Write UTF-8 bytes like Host.Exchange. Piping text through a second powershell.exe
# depends on the runner's console encoding and may prepend a byte order mark.
$start=[Diagnostics.ProcessStartInfo]::new("$PSHOME\powershell.exe",'-NoLogo -NoProfile -NonInteractive -File .\Bridge.ps1')
$start.WorkingDirectory=[IO.Path]::GetFullPath($PanelDirectory)
$start.UseShellExecute=$false
$start.CreateNoWindow=$true
$start.RedirectStandardInput=$true
$start.RedirectStandardOutput=$true
$start.StandardOutputEncoding=$utf
$start.EnvironmentVariables['PSModulePath']="$PSHOME\Modules"
$bridge=$null
$props="$dir\server.properties"
$png="$dir\server-icon.png"
$server=@{path=$dir;id=$id;name='Panel';version='26.4';core='Fabric';legacy=$false;major=25;port=0;heap=2}
function Register-TestServer {
    [IO.File]::WriteAllText("$registry\$id.json",($server|ConvertTo-Json -Compress),$utf)
}
function Invoke-Listing([string]$op,$fields=@{},[switch]$Reject,[switch]$WithBom) {
    $msg=(@{op=$op;sid=$id}+$fields)|ConvertTo-Json -Depth 5 -Compress
    if($WithBom){$msg=[string][char]0xfeff+$msg}
    $bytes=$utf.GetBytes($msg+"`n")
    $bridge.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
    $bridge.StandardInput.BaseStream.Flush()
    $line=$bridge.StandardOutput.ReadLineAsync()
    if(!$line.Wait(30000) -or !$line.Result){throw "No response $op"}
    $res=$line.Result | ConvertFrom-Json
    if($null -eq $res.ok){throw "Invalid response $op"}
    if($Reject){if($res.ok){throw "Unexpected success $op"};return}
    if(!$res.ok){throw "$op $($res.error)"}
    return $res.data
}
function Check-Listing([bool]$ok,$why){if(!$ok){throw $why}}
function New-TestImage([int]$side) {
    $image=[Drawing.Bitmap]::new($side,$side)
    $stream=[IO.MemoryStream]::new()
    try {
        $image.SetPixel(0,0,[Drawing.Color]::Blue)
        $image.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
        return 'data:image/png;base64,'+[Convert]::ToBase64String($stream.ToArray())
    } finally { $image.Dispose();$stream.Dispose() }
}
try {
    $bridge=[Diagnostics.Process]::Start($start)
    Add-Type -AssemblyName System.Drawing
    Register-TestServer
    $original="server-port=0`r`nmotd=Old\nWorld`r`nlevel-name=world`r`nhardcore=true`r`n"
    [IO.File]::WriteAllText($props,$original,$utf)
    $info=Invoke-Listing listingInfo -WithBom
    Check-Listing ($info.motd -ceq "Old`nWorld" -and !$info.icon -and $info.proof) 'Preview'
    $change=@{motd="§aМой сервер`nИграй с нами = $"+'1';proof=$info.proof;confirm='LISTING';icon=(New-TestImage 64)}
    $null=Invoke-Listing listingSave $change
    $saved=Invoke-Listing listingInfo
    Check-Listing ($saved.motd -ceq $change.motd -and $saved.icon -like 'data:image/png;base64,*') 'Text and icon'
    Check-Listing ((Invoke-Listing state).props.motd -ceq $change.motd) 'State'
    Check-Listing ([IO.File]::ReadAllText($props).Contains("level-name=world`r`nhardcore=true")) 'Preserve settings'
    $image=[Drawing.Image]::FromFile($png)
    try { Check-Listing ($image.Width -eq 64 -and $image.Height -eq 64 -and $image.GetPixel(0,0).B -eq 255) 'PNG content' } finally {$image.Dispose()}
    $hash=(Get-FileHash $png).Hash
    Invoke-Listing listingSave $change -Reject
    $change.proof=$saved.proof
    foreach($bad in @(@{icon=(New-TestImage 32)},@{icon='data:image/png;base64,AAAA'},@{motd="x`ny`nz"},@{confirm='no'},@{confirm=@()},@{motd="bad$([char]127)"},@{motd=('x'*257)})){
        $req=$change.Clone()
        foreach($key in $bad.Keys){$req[$key]=$bad[$key]}
        Invoke-Listing listingSave $req -Reject
    }
    [IO.File]::AppendAllText($props,"motd=duplicate`r`n",$utf)
    $badProps=[IO.File]::ReadAllText($props)
    $rollback=@{motd='new';proof=(Invoke-Listing listingInfo).proof;confirm='LISTING';icon=(New-TestImage 64)}
    Invoke-Listing listingSave $rollback -Reject
    Check-Listing ((Get-FileHash $png).Hash -eq $hash -and [IO.File]::ReadAllText($props) -ceq $badProps) 'Rollback on duplicate key'
    [IO.File]::WriteAllText($props,$badProps.Replace("motd=duplicate`r`n",''),$utf)
    $change.icon=''
    $lock=[IO.File]::Open("$dir\.craftpanel\server.lock",'OpenOrCreate','ReadWrite','None')
    try{ Invoke-Listing listingSave $change -Reject } finally { $lock.Dispose() }
    Check-Listing ((Get-FileHash $png).Hash -eq $hash) 'No partial writes on error'
    $null=Invoke-Listing listingSave $change
    Check-Listing (![IO.File]::Exists($png) -and @(Get-ChildItem "$dir\backups\*.png").Count -eq 1) 'Reset and preserve icon'
    [IO.File]::WriteAllText($props,"server-port=0`r`n",$utf)
    $info=Invoke-Listing listingInfo
    $null=Invoke-Listing listingSave @{motd='Panel';proof=$info.proof;confirm='LISTING'}
    Check-Listing ([IO.File]::ReadAllText($props).Contains('motd=Panel')) 'Missing property'
    $server.legacy=$true
    Register-TestServer
    [IO.File]::WriteAllText($props,"level-name=world`r`n",$utf)
    $info=Invoke-Listing listingInfo
    Check-Listing ($info.motd -ceq 'A Minecraft Server') 'Legacy default'
    if(!([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object Port -eq 25565)){
        $null=Invoke-Listing listingSave @{motd='First';proof=$info.proof;confirm='LISTING'}
        Check-Listing ([IO.File]::ReadAllText($props).Contains('motd=First')) 'Legacy first save'
    }
    $server.legacy=$false
    $server.core='Velocity'
    Register-TestServer
    Invoke-Listing listingInfo -Reject
    'PASS listing settings, PNG, status, backups, stale state, lock, malformed requests and unsupported core'
} finally {
    if($bridge){
        $bridge.StandardInput.Close()
        if(!$bridge.WaitForExit(5000)){$bridge.Kill();$bridge.WaitForExit()}
        $bridge.Dispose()
    }
    $env:LOCALAPPDATA=$local
    if((Resolve-Path -LiteralPath $root).ProviderPath -ceq $root -and [IO.Path]::GetDirectoryName($root) -eq $PSScriptRoot -and [IO.Path]::GetFileName($root) -match '^listing-[a-f0-9]{32}$'){
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}
