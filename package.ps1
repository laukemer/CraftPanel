param([switch]$TestBuild)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\BuildInfo.ps1" -TestBuild:$TestBuild
Set-Location $PSScriptRoot
$rootDir=$PSScriptRoot
$source=Join-Path $rootDir 'panel'
& "$rootDir\build.ps1" -TestBuild:$TestBuild
$null=[IO.Directory]::CreateDirectory("$rootDir\dist")
$exe="$rootDir\dist\CraftPanel-Setup-$releaseVersion-x64.exe"
$bootstrap="$rootDir\lib\MicrosoftEdgeWebview2Setup.exe"
$banner="$rootDir\lib\banner.png"
$bundle="$rootDir\lib\CraftPanel.zip"
$checks="$rootDir\lib\checks.txt"
foreach ($path in @($bootstrap)+@(Get-ChildItem "$source\*.dll"| ForEach-Object {$_.FullName})){
    $signature=Get-AuthenticodeSignature -LiteralPath $path
    if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'CN=Microsoft Corporation,'){throw 'Microsoft signature check failed.'}
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stream=[IO.File]::Open($bundle,'Create','ReadWrite','None')
$zip=[IO.Compression.ZipArchive]::new($stream,'Create')
try{
    $files=@(Get-ChildItem -LiteralPath $source -File -Recurse)
    foreach($file in $files){
        $relative=$file.FullName.Substring($source.Length+1).Replace('\','/')
        if ($relative -notmatch '^(?:ui/seeds/[a-z][a-z0-9-]+-[1-6]\.jpg|ui/[\w.-]+\.(?:js|css|html|png)|native/\w+\.ps1|[\w.-]+\.(?:dll|exe|ico|cs|json|txt|ps1))$' -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Проверьте состав установщика $relative"}
        if($file.Extension -eq '.ps1'){
            $errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$null,[ref]$errors)
            if($errors){throw $errors}
        }
        if($file.Extension -eq '.js'){& node.exe --check $file.FullName; if($LASTEXITCODE){throw "JS $relative"}}
        $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file.FullName,$relative,'Optimal')
    }
}finally{$zip.Dispose();$stream.Dispose()}
[IO.File]::WriteAllLines($checks,@("bundle $((Get-FileHash $bundle).Hash)","runtime $((Get-FileHash $bootstrap).Hash)"),[Text.Encoding]::ASCII)
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:Microsoft.CSharp.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll "/resource:$bundle,bundle" "/resource:$checks,checks" "/resource:$bootstrap,runtime" "/resource:$banner,art" "/win32icon:$source\app.ico" "/out:$exe" $compilerFlags "$rootDir\Setup.cs" "$rootDir\InstallTransaction.cs" $infoPath
if ($LASTEXITCODE){throw 'Installer compilation failed.'}
$hash=(Get-FileHash $exe -Algorithm SHA256).Hash
[IO.File]::WriteAllText("$exe.sha256","$hash  $([IO.Path]::GetFileName($exe))",[Text.Encoding]::ASCII)
Write-Output ("Собрано $($files.Count) файлов, $((Get-Item $exe).Length) байт, $hash")
