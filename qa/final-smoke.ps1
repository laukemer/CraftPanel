$ErrorActionPreference='Stop'
$rootDir=Split-Path -Parent $PSScriptRoot
. "$rootDir\BuildInfo.ps1"
$dest=Join-Path $PSScriptRoot 'smoke-build'
if(Get-Process -Name CraftPanel -ErrorAction SilentlyContinue){throw 'Close CraftPanel before smoke test.'}
if(Test-Path -LiteralPath $dest){throw 'Smoke directory exists.'}
Copy-Item -LiteralPath "$rootDir\panel" -Destination $dest -Recurse
$hostCode=[IO.File]::ReadAllText("$rootDir\Host.cs")
$hook=@"
            core.NavigationCompleted+=async (ss,aa)=>{
                try {
                    string state="";
                    const string target="[...document.querySelectorAll('.libraryCard [data-act=selectServer]:enabled')].find(el=>pool.some(s=>s.id===el.dataset.id&&s.version==='26.4'))";
                    string[] checks={
                        "!!"+target,
                        "!!document.querySelector('#title') && st.version==='26.4'",
                        "document.querySelector('#tile-list img')?.naturalWidth>0"
                    };
                    for(int step=0;step<3;step++) {
                        bool ok=false;
                        for(int i=0;i<38;i++){
                            await Task.Delay(250);
                            if(await core.ExecuteScriptAsync(checks[step])=="true"){ok=true;break;}
                        }
                        if(!ok)throw new InvalidOperationException("Failed at "+step+" "+await core.ExecuteScriptAsync("document.querySelector('#page')?.innerText.slice(0,250)"));
                        state+=await core.ExecuteScriptAsync("document.querySelector('h1').textContent")+" ";
                        if(step==0){
                            using(var file=File.Create(Path.Combine(Folder,"library.png"))) {
                                await core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                            }
                            await core.ExecuteScriptAsync(target+".click()");
                        }
                        if(step==1)await core.ExecuteScriptAsync("go('items')");
                    }
                    state+=await core.ExecuteScriptAsync("({items:document.querySelector('#item-count').textContent,loaded:[...document.querySelectorAll('#tile-list img')].filter(el=>el.naturalWidth>0).length})");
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
[IO.File]::WriteAllText("$dest\Smoke.cs",$hostCode)
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "/r:$dest\Microsoft.Web.WebView2.Core.dll" "/r:$dest\Microsoft.Web.WebView2.WinForms.dll" "/out:$dest\PreviewTest.exe" "/win32icon:$dest\app.ico" "$dest\Smoke.cs" "$rootDir\UpdateClient.cs" $infoPath
if ($LASTEXITCODE) {throw 'Ошибка сборки.'}
$proc=Start-Process -FilePath "$dest\PreviewTest.exe" -WindowStyle Hidden -WorkingDirectory $dest -PassThru
if (!$proc.WaitForExit(36000)) { throw 'Preview test timeout' }
Get-Content -LiteralPath "$dest\native.txt"
foreach($name in 'library','native'){
    Copy-Item -LiteralPath "$dest\$name.png" -Destination "$PSScriptRoot\win-$name.png" -Force
}
