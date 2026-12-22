param([switch]$Signed,[switch]$CompileOnly)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root\BuildInfo.ps1"
$testInfo=Join-Path $buildDir 'TestInfo.cs'
$testCode=[IO.File]::ReadAllText($infoPath)
if($Signed){$testCode=$testCode.Replace("Version=""$releaseVersion""",'Version="0.0.1"')}
[IO.File]::WriteAllText($testInfo,$testCode)
$exe="$buildDir\ReleaseTest.exe"
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:exe /platform:x64 /optimize+ /codepage:65001 /r:System.Web.Extensions.dll "/out:$exe" "$PSScriptRoot\ReleaseTest.cs" "$root\UpdateClient.cs" $testInfo
if($LASTEXITCODE){throw 'Test compilation failed'}
if($CompileOnly){return}
if($Signed){& $exe "$root\dist" $releaseVersion}else{& $exe}
if($LASTEXITCODE){throw 'Update check failed'}
if($Signed){return}
foreach($test in 'packs','theme-test','wizardTest','control25','storage25','runtime25','listing','localtitle'){
    & "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -File "$PSScriptRoot\$test.ps1"
    if($LASTEXITCODE){throw "$test failed"}
}
foreach($file in Get-ChildItem "$root\panel\ui\*.js","$root\qa\*.cjs"){
    & node.exe --check $file.FullName
    if($LASTEXITCODE){throw "JS syntax $($file.Name)"}
}
$ui=[IO.File]::ReadAllText("$root\panel\ui\index.html")
foreach($match in [regex]::Matches($ui,'(?:src|href)="([\w.-]+)"')){
    if(!(Test-Path -LiteralPath (Join-Path "$root\panel\ui" $match.Groups[1].Value))){throw 'Missing UI resource'}
}
Write-Host 'Required checks passed'
