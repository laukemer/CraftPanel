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

                    if(!Root.EndsWith(@"MC-Panel\test",StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("Bad test root");
                    var startResult=await core.ExecuteScriptAsync("(()=>{const m=document.querySelector('#mode');m.value='LOCAL';m.dispatchEvent(new Event('change',{bubbles:true}));if(selected!=='LOCAL')return false;document.querySelector('[data-act=start]').click();return true;})()");
                    if(startResult!="true")throw new InvalidOperationException("Local launch not selected");
                    for(int i=0;i<110;i++){
                        await Task.Delay(600);
                        if(await core.ExecuteScriptAsync("!task && (st.ready || !st.running)")=="true")break;
                    }
                    var result=await core.ExecuteScriptAsync("JSON.stringify({ready:st.ready,ip:st.address,task,error:document.querySelector('#toast').innerText})");
                    File.WriteAllText(Path.Combine(Folder,"live.txt"),result);
                    if(await core.ExecuteScriptAsync("st.ready && !task && st.address==='127.0.0.1:25566'")!="true") throw new InvalidOperationException("Test server not ready");
                    await core.ExecuteScriptAsync("document.querySelector('#cmd').value='list';document.querySelector('#commandForm').requestSubmit()");
                    await Task.Delay(4100);
                    using(var file=File.Create(Path.Combine(Folder,"live.png"))) {
                        await core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                    }
                    await core.ExecuteScriptAsync("document.querySelector('[data-act=stop]').click();document.querySelector('[data-act=agree]').click()");
                    for(int i=0;i<95;i++){
                        await Task.Delay(600);
                        if(await core.ExecuteScriptAsync("!st.running && !task")=="true")break;
                    }
                    File.AppendAllText(Path.Combine(Folder,"live.txt"),await core.ExecuteScriptAsync("JSON.stringify({stopped:!st.running,task,result:document.querySelector('#toast').innerText})"));

                    using(var file=File.Create(Path.Combine(Folder,"native.png"))) {
                        await core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                    }
                }catch(Exception x){File.WriteAllText(Path.Combine(Folder,"live.txt"),x.Message);}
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
if (!$proc.WaitForExit(145000)) { throw 'Preview test timeout' }
Get-Content -LiteralPath "$dest\live.txt"
Copy-Item -LiteralPath "$dest\live.png" -Destination $PSScriptRoot -Force
