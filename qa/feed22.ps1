param([switch]$Current)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$lab=Join-Path $PSScriptRoot ('feed-test-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$null=[IO.Directory]::CreateDirectory("$lab\tools")
$cli=Join-Path $env:LOCALAPPDATA 'CraftPanel\tools\gh.exe'
if(Test-Path -LiteralPath $cli){Copy-Item -LiteralPath $cli -Destination "$lab\tools\gh.exe"}
if($Current){& "$PSScriptRoot\check.ps1" -CompileOnly}else{& "$PSScriptRoot\check.ps1" -Signed}
$info=[Diagnostics.ProcessStartInfo]::new("$root\lib\ReleaseTest.exe",('bridge "'+$lab+'"'))
$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true
$info.StandardOutputEncoding=[Text.UTF8Encoding]::new($false)
$proc=[Diagnostics.Process]::Start($info)
function Invoke-UpdateCommand($request){
    $proc.StandardInput.WriteLine(($request|ConvertTo-Json -Compress))
    $proc.StandardInput.Flush()
    $line=$proc.StandardOutput.ReadLine()
    if(!$line){throw 'No response'}
    $r=ConvertFrom-Json -InputObject $line
    if(!$r.ok){throw $r.error}
    return $r.data
}
try{
    $ready=Invoke-UpdateCommand @{action='options';channel='stable';autoCheck=$true;autoFetch=$true;notify=$false;onExit=$false}
    $r=Invoke-UpdateCommand @{action='startup'}
    $before=''
    for($i=0;$i -lt 600;$i++){
        if($r.status -ne $before){"Client v$($r.current) $($r.status) found $($r.latest)";$before=$r.status}
        if($r.status -notin 'checking','downloading'){break}
        Start-Sleep -Milliseconds 350
        $r=Invoke-UpdateCommand @{action='status'}
    }
    if($r.status -eq 'error'){throw $r.error}
    $want=(Get-Content "$root\panel\version.txt" -Raw).Trim()
    if($r.latest -ne $want){throw 'Wrong release tag'}
    if($Current){
        if($r.status -ne 'current'){throw 'Expected up-to-date status'}
    }else{
        if($r.status -ne 'ready'){throw 'Download failed'}
        $download=Get-Item "$lab\Updates\CraftPanel-Setup-$want-x64.exe"
        if($download.Length -ne $r.size){throw 'Wrong package size'}
        $download.FullName
        (Get-FileHash $download.FullName).Hash
    }
}finally{$proc.StandardInput.Close();$null=$proc.WaitForExit(3000);$proc.Dispose()}
