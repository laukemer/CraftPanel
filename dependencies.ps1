$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$base=Join-Path $PSScriptRoot 'lib'
$target=Join-Path $PSScriptRoot 'panel'
$null=[IO.Directory]::CreateDirectory($base)
$package=Join-Path $base 'webview.nupkg'
$runtime=Join-Path $base 'MicrosoftEdgeWebview2Setup.exe'
$version='1.0.3856.49'
if(!(Test-Path -LiteralPath $package)){
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg" -OutFile $package -UseBasicParsing
}
if((Get-FileHash -LiteralPath $package).Hash -ne 'BC0F76EB911B569838DC4AA8F8D325269B966BEDB592863D26211AEF3A099F1A'){throw 'Invalid NuGet hash'}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$packageFile=[IO.Compression.ZipFile]::OpenRead($package)
try {
    foreach($part in 'lib/net462/Microsoft.Web.WebView2.Core.dll','lib/net462/Microsoft.Web.WebView2.WinForms.dll','runtimes/win-x64/native/WebView2Loader.dll'){
        $dest=Join-Path $target ([IO.Path]::GetFileName($part))
        [IO.Compression.ZipFileExtensions]::ExtractToFile($packageFile.GetEntry($part),$dest,$true)
    }
}finally{$packageFile.Dispose()}
if(!(Test-Path -LiteralPath $runtime)){
    Invoke-WebRequest 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $runtime -UseBasicParsing
}
foreach ($file in @($runtime)+@(Get-ChildItem "$target\*.dll"| ForEach-Object FullName)){
    $signature=Get-AuthenticodeSignature -LiteralPath $file
    if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'CN=Microsoft Corporation,'){throw 'Microsoft signature check failed.'}
}
