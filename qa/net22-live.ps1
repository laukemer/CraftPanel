param([switch]$Bedrock)
$ErrorActionPreference='Stop'
$base=Join-Path $PSScriptRoot 'net22-lab'
$panel=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
$env:LOCALAPPDATA=if($Bedrock){"$base\pm-qa"}else{$base}
$env:CRAFT_PATH=Join-Path $env:LOCALAPPDATA 'sandbox'
$env:CRAFT_MODE='managed'
. "$panel\Library.ps1"
$entries=@(Get-Library)
$Server=Get-Registered $entries[0].id
if($entries.Count -ne 1 -or $Server.path -cne $env:CRAFT_PATH -or $entries[0].running -or $Server.port -ne 45433){throw 'Isolated lab required'}
. "$panel\native\Diagnostics.ps1" -FunctionsOnly
. "$panel\Network.ps1"
Initialize-Network
$ServerPort=45433
$ServerIP='127.0.0.1'
$hostPS="$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$env:CP_FRP_TOKEN=[guid]::NewGuid().ToString('N')
function Assert-Lab([bool]$ok,$title){if(!$ok){throw "Failed $title"};Write-Host "OK $title"}
function Invoke-Lab($operation,$data=@{}){
    $OutputEncoding=[Console]::OutputEncoding=$Utf
    $req=@{op=$operation;sid=$Server.id}+$data
    $info=[Diagnostics.ProcessStartInfo]::new($hostPS,'-NoLogo -NoProfile -NonInteractive -File .\Bridge.ps1')
    $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.WorkingDirectory=$panel
    $info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.StandardOutputEncoding=$Utf
    $process=[Diagnostics.Process]::Start($info)
    try{
        $payload=$Utf.GetBytes((ConvertTo-Json -InputObject $req -Compress)+[Environment]::NewLine)
        $process.StandardInput.BaseStream.Write($payload,0,$payload.Length)
        $process.StandardInput.Close()
        $r=ConvertFrom-Json -InputObject $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
    }finally{$process.Dispose()}
    if(!$r.ok){throw "Error $operation $($r.error)"}
    return $r.data
}
function Start-Relay{
    $file=Join-Path $base 'frps.toml'
    Save-McText $file @"
bindAddr = "127.0.0.1"
bindPort = 45434
proxyBindAddr = "127.0.0.1"
auth.method = "token"
auth.token = "{{ .Envs.CP_FRP_TOKEN }}"
allowPorts = [{single = 45435}]
log.disablePrintColor = true
"@
    $p=Start-Process -FilePath "$base\frps.exe" -WorkingDirectory $base -WindowStyle Hidden -ArgumentList "-c frps.toml" -PassThru
    if($p.WaitForExit(350)){throw 'frps failed to start'}
    return $p
}
function Wait-Forward([bool]$expected){
    for($i=0;$i -lt 100;$i++){
        $current=Get-NetDiagnostics $false
        if($expected -and $current.live.phase -eq 'active' -and '127.0.0.1:45435' -in $current.candidates){return}
        if(!$expected -and $current.live.phase -in 'waiting','retry' -and !$current.candidates.Count){return}
        Start-Sleep -Milliseconds 300
    }
    throw "Timeout waiting for FRP. $($current.events -join ' | ')"
}
function Get-RelayStatus{
    $ServerPort=45435
    if($Bedrock){return Get-BedrockReply '127.0.0.1' $ServerPort}
    return (Get-McStatus '127.0.0.1').version.name
}
function Stop-Lab{
    $s=Get-McSession
    if($s){$null=Invoke-Lab 'stop' @{confirm=$s.Id}}
}
function Assert-Clean{
    $agents=@(Get-Process -Name frpc -ErrorAction SilentlyContinue|Where-Object Path -eq "$NetHome\frpc.exe")
    Assert-Lab (![bool](Get-NetWorker) -and !$agents.Count -and !@(Get-ChildItem -LiteralPath $NetHome -Filter '*.toml').Count) 'worker + frpc + temporary config cleaned up'
}
$relay=$null
$original=Read-MetaText "$Root\server.properties"
if($original -notmatch '(?m)^server-ip=127\.0\.0\.1\s*$' -or $original -notmatch '(?m)^server-port=45433\s*$'){throw 'Expected isolated loopback bind'}
try{
    $st=Invoke-Lab 'netStatus' @{check=$true}
    Assert-Lab ($st.game.state -eq 'stopped') 'stopped server'
    $null=Invoke-Lab 'netSave' @{method='frp';auto=$true;confirm='AUTO';control=45434;gateway='127.0.0.1';remote=45435;credential=$env:CP_FRP_TOKEN}
    Assert-Lab ((Read-MetaText "$NetHome\frp-credential.json") -notlike "*$env:CP_FRP_TOKEN*") 'token encrypted'
    $relay=Start-Relay
    $null=Invoke-Lab 'start'
    $st=Invoke-Lab 'netStatus' @{check=$true}
    $expected=if($Bedrock){'1.26.30'}else{'26.4'}
    Assert-Lab ($st.game.state -eq 'ready' -and $st.game.version -eq $expected) "Minecraft $($st.game.version) $($st.protocol) IPv4 $($st.game.elapsed) ms $($st.game.message)"
    Wait-Forward $true
    Assert-Lab ((Get-RelayStatus) -eq $expected) 'real game response via frpc + frps on loopback'
    $relay.Kill();$null=$relay.WaitForExit(2000)
    Wait-Forward $false
    Assert-Lab $true 'public address withdrawn on disconnect'
    $relay=Start-Relay
    Wait-Forward $true
    Assert-Lab ((Get-RelayStatus) -eq $expected) 'game response after FRP reconnect'
    $null=Invoke-Lab 'netControl' @{confirm='STOP'}
    Assert-Clean
    $null=Invoke-Lab 'netControl' @{confirm='PUBLIC';method='frp'}
    Wait-Forward $true
    Assert-Lab ((Get-RelayStatus) -eq $expected) 'manual start after stop'
    Stop-Lab
    Assert-Clean
    $null=Invoke-Lab 'netSave' @{method='direct';auto=$false;control=22;remote=45433}
    if($Bedrock){return}
    Save-McText "$Root\server.properties" ($original.Replace('server-ip=127.0.0.1','server-ip=::1'))
    $null=Invoke-Lab 'start'
    $v6=Invoke-Lab 'netStatus' @{check=$true}
    Assert-Lab ($v6.game.state -eq 'ready' -and $v6.game.version -eq '26.4' -and $v6.target -eq '::1') "Minecraft 26.4 Java IPv6 $($v6.game.elapsed) ms"
    Stop-Lab
    Assert-Clean
}finally{
    try{Stop-Lab}finally{
        if($relay -and !$relay.HasExited){$relay.Kill();$null=$relay.WaitForExit(2000)}
        if(!(Get-McSession)){Save-McText "$Root\server.properties" $original}
    }
}
