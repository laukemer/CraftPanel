param([switch]$TestBuild)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\BuildInfo.ps1" -TestBuild:$TestBuild
$rootDir=$PSScriptRoot
$dest=Join-Path $rootDir 'panel'
Add-Type -AssemblyName System.Drawing
$bmp=[Drawing.Bitmap]::new(64,64)
$context=[Drawing.Graphics]::FromImage($bmp)
$context.SmoothingMode=[Drawing.Drawing2D.SmoothingMode]::AntiAlias
function Write-IconFace([string]$color,[int[]]$xy) {
    $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($color))
    $pts=for($i=0;$i -lt $xy.Length;$i+=2) { [Drawing.Point]::new($xy[$i],$xy[$i+1]) }
    $context.FillPolygon($brush,[Drawing.Point[]]$pts)
    $brush.Dispose()
}
Write-IconFace '#11251e' @(32,0,62,15,62,49,32,64,2,49,2,15)
Write-IconFace '#afffd9' @(32,3,58,16,32,29,6,16)
Write-IconFace '#4be9aa' @(5,19,30,32,30,60,5,47)
Write-IconFace '#23af7d' @(34,32,59,19,59,47,34,60)
Write-IconFace '#11372e' @(10,27,25,35,25,41,16,36,16,43,25,48,25,53,10,45)
Write-IconFace '#0e4635' @(39,35,54,27,54,39,45,44,45,50,39,53)
Write-IconFace '#23af7d' @(45,37,49,35,49,38,45,40)
$context.Dispose()
$icon=[Drawing.Icon]::FromHandle($bmp.GetHicon())
$stream=[IO.File]::Create("$dest\app.ico")
$icon.Save($stream)
$stream.Dispose()
$bmp.Save("$dest\ui\icon.png",[Drawing.Imaging.ImageFormat]::Png)
$icon.Dispose();$bmp.Dispose()
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "/r:$dest\Microsoft.Web.WebView2.Core.dll" "/r:$dest\Microsoft.Web.WebView2.WinForms.dll" "/out:$dest\CraftPanel.exe" "/win32icon:$dest\app.ico" $compilerFlags "$rootDir\Host.cs" "$rootDir\UpdateClient.cs" "$dest\LogTail.cs" "$dest\LocalTitle.cs" $infoPath
if ($LASTEXITCODE) {throw 'Ошибка сборки.'}
