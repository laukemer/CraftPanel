param([Parameter(Mandatory)][string]$App,[int]$Rounds=5)
$ErrorActionPreference='Stop'
$folder=[IO.Path]::GetFullPath($App)
$exe=Join-Path $folder 'CraftPanel.exe'
# Only the QA build honors LOCALAPPDATA, confirms readiness and exits.
if(![Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($exe)).Contains('DesktopQA') -and ![Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($exe),1,([int](Get-Item $exe).Length-1)).Contains('DesktopQA')){ throw 'Use build.ps1 -TestBuild in an isolated copy' }
$dir=Join-Path ([IO.Path]::GetTempPath()) ('cp-start-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory((Join-Path $dir 'CraftPanel'))
$info=[Diagnostics.ProcessStartInfo]::new($exe,'/verify-start')
$info.WorkingDirectory=$folder
$info.UseShellExecute=$false
$info.WindowStyle='Hidden'
$info.EnvironmentVariables['LOCALAPPDATA']=$dir
$times=for($i=0;$i -le $Rounds;$i++){
    $marker=Join-Path $dir 'CraftPanel\confirmed.txt'
    [IO.File]::Delete($marker)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $proc=[Diagnostics.Process]::Start($info)
    $ev=[Threading.EventWaitHandle]::new($false,'ManualReset',('Local\CraftPanelReady-'+$proc.Id))
    try{
        if(!$ev.WaitOne(20000)){throw "Timeout. Exit $($proc.HasExited)"}
        $clock.Stop()
        if(!$proc.WaitForExit(8000) -or $proc.ExitCode -or [IO.File]::ReadAllText($marker) -ne [IO.File]::ReadAllText("$folder\version.txt").Trim()){throw 'Startup check failed'}
        if($i){$clock.ElapsedMilliseconds}
    } finally { $ev.Dispose(); $proc.Dispose() }
    Start-Sleep -Milliseconds 250
}
[pscustomobject]@{times=$times;median=($times|Sort-Object)[[int][Math]::Floor($Rounds/2)]}|ConvertTo-Json -Compress
if([IO.Path]::GetDirectoryName($dir) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($dir) -match '^cp-start-[a-f0-9]{32}$'){
    Remove-Item -LiteralPath $dir -Recurse -Force
}
