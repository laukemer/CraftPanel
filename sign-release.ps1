param([switch]$Local)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\BuildInfo.ps1"
$name="CraftPanel-Setup-$releaseVersion-x64.exe"
$file=Join-Path "$PSScriptRoot\dist" $name
if ((Get-Item -LiteralPath $file).VersionInfo.ProductVersion -cne $releaseVersion){throw 'Installer version mismatch'}
if($env:GITHUB_REF_TYPE -eq 'tag' -and $env:GITHUB_REF_NAME -cne "v$releaseVersion"){throw 'Git tag does not match panel/version.txt'}
$utf=[Text.UTF8Encoding]::new($false)
$raw=if($Local){
    [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes("$env:LOCALAPPDATA\CraftPanel-Release\release-signing.dpapi"),$null,'CurrentUser')
}else{
    if(!$env:CRAFTPANEL_RELEASE_SIGNING){throw 'Missing signing key'}
    [Convert]::FromBase64String($env:CRAFTPANEL_RELEASE_SIGNING)
}
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new()
$rsa.PersistKeyInCsp=$false
try {
    $rsa.FromXmlString($utf.GetString([byte[]]$raw))
    if($rsa.ToXmlString($false) -cne $public){throw 'Wrong signing key'}
    $hash=(Get-FileHash -LiteralPath $file).Hash
    $info=[ordered]@{schema=1;repository=$repository;version=$releaseVersion;platform='win-x64';name=$name;size=(Get-Item $file).Length;sha256=$hash}
    $bytes=$utf.GetBytes(($info|ConvertTo-Json -Compress))
    $sig=$rsa.SignData($bytes,'SHA256')
    if(!$rsa.VerifyData($bytes,'SHA256',$sig)){throw 'Invalid release signature'}
    [IO.File]::WriteAllBytes("$PSScriptRoot\dist\update.json",$bytes)
    [IO.File]::WriteAllBytes("$PSScriptRoot\dist\update.sig",$sig)
    [IO.File]::WriteAllText("$file.sha256","$hash  $name",$utf)
} finally {
    $rsa.Dispose()
    [array]::Clear($raw,0,$raw.Length)
}
