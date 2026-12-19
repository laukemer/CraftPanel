param([switch]$TestBuild)
$releaseVersion=[IO.File]::ReadAllText("$PSScriptRoot\panel\version.txt").Trim()
if ($releaseVersion -cnotmatch '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(?:alpha|beta|rc)\.(?:0|[1-9]\d*))?$'){throw 'Invalid SemVer in panel/version.txt'}
$assemblyVersion=($releaseVersion -split '-')[0]+'.0'
$buildDir=Join-Path $PSScriptRoot 'lib'
$null=[IO.Directory]::CreateDirectory($buildDir)
$infoPath=Join-Path $buildDir 'BuildInfo.cs'
$repository='laukemer/CraftPanel'
$public=[IO.File]::ReadAllText("$PSScriptRoot\release-public.xml").Trim()
if ($public -cnotmatch '^<RSAKeyValue><Modulus>[A-Za-z0-9+/=]+</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>$'){throw 'Invalid public key'}
$when=[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
[IO.File]::WriteAllText($infoPath,@"
[assembly:System.Reflection.AssemblyVersion("$assemblyVersion")]
[assembly:System.Reflection.AssemblyFileVersion("$assemblyVersion")]
[assembly:System.Reflection.AssemblyInformationalVersion("$releaseVersion")]
internal static class BuildInfo {
    internal const string Version="$releaseVersion", Date="$when", Repo="$repository";
    internal const string PublicKey="$public";
}
"@,[Text.UTF8Encoding]::new($false))
$compilerFlags=if($TestBuild){'/define:QA'}else{'/define:RELEASE'}
