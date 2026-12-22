using System;
using System.IO;
using System.Text;
using System.Windows.Forms;
using System.Diagnostics;
using System.Drawing;
using System.Collections.Generic;
using System.Web.Script.Serialization;
using System.Threading;
using System.Threading.Tasks;
using System.Runtime.InteropServices;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Web.WebView2.Core;

[assembly: System.Reflection.AssemblyTitle("CraftPanel")]
[assembly: System.Reflection.AssemblyProduct("CraftPanel")]
internal sealed class CraftPanel : Form {
    const string Document = "https://panel.example/index.html";
    static readonly string Folder = Path.GetDirectoryName(Application.ExecutablePath);
#if QA
    static readonly string Data=Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"),"CraftPanel");
#else
    static readonly string Data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"CraftPanel");
#endif
    static readonly bool postUpdate=Array.IndexOf(Environment.GetCommandLineArgs(),"/verify-start")>=0;
    bool libraryReady,bootConfirmed;
    System.Windows.Forms.Timer bootTimer;
    readonly UpdateClient updates=new UpdateClient(Data);
    bool switching,checkingExit;
    string picked="", empty="";
    readonly Dictionary<string,string> chosenPaths=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
    readonly System.Windows.Forms.Timer clock=new System.Windows.Forms.Timer{Interval=20000};
    bool clockBusy;
    // Skip only explicitly disabled policies. The bridge remains the authority
    // for malformed files, time, session checks, locks and all mutations.
    static bool NeedsTick(string policy) {
        try {
            var file=new FileInfo(policy);
            if((file.Attributes & FileAttributes.ReparsePoint)!=0 || file.Length>131072)return true;
            using(var stream=file.Open(FileMode.Open,FileAccess.Read,FileShare.Read | FileShare.Delete))
            using(var reader=new StreamReader(stream,Encoding.UTF8,true)){
                if(stream.Length>131072)return true;
                var settings=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(reader.ReadToEnd());
                object value;
                if(settings==null || !settings.TryGetValue("restart",out value) || !(value is bool) || (bool)value)return true;
                foreach(string key in new[]{"startAt","commandAt","backupAt"})
                    if(!settings.TryGetValue(key,out value) || value as string!="")return true;
                return false;
            }
        } catch(Exception ex){Debug.WriteLine(ex.Message);return true;}
    }
    static List<string> ScheduledServers(){
        var ids=new List<string>();
        if(!Directory.Exists(Data))return ids;
        foreach(string policy in Directory.EnumerateFiles(Data,"policy-*.json")){
            string id=Path.GetFileNameWithoutExtension(policy).Substring(7);
            Guid parsed;
            if(Guid.TryParseExact(id,"N",out parsed) && File.Exists(Path.Combine(Data,"servers",id+".json")) && NeedsTick(policy))
                ids.Add(id);
        }
        return ids;
    }
    async void Scheduled(object sender,EventArgs e) {
        if(closing || switching || checkingExit || clockBusy || runningAction || (postUpdate&&!bootConfirmed))return;
        clockBusy=true;
        try{
            var ids=await Task.Run(()=>ScheduledServers());
            foreach(string id in ids){
                if(closing||runningAction)return;
                string req=Json.Serialize(new {op="scheduleTick",sid=id});
                try{await Task.Run(()=>Call(req,false));}
                catch(Exception ex){Debug.WriteLine(ex.Message);}
            }
        } catch(Exception ex){Debug.WriteLine(ex.Message);}finally{clockBusy=false;}
    }
    void CheckSelection(Dictionary<string,object> req,string key,bool optional=false) {
        object value;
        if(!req.TryGetValue(key,out value)||value==null||value as string==""){
            if(optional)return;
            throw new InvalidOperationException("Сначала выберите файл или папку в Windows.");
        }
        string expected;
        if(!(value is string)||!chosenPaths.TryGetValue(key,out expected)||expected!=(string)value)
            throw new InvalidOperationException("Выберите путь заново через окно Windows.");
    }
    static readonly string PowerShell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);
#if QA
    const string Key = "DesktopQA";
#else
    const string Key = "Desktop2";
#endif
    static readonly JavaScriptSerializer Json = new JavaScriptSerializer {MaxJsonLength=32000000};
    readonly WebView2 web = new WebView2();
    readonly object gate = new object();
    Process monitor;
    bool runningAction, closing;
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window, int cmd);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attr, ref int value,int size);

    [STAThread] static void Main() {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch (EntryPointNotFoundException) {}
        bool first;
        using (var mutex = new Mutex(true,@"Local\CraftPanel-"+Key,out first)) {
            if (!first) {
                foreach (var proc in Process.GetProcessesByName("CraftPanel")) {
                    try {
                        if (proc.MainWindowHandle != IntPtr.Zero && proc.MainModule.FileName == Application.ExecutablePath) {
                            ShowWindow(proc.MainWindowHandle,9);
                            SetForegroundWindow(proc.MainWindowHandle);
                            break;
                        }
                    } catch (System.ComponentModel.Win32Exception) {}
                }
                return;
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new CraftPanel());
        }
    }
    bool CanUpdate(){
        var status=Json.DeserializeObject(Call("{\"op\":\"library\"}",false)) as Dictionary<string,object>;
        if(status==null||!(bool)status["ok"])throw new IOException("Не удалось проверить состояние серверов.");
        var data=(Dictionary<string,object>)status["data"];
        foreach(Dictionary<string,object> entry in (object[])data["entries"])if((bool)entry["running"])return false;
        return true;
    }
    async void UpdateOnExit(){
        try{
            if(await Task.Run(()=>CanUpdate()))updates.Launch(false);
            else MessageBox.Show(this,"Серверы продолжают работу. Установка отложена до их штатной остановки.","CraftPanel");
        }catch(Exception ex){MessageBox.Show(this,ex.Message,"CraftPanel");}
        switching=true;Close();
    }
    CraftPanel() {
        Text = "CraftPanel  ·  Server Manager";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition = FormStartPosition.CenterScreen;
        var area=Screen.PrimaryScreen.WorkingArea;
        float scale;
        using(var g=Graphics.FromHwnd(IntPtr.Zero)) { scale=g.DpiX/96f; }
        Size=new Size(Math.Min((int)(1430*scale),area.Width-32),Math.Min((int)(944*scale),area.Height-32));
        MinimumSize=new Size(Math.Min(800,area.Width),Math.Min(550,area.Height));
        BackColor=Color.FromArgb(13,17,23);
        web.DefaultBackgroundColor=BackColor;
        web.Dock=DockStyle.Fill;
        Controls.Add(web);
        if(postUpdate){
            Enabled=false;
            bootTimer=new System.Windows.Forms.Timer{Interval=30000};
            bootTimer.Tick+=(o,e)=>{bootTimer.Stop();if(!bootConfirmed){switching=true;Close();}};
            bootTimer.Start();
        }
#if QA
        ShowInTaskbar=false;Opacity=0;
#endif
        Shown+=Initialize;
        FormClosing+=(sender,e)=>{
            if (!switching && (clockBusy || runningAction) && e.CloseReason == CloseReason.UserClosing) {
                e.Cancel=true;
                MessageBox.Show(this,"Дождитесь завершения операции. Окно можно свернуть.","CraftPanel");
                return;
            }
            if(!switching&&e.CloseReason==CloseReason.UserClosing&&updates.OnExit){
                e.Cancel=true;
                if(!checkingExit){checkingExit=true;clock.Stop();Enabled=false;UpdateOnExit();}
                return;
            }
            clock.Stop();closing=true;
            var p=monitor;
            if (p!=null) { try { p.StandardInput.Close(); } catch {} }
        };
    }
    async void Initialize(object sender,EventArgs e) {
        try {
            int dark=1;
            DwmSetWindowAttribute(Handle,20,ref dark,4);
            var profile=Path.Combine(Data,Key);
            // Start the library worker while WebView2 creates its environment.
            var environment=CoreWebView2Environment.CreateAsync(null,profile);
            monitor=StartBridge();
            var env=await environment;
            if(closing)return;
            await web.EnsureCoreWebView2Async(env);
            var core=web.CoreWebView2;
            core.Settings.AreDevToolsEnabled=false;
            core.Settings.AreDefaultContextMenusEnabled=false;
            core.Settings.AreHostObjectsAllowed=false;
            core.Settings.IsStatusBarEnabled=false;
            core.Settings.IsPasswordAutosaveEnabled=false;
            core.Settings.IsGeneralAutofillEnabled=false;
            core.Settings.IsWebMessageEnabled=true;
            core.Settings.AreBrowserAcceleratorKeysEnabled=false;
            core.SetVirtualHostNameToFolderMapping("panel.example",Path.Combine(Folder,"ui"),CoreWebView2HostResourceAccessKind.Deny);
            string items=Directory.CreateDirectory(Path.Combine(Data,"Items")).FullName;
            core.SetVirtualHostNameToFolderMapping("items.example",items,CoreWebView2HostResourceAccessKind.DenyCors);
            core.NavigationStarting+=(s,a)=> { if (a.Uri!=Document) a.Cancel=true; };
            core.NewWindowRequested+=(s,a)=>a.Handled=true;
            core.PermissionRequested+=(s,a)=>a.State=CoreWebView2PermissionState.Deny;
            core.DownloadStarting+=(s,a)=>a.Cancel=true;
            var previousState=WindowState;
            var previousBounds=Bounds;
            var previousBorder=FormBorderStyle;
            bool galleryFull=false;
            core.ContainsFullScreenElementChanged+=(s,a)=>{
                if (galleryFull==core.ContainsFullScreenElement || IsDisposed) return;
                galleryFull=core.ContainsFullScreenElement;
                if(galleryFull) {
                    var screen=Screen.FromControl(this);
                    previousState=WindowState;
                    previousBounds=WindowState==FormWindowState.Normal?Bounds:RestoreBounds;
                    previousBorder=FormBorderStyle;
                    WindowState=FormWindowState.Normal;
                    FormBorderStyle=FormBorderStyle.None;
                    Bounds=screen.Bounds;
                } else {
                    FormBorderStyle=previousBorder;
                    Bounds=previousBounds;
                    WindowState=previousState;
                }
            };
            core.WebMessageReceived+=Message;
            clock.Tick+=Scheduled;clock.Start();
            core.Navigate(Document);
        } catch(Exception ex) {
            if(!postUpdate)MessageBox.Show(this,ex.Message,"Не удалось открыть CraftPanel",MessageBoxButtons.OK,MessageBoxIcon.Error);
            Close();
        }
    }
    Process StartBridge() {
        var info = new ProcessStartInfo(PowerShell,@"-NoLogo -NoProfile -NonInteractive -File .\Bridge.ps1") {
            WorkingDirectory=Folder,UseShellExecute=false,CreateNoWindow=true,
            RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true,
            StandardOutputEncoding=Utf8,StandardErrorEncoding=Utf8
        };
        // Use the Windows PowerShell modules, even when launched from a pwsh 7 session.
        info.EnvironmentVariables["PSModulePath"]=Path.Combine(Path.GetDirectoryName(PowerShell),"Modules")
            +";"+Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),@"WindowsPowerShell\Modules");
        var p=Process.Start(info);
        p.BeginErrorReadLine();
        return p;
    }
    string Exchange(Process p,string json) {
        var data=Utf8.GetBytes(json+"\n");
        p.StandardInput.BaseStream.Write(data,0,data.Length);
        p.StandardInput.BaseStream.Flush();
        string result=p.StandardOutput.ReadLine();
        if (result==null || !result.StartsWith("{")) throw new IOException("Нет ответа от диспетчера. Проверьте Bridge.ps1 и права запуска PowerShell.");
        return result;
    }
    string Call(string json,bool poll) {
        if (poll) {
            lock(gate) {
                if(closing) return "{}";
                if(monitor==null || monitor.HasExited) { if(monitor!=null)monitor.Dispose(); monitor=StartBridge(); }
                try { return Exchange(monitor,json); }
                catch { try {monitor.StandardInput.Close();} catch {} monitor.Dispose(); monitor=null; throw; }
            }
        }
        using(var p=StartBridge()) {
            try { return Exchange(p,json); }
            finally { p.StandardInput.Close(); }
        }
    }
    static string RegisteredRoot(string sid) {
        Guid guid;
        if(!Guid.TryParseExact(sid,"N",out guid)) throw new ArgumentException("Выберите сервер.");
        string file=Path.Combine(Data,"servers",guid.ToString("N")+".json");
        var entry=Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(file));
        string path=Path.GetFullPath((string)entry["path"]);
        if(!Directory.Exists(path) || path.StartsWith(@"\\") || (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0) throw new DirectoryNotFoundException();
        return path;
    }
    static string Sha(string file) {
        using (var stream=File.OpenRead(file))
        using (var hash=System.Security.Cryptography.SHA256.Create()) return BitConverter.ToString(hash.ComputeHash(stream)).Replace("-","");
    }
    static string SelectFirewall(string Root) {
        if (Sha(Path.Combine(Root,"tools","Firewall.ps1"))!="058B78AFB9B314236A6005045C57B8C30F336D0D5C65FA5AF741BB1878530003" ||
            Sha(Path.Combine(Root,"FIREWALL_RADMIN.bat"))!="DFC4EE32ADB733E6E43841D3D2F0B466A2220DF5D21F59D54F5B5469F242F09D")
            throw new InvalidOperationException("Скрипт отличается от исходного. Выполнение отменено.");
        string file=Path.Combine(Root,"FIREWALL_RADMIN.bat");
        if(!File.Exists(file)) throw new FileNotFoundException(file);
        // Only a human-confirmed click can request the original interactive BAT.
        var start = new ProcessStartInfo(file) {
            WorkingDirectory=Root, UseShellExecute=true, Verb="runas",
            WindowStyle=ProcessWindowStyle.Normal
        };
        try {
            using (var proc=Process.Start(start)) {
                if (proc==null) throw new InvalidOperationException("Windows не открыла окно.");
            }
            return "Проверьте результат в окне FIREWALL_RADMIN.bat.";
        } catch (System.ComponentModel.Win32Exception ex) {
            if (ex.NativeErrorCode==1223) throw new InvalidOperationException("Запуск отменён в Windows.");
            Process.Start(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"),"/select,\""+file+"\"");
            throw new InvalidOperationException("Windows не открыла скрипт автоматически. Выберите для выделенного файла запуск от имени администратора.");
        }
    }
    static string Success(string message) { return Json.Serialize(new {ok=true,data=message}); }
    async void Message(object sender,CoreWebView2WebMessageReceivedEventArgs e) {
        if (checkingExit || switching || closing || e.Source!=Document || web.CoreWebView2.Source!=Document) return;
        int id=0;
        bool exclusive=false;
        string answer;
        try {
            string body=e.WebMessageAsJson;
            if (body.Length>262144) throw new ArgumentException("Слишком большой запрос.");
            var req=Json.Deserialize<Dictionary<string,object>>(body);
            id=Convert.ToInt32(req["id"]);
            string op=(string)req["op"];
            const string allowed="library inspect attach detach pickExisting pickNew state schema catalog start stop restart command stats progress pause plan generate continue settings profile log backup verify restore diagnostics reset update check copy open firewall eula projectSite acceptLicense javaInstall setHeap switchWorld itemsCatalog wizardMeta wizardCheck wizardCreate wizardProgress contentList contentCheck contentSearch contentInstall contentManage contentUpgrade contentRollback contentDetails pickJar pickPack pickBackup pickWorld pickStorage pickExport pickTheme wizardCancel wizardBuilds engineCheck engineUpdate netStatus netPublic netProbe netInstall netControl netSave netBind netMap netClaim netAgentInfo vaultRename vaultDelete vaultImport vaultExport vaultSettings backupClone scheduleSave fileList fileRead fileSave worldImport themeList themeImport themeExport themeRemove themeCreate packSearch packVersions packInspect packMeta packUpdate crossplayCheck crossplayInstall migrateInfo migrateCheck migratePlan migrateApply migrateUndo appUpdate appInstall serverConfig serverRuntime serverRules modeInfo modeSave listingInfo listingSave localTitleInfo localTitleSave seedCatalog seedPlan seedApply";
            if(Array.IndexOf(allowed.Split(' '),op)<0) throw new ArgumentException("Неизвестная операция.");
            object logName;
            bool plainLog=op=="log" && req.TryGetValue("name",out logName) && logName is string
                && !((string)logName).EndsWith(".gz",StringComparison.OrdinalIgnoreCase);
            bool poll=op=="state" || op=="schema" || op=="catalog" || op=="library" || op=="wizardProgress"
                || op=="seedCatalog" || plainLog;
            var reads=new[]{"contentSearch","contentDetails","contentList","contentCheck","itemsCatalog","wizardMeta","wizardCheck","wizardCancel","wizardBuilds","engineCheck","netStatus","netPublic","netProbe","netAgentInfo","fileList","fileRead","themeList","packSearch","packVersions","packInspect","packMeta","crossplayCheck","appUpdate","serverConfig","modeInfo","listingInfo","localTitleInfo","seedCatalog","seedPlan","migrateCheck","migrateInfo","migratePlan","eula","projectSite"};
            if(!poll && Array.IndexOf(reads,op)<0 && op!="open" && op!="copy" && op!="plan" && op!="log") {
                if(clockBusy || runningAction) throw new InvalidOperationException("Уже выполняется другая операция.");
                exclusive=true; runningAction=true;
            }
            if(op=="appUpdate"){
                if(postUpdate&&!bootConfirmed&&(string)req["action"]=="startup"){
                    if(!libraryReady){switching=true;BeginInvoke(new Action(Close));return;}
#if QA
                    File.WriteAllText(Path.Combine(Data,"confirmed.txt"),BuildInfo.Version);
#endif
                    using(var ev=EventWaitHandle.OpenExisting(@"Local\CraftPanelReady-"+Process.GetCurrentProcess().Id))ev.Set();
                    bootConfirmed=true;bootTimer.Stop();Enabled=true;
#if QA
                    switching=true;BeginInvoke(new Action(Close));return;
#endif
                }
                answer=updates.Command(req);
            }else if(op=="appInstall"){
                if((string)req["confirm"]!="INSTALL")throw new InvalidOperationException("Подтвердите установку.");
                if(!await Task.Run(()=>CanUpdate()))throw new InvalidOperationException("Сначала штатно остановите работающие серверы. Обновление отложено.");
                updates.Launch(true);switching=true;answer=Success("Обновление запущено.");
                BeginInvoke(new Action(Close));
            }else if(op=="pickJar"||op=="pickBackup"||op=="pickPack"||op=="pickTheme"){
                string key=op=="pickJar"?"jarPath":op=="pickPack"?"packPath":op=="pickTheme"?"themePath":"zipPath";
                using(var dialog=new OpenFileDialog()){
                    dialog.Filter=op=="pickJar"?"Java Archive|*.jar":op=="pickPack"?"Modpack|*.mrpack;*.zip":"ZIP|*.zip";
                    dialog.CheckFileExists=true;dialog.Multiselect=false;dialog.RestoreDirectory=true;
                    string path=null;
                    if(dialog.ShowDialog(this)==DialogResult.OK){
                        path=Path.GetFullPath(dialog.FileName);
                        if(path.StartsWith(@"\\")||(File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)
                            throw new IOException("Выберите локальный файл без ссылок.");
                        chosenPaths[key]=path;
                    }
                    answer=Success(path);
                }
            }else if(op=="pickStorage"||op=="pickExport"||op=="pickWorld"){
                using(var dialog=new FolderBrowserDialog()){
                    dialog.Description=op=="pickWorld"?"Выберите мир с level.dat":op=="pickStorage"?"Хранилище вне папки сервера":"Папка для экспорта";
                    dialog.ShowNewFolderButton=op!="pickWorld";
                    string path=null;
                    if(dialog.ShowDialog(this)==DialogResult.OK){
                        path=Path.GetFullPath(dialog.SelectedPath);
                        chosenPaths[op=="pickStorage"?"folder":op=="pickExport"?"exportPath":"worldPath"]=path;
                    }
                    answer=Success(path);
                }
            }else if(op=="pickExisting"||op=="pickNew") {
                using(var dialog=new FolderBrowserDialog()){
                    dialog.Description=op=="pickNew"?"Выберите пустую папку нового сервера":"Выберите папку с Minecraft-сервером";
                    dialog.ShowNewFolderButton=op=="pickNew";
                    string chosen=null;
                    if(dialog.ShowDialog(this)==DialogResult.OK){
                        chosen=Path.GetFullPath(dialog.SelectedPath);
                        if(op=="pickNew") {
                            if(Directory.GetFileSystemEntries(chosen).Length!=0) throw new ArgumentException("Выберите пустую папку или создайте новую.");
                            empty=chosen;
                        } else picked=chosen;
                    }
                    answer=Success(chosen);
                }
            } else if(op=="eula" || op=="projectSite") {
                var target=op=="eula"?new Uri("https://www.minecraft.net/eula"):new Uri((string)req["url"]);
                if(target.Scheme!="https" || !target.IsDefaultPort || target.UserInfo!="" ||
                  Array.IndexOf(new[]{"www.minecraft.net","modrinth.com","www.curseforge.com","hangar.papermc.io","www.spigotmc.org","github.com","playit.gg","ngrok.com","dashboard.ngrok.com","mcsrvstat.us","localtonet.com","gofrp.org","www.duckdns.org","geysermc.org"},target.Host)<0)
                    throw new ArgumentException("Ссылка вне каталога.");
                Process.Start(new ProcessStartInfo(target.AbsoluteUri){UseShellExecute=true});
                answer=Success("Открыто в браузере.");
            } else if(op=="open") {
                string Root=RegisteredRoot((string)req["sid"]);
                string name=(string)req["name"];
                if(Array.IndexOf(new[]{"","mods","plugins","logs","backups","config","world"},name)<0) throw new ArgumentException();
                string path=Path.Combine(Root,name);
                if(!Directory.Exists(path)) throw new DirectoryNotFoundException(path);
                Process.Start(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"),"\""+path+"\"");
                answer=Success("Папка открыта.");
            } else if(op=="copy") {
                Clipboard.SetText((string)req["text"]);
                answer=Success("Скопировано в буфер обмена.");
            } else if(op=="firewall") {
                if((string)req["confirm"]!="RADMIN") throw new ArgumentException("Требуется подтверждение.");
                answer=Success(SelectFirewall(RegisteredRoot((string)req["sid"])));
            } else {
                if(op=="vaultSettings")CheckSelection(req,"folder",true);
                if(op=="vaultExport"||op=="themeExport")CheckSelection(req,"exportPath");
                if(op=="vaultImport"||op=="backupClone")CheckSelection(req,"zipPath");
                if(op=="worldImport")CheckSelection(req,"worldPath");
                if(op=="themeImport")CheckSelection(req,"themePath");
                if(op=="packInspect"||op=="packUpdate"||op=="wizardCreate")CheckSelection(req,"packPath",true);
                if(op=="wizardCreate"||op=="wizardCheck"||op=="wizardBuilds")CheckSelection(req,"jarPath",true);
                if(op=="inspect"||op=="attach"||op=="wizardCreate"||op=="backupClone"){
                    string candidate=(string)req["path"];
                    if(String.IsNullOrEmpty(candidate) || ((op=="wizardCreate"||op=="backupClone")?candidate!=empty:(candidate!=picked && candidate!=empty)))
                        throw new InvalidOperationException("Сначала выберите папку через окно Windows.");
                }
                answer=await Task.Run(()=>Call(body,poll));
                if(op=="library"&&postUpdate&&!bootConfirmed){
                    var result=Json.DeserializeObject(answer) as Dictionary<string,object>;
                    libraryReady=result!=null&&result.ContainsKey("ok")&&result["ok"] is bool&&(bool)result["ok"];
                }
            }
        } catch(Exception ex) { answer=Json.Serialize(new {ok=false,error=ex.Message}); }
        finally { if(exclusive) runningAction=false; }
        if(!closing && !web.IsDisposed && web.CoreWebView2!=null)
            web.CoreWebView2.PostWebMessageAsJson("{\"id\":"+id+",\"response\":"+answer+"}");
    }
}
