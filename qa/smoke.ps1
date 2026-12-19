$ErrorActionPreference='Stop'
$rootDir=Split-Path -Parent $PSScriptRoot
$dest=Join-Path $rootDir 'test\tools\panel'
$hostCode=[IO.File]::ReadAllText("$rootDir\Host.cs")
$hook=@"
            core.NavigationCompleted+=async (ss,aa)=>{
                try {
                    string state="";
                    for(int i=0;i<60;i++){
                        await Task.Delay(350);
                        state=await core.ExecuteScriptAsync("JSON.stringify({name:document.querySelector('#title')?.textContent,count:document.querySelectorAll('.metric').length,error:document.querySelector('#notice').textContent})");
                        if(state.Contains("":4,"")) break;
                    }
                    File.WriteAllText(Path.Combine(Folder,"native.txt"),state);
                    using(var file=File.Create(Path.Combine(Folder,"native.png"))) {
                        await core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                    }
                }catch(Exception x){File.WriteAllText(Path.Combine(Folder,"native.txt"),x.Message);}
                Close();
            };
            core.Navigate(Document);
"@
$hook=$hook.Replace('"":4,""','":4,"')
$hostCode=$hostCode.Replace('            core.Navigate(Document);',$hook).Replace('Shown+=Initialize;','ShowInTaskbar=false; Opacity=0; Shown+=Initialize;')
[IO.File]::WriteAllText("$PSScriptRoot\Smoke.cs",$hostCode)
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "/r:$dest\Microsoft.Web.WebView2.Core.dll" "/r:$dest\Microsoft.Web.WebView2.WinForms.dll" "/out:$dest\PreviewTest.exe" "/win32icon:$dest\app.ico" "$PSScriptRoot\Smoke.cs"
if ($LASTEXITCODE) {throw 'Ошибка сборки.'}
$proc=Start-Process -FilePath "$dest\PreviewTest.exe" -WindowStyle Hidden -WorkingDirectory $dest -PassThru
if (!$proc.WaitForExit(36000)) { throw 'Preview test timeout' }
Get-Content -LiteralPath "$dest\native.txt"
Copy-Item -LiteralPath "$dest\native.png" -Destination $PSScriptRoot -Force
