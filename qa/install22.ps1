# Standalone Windows integration test. Never uses the installed application or live servers.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$lab=Join-Path $PSScriptRoot ('update-test-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
$null=[IO.Directory]::CreateDirectory("$lab\lib")
$null=[IO.Directory]::CreateDirectory("$lab\test-data\CraftPanel")
Copy-Item -LiteralPath "$root\panel" -Destination "$lab\panel" -Recurse
foreach($file in 'build.ps1','BuildInfo.ps1','package.ps1','Setup.cs','InstallTransaction.cs','Host.cs','UpdateClient.cs','release-public.xml','lib\banner.png','lib\MicrosoftEdgeWebview2Setup.exe'){
    Copy-Item -LiteralPath "$root\$file" -Destination "$lab\$file"
}
$before=$env:LOCALAPPDATA
$env:LOCALAPPDATA="$lab\test-data"
$installRoot="$env:LOCALAPPDATA\Test-Install"
$client="$installRoot\app\CraftPanel.exe"
$settings="$env:LOCALAPPDATA\CraftPanel\verify-data.txt"
$secret=[Guid]::NewGuid().ToString()
[IO.File]::WriteAllText($settings,$secret)
function Invoke-UpdateTest([string]$version,[string]$mode,[string]$expected,[bool]$fail){
    $installer="$lab\dist\CraftPanel-Setup-$version-x64.exe"
    if(!(Test-Path -LiteralPath $installer)){throw 'Installer missing'}
    $env:CP_TEST_FAILURE=if($fail){'1'}else{'0'}
    $p=Start-Process -FilePath $installer -ArgumentList $mode -WindowStyle Hidden -PassThru
    if(!$p.WaitForExit(70000)){throw 'Installer timeout'}
    if([bool]$p.ExitCode -ne $fail){
        if(Test-Path "$installRoot\error.txt"){Write-Warning ([IO.File]::ReadAllText("$installRoot\error.txt"))}
        throw "Unexpected exit $($p.ExitCode)"
    }
    if(![IO.File]::Exists($client) -or [Diagnostics.FileVersionInfo]::GetVersionInfo($client).ProductVersion -cne $expected){throw "Wrong installed version $expected"}
    if((Get-FileHash "$installRoot\Setup.exe").Hash -ne (Get-FileHash "$lab\dist\CraftPanel-Setup-$expected-x64.exe").Hash){throw 'Maintenance restore failed'}
    if([IO.File]::ReadAllText($settings) -cne $secret -or (Test-Path -LiteralPath "$installRoot\pending.install")){throw 'User data or journal changed'}
    Write-Output "OK $version -> $expected, expected failure=$fail, data unchanged"
}
try {
    foreach($version in '2.1.99-rc.1','2.1.99-rc.2'){
        [IO.File]::WriteAllText("$lab\panel\version.txt",$version)
        & "$lab\package.ps1" -TestBuild
        if($LASTEXITCODE){throw 'Build failed'}
    }
    Invoke-UpdateTest '2.1.99-rc.1' '/install' '2.1.99-rc.1' $false
    Invoke-UpdateTest '2.1.99-rc.2' '/install' '2.1.99-rc.1' $true
    $exited=Start-Process -FilePath "$env:SystemRoot\System32\where.exe" -ArgumentList 'where.exe' -WindowStyle Hidden -Wait -PassThru
    Invoke-UpdateTest '2.1.99-rc.2' ("/update "+$exited.Id) '2.1.99-rc.2' $false
    if([IO.File]::ReadAllText("$env:LOCALAPPDATA\CraftPanel\confirmed.txt") -cne '2.1.99-rc.2'){throw 'No launch proof'}
    Write-Output 'WebView2, PowerShell and library opened after restart'
}finally{
    $env:LOCALAPPDATA=$before
    $env:CP_TEST_FAILURE=$null
    Set-Location -LiteralPath $root
}
