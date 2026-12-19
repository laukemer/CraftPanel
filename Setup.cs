using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Collections.Generic;
using System.Windows.Forms;
using System.Diagnostics;
using System.Drawing;
using System.Threading;
using System.Threading.Tasks;
using System.Reflection;
using System.Security.Cryptography;
using Microsoft.Win32;

[assembly: AssemblyTitle("CraftPanel Setup")]
[assembly: AssemblyProduct("CraftPanel")]
internal sealed partial class Setup : Form {
    const string Client=@"Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}";
#if QA
    static readonly string Root=Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"),"Test-Install");
    const string Key=@"Software\CraftPanel-QA\Uninstall";
    const string Settings=@"HKEY_CURRENT_USER\Software\CraftPanel-QA";
    static readonly string[] Links={Path.Combine(Root,"Start.lnk"),Path.Combine(Root,"Desktop.lnk")};
    const string RunningKey=@"Local\CraftPanel-DesktopQA";
#else
    const string RunningKey=@"Local\CraftPanel-Desktop2";
    const string Key=@"Software\Microsoft\Windows\CurrentVersion\Uninstall\CraftPanel";
    const string Settings=@"HKEY_CURRENT_USER\Software\CraftPanel";

    static readonly string Root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","CraftPanel");
    static readonly string[] Links={Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs),"CraftPanel.lnk"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),"CraftPanel.lnk")};
#endif
    static readonly string Bin=Path.Combine(Root,"app");
    static readonly string Exe=Path.Combine(Bin,"CraftPanel.exe");
    static readonly string Maintenance=Path.Combine(Root,"Setup.exe");

    static readonly bool Russian=System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName=="ru";
    static string T(string ru,string en) {return Russian?ru:en;}
    static Stream Resource(string name){return Assembly.GetExecutingAssembly().GetManifestResourceStream(name);}
    static string Hash(Stream stream){using(var sha=SHA256.Create())return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","");}
    static void Check(string name,Stream stream){
        using(var reader=new StreamReader(Resource("checks"))){
            var hash=reader.ReadToEnd().Split('\n').First(s=>s.StartsWith(name+" ")).Substring(name.Length+1).Trim();
            if(hash!=Hash(stream))throw new InvalidDataException(T("Повреждён установщик.","Damaged installer."));
            stream.Position=0;
        }
    }
    static bool HasWebView() {
        foreach(string key in new[]{@"HKEY_CURRENT_USER\Software\",@"HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\"}){
            Version v;
            if(Version.TryParse(Registry.GetValue(key+Client,"pv","") as string,out v)&&v.Major>90)return true;
        }
        return false;
    }
    static void VerifyRoot(string dir) {
        for(DirectoryInfo info=new DirectoryInfo(dir);info!=null;info=info.Parent)
            if(info.Exists && (info.Attributes&FileAttributes.ReparsePoint)!=0)throw new IOException("Unexpected link: "+info.FullName);
    }
    static void EnsureRuntime(string stage){
        if(HasWebView())return;
        var path=Path.Combine(stage,"MicrosoftEdgeWebview2Setup.exe");
        using(var data=Resource("runtime")){Check("runtime",data);using(var dest=new FileStream(path,FileMode.CreateNew))data.CopyTo(dest);}
        using(var p=Process.Start(new ProcessStartInfo(path,"/silent /install"){WorkingDirectory=stage,UseShellExecute=false,CreateNoWindow=true})){
            p.WaitForExit();
            if(!HasWebView())throw new IOException(T("Не удалось установить WebView2. Проверьте подключение к интернету.","WebView2 installation failed. Check your internet connection."));
        }
        File.Delete(path);
    }
    static void Extract(string stage) {
        using(var input=Resource("bundle")){
            Check("bundle",input);
            using(var zip=new ZipArchive(input,ZipArchiveMode.Read)){
                foreach(var e in zip.Entries){
                    string path=Path.GetFullPath(Path.Combine(stage,e.FullName));
                    if(!path.StartsWith(stage+@"\",StringComparison.OrdinalIgnoreCase)||e.FullName.Contains(":"))throw new InvalidDataException();
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    if(!String.IsNullOrEmpty(e.Name))e.ExtractToFile(path);
                }
            }
        }
        File.WriteAllText(Path.Combine(stage,"craftpanel.install"),"CraftPanel 2");
    }
    static void Link(string name,bool remove){
        dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic link=shell.CreateShortcut(name);
        if(File.Exists(name)&&!String.Equals((string)link.TargetPath,Exe,StringComparison.OrdinalIgnoreCase)){
            if(!remove)throw new IOException(T("Ярлык уже занят другим приложением. ","Shortcut belongs to a different app. ")+name);
            return;
        }
        if(remove){if(File.Exists(name))File.Delete(name);return;}
        link.TargetPath=Exe;link.IconLocation=Exe+",0";link.WorkingDirectory=Bin;link.Description="CraftPanel · Minecraft Server Manager";link.Save();
    }
    static string FileHash(string path){using(var input=File.OpenRead(path))return Hash(input);}
    static void CheckMaintenance(){
        if(!File.Exists(Maintenance)&&!Directory.Exists(Maintenance))return;
        if(File.Exists(Maintenance)&&(File.GetAttributes(Maintenance)&FileAttributes.ReparsePoint)==0){
            string current=FileHash(Maintenance);
            string known=Registry.GetValue(Settings,"SetupSHA256","") as string;
            // Accept the original 2.0 preview, which predates the per-user installer hash.
            if(current==known || current=="FBDE4AC963939DCA929397B9A0575703A2E7485CFDD6A095BB7709C14E0A2E5C" ||
                current==FileHash(Application.ExecutablePath))return;
        }
        throw new IOException(T("Файл Setup.exe в папке CraftPanel изменён или принадлежит другой программе. Он сохранён.","Setup.exe in the CraftPanel folder changed or belongs to another app. It has been preserved."));
    }
    static void CheckRunning(){
        Mutex m;
        if(Mutex.TryOpenExisting(RunningKey,out m)){
            m.Dispose();
            throw new IOException(T("Закройте окно CraftPanel и повторите попытку.","Close the CraftPanel window and retry."));
        }
        VerifyRoot(Bin);Directory.CreateDirectory(Root);Recover();CheckMaintenance();
        var marker=Path.Combine(Bin,"craftpanel.install");
        if(Directory.Exists(Bin)&&(!File.Exists(marker)||(File.GetAttributes(marker)&FileAttributes.ReparsePoint)!=0 ||
            new FileInfo(marker).Length>64 || File.ReadAllText(marker)!="CraftPanel 2"))throw new IOException(T("Папка приложения уже занята.","Application directory already in use."));
    }
    // Only remove files shipped by this package. User-created files and servers are never enumerated for deletion.
    static void CleanPackage(string dir){
        VerifyRoot(dir);
        if(!Directory.Exists(dir) || !String.Equals(Path.GetDirectoryName(dir),Root,StringComparison.OrdinalIgnoreCase))return;
        var dirs=new HashSet<string>();
        using(var input=Resource("bundle")){
            Check("bundle",input);
            using(var zip=new ZipArchive(input,ZipArchiveMode.Read)){
                foreach(var e in zip.Entries){
                    string path=Path.GetFullPath(Path.Combine(dir,e.FullName));
                    if(!path.StartsWith(dir+@"\",StringComparison.OrdinalIgnoreCase)||e.FullName.Contains(":"))throw new InvalidDataException();
                    string parent=Path.GetDirectoryName(path);
                    VerifyRoot(parent);dirs.Add(parent);
                    if(File.Exists(path))File.Delete(path);
                }
            }
        }
        File.Delete(Path.Combine(dir,"craftpanel.install"));
        dirs.Add(dir);
        foreach(var d in dirs.OrderByDescending(x=>x.Length))
            if(Directory.Exists(d)&&!Directory.EnumerateFileSystemEntries(d).Any())Directory.Delete(d);
    }
    static void Install(bool desktop,Action<int,string> step,bool restart=false){
        CheckRunning();
        var stage=Path.Combine(Root,"stage-"+Guid.NewGuid().ToString("N"));
        var old=Path.Combine(Root,"previous-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(stage);
        step(12,T("Проверка WebView2","Checking WebView2"));EnsureRuntime(stage);
        step(38,T("Проверка файлов","Checking files"));Extract(stage);
        step(68,T("Установка CraftPanel","Installing CraftPanel"));
        bool previous=Directory.Exists(Bin);
        if(previous){BeginSwitch(old);Directory.Move(Bin,old);}
        try{
            Directory.Move(stage,Bin);
            Link(Links[0],false);if(desktop)Link(Links[1],false);
            if(!String.Equals(Application.ExecutablePath,Maintenance,StringComparison.OrdinalIgnoreCase)){
                var tmp=stage+".exe";File.Copy(Application.ExecutablePath,tmp);
                CheckMaintenance();
                if(File.Exists(Maintenance))File.Replace(tmp,Maintenance,null);else File.Move(tmp,Maintenance);
            }
            Registry.SetValue(Settings,"SetupSHA256",FileHash(Maintenance));
            using(var k=Registry.CurrentUser.CreateSubKey(Key)){
                k.SetValue("DisplayName","CraftPanel");k.SetValue("DisplayVersion",BuildInfo.Version);
                k.SetValue("DisplayIcon",Exe);k.SetValue("InstallLocation",Bin);
                k.SetValue("UninstallString","\""+Maintenance+"\" /uninstall");
                k.SetValue("ModifyPath","\""+Maintenance+"\"");
            }
            step(89,T("Проверка установленной версии","Checking the installation"));
            if(FileVersionInfo.GetVersionInfo(Exe).ProductVersion!=BuildInfo.Version)throw new IOException("Installer version mismatch");
#if QA
            if(Environment.GetEnvironmentVariable("CP_TEST_FAILURE")=="1")throw new IOException("QA failure");
#endif
            if(restart)StartAndCheck();
            if(previous)File.Delete(Journal);
        }catch{
            if(previous)Recover();
            else if(Directory.Exists(Bin))Directory.Move(Bin,stage);
            throw;
        }
        if(previous){try{CleanPackage(old);File.Delete(old+".exe");}catch(IOException){}catch(UnauthorizedAccessException){}}
        step(100,T("Готово","Installed"));
    }
    static void Remove(){
        CheckRunning();
        if(MessageBox.Show(T("Удалить CraftPanel? Серверы, миры и настройки сохранятся.","Remove CraftPanel? Servers, worlds and preferences will be kept."),"CraftPanel",MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
        CheckMaintenance();
        foreach(string link in Links)Link(link,true);
        CleanPackage(Bin);
        Registry.CurrentUser.DeleteSubKeyTree(Key,false);
        if(File.Exists(Maintenance)&&!String.Equals(Application.ExecutablePath,Maintenance,StringComparison.OrdinalIgnoreCase))File.Delete(Maintenance);
    }
    readonly Label state=new Label();readonly Button action=new Button();
    readonly CheckBox desktop=new CheckBox();readonly ProgressBar bar=new ProgressBar();
    bool busy=false,done=false;
    Setup(){
        Text="CraftPanel "+BuildInfo.Version;Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition=FormStartPosition.CenterScreen;
        AutoScaleMode=AutoScaleMode.Dpi;AutoScaleDimensions=new SizeF(96,96);
        ClientSize=new Size(580,425);BackColor=Color.FromArgb(17,23,32);ForeColor=Color.White;
        Font=new Font("Segoe UI",10F);FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=false;
        var art=new PictureBox{Bounds=new Rectangle(0,0,580,138),SizeMode=PictureBoxSizeMode.StretchImage,Image=Image.FromStream(Resource("art"))};
        Controls.Add(art);
        Controls.Add(new Label{Text="CraftPanel",Font=new Font("Segoe UI",21,FontStyle.Bold),Bounds=new Rectangle(23,151,430,45)});
        Controls.Add(new Label{Text=BuildInfo.Version+"   /   x64",TextAlign=ContentAlignment.MiddleRight,ForeColor=Color.FromArgb(112,232,182),Bounds=new Rectangle(410,160,142,30)});
        state.Bounds=new Rectangle(26,202,530,61);state.ForeColor=Color.FromArgb(199,212,229);
        state.Text=T("Локальный менеджер серверов Minecraft Java и Bedrock. При необходимости установится Microsoft WebView2.","Local Minecraft Java and Bedrock server manager. Microsoft WebView2 will be installed if required.");
        Controls.Add(state);
        Controls.Add(new Label{Text=Bin,ForeColor=Color.FromArgb(160,177,200),AutoEllipsis=true,Bounds=new Rectangle(26,264,530,25)});
        desktop.Text=T("Создать ярлык на рабочем столе","Create desktop shortcut");desktop.Checked=true;desktop.Bounds=new Rectangle(28,298,505,27);Controls.Add(desktop);
        bar.Bounds=new Rectangle(29,306,519,9);bar.Visible=false;Controls.Add(bar);
        var cancel=new Button{Text=T("Закрыть","Close"),Bounds=new Rectangle(252,352,114,42),FlatStyle=FlatStyle.Flat};
        cancel.FlatAppearance.BorderColor=Color.FromArgb(70,80,95);
        cancel.Click+=(o,e)=>Close();Controls.Add(cancel);
        action.Text=File.Exists(Exe)?T("Обновить","Update"):T("Установить","Install");
        action.Bounds=new Rectangle(380,352,171,42);action.FlatStyle=FlatStyle.Flat;action.FlatAppearance.BorderSize=0;action.BackColor=Color.FromArgb(112,232,182);action.ForeColor=Color.FromArgb(8,40,30);
        action.Click+=async (sender,e)=>{
            if(done){Process.Start(Exe);Close();return;}
            busy=true;desktop.Visible=false;bar.Visible=true;action.Enabled=cancel.Enabled=false;
            bool add=desktop.Checked;
            try {
                await Task.Run(()=>Install(add,(value,msg)=>Invoke(new Action(()=>{bar.Value=value;state.Text=msg;}))));
                state.Text=T("CraftPanel установлен. Подключите папку сервера или создайте новый сервер.","CraftPanel is ready. Import your server folder or create a new server.");
                action.Text=T("Открыть","Launch");done=true;
            }catch(Exception ex){state.Text=ex.Message;desktop.Visible=true;bar.Visible=false;}
            finally{busy=false;action.Enabled=cancel.Enabled=true;}
        };
        Controls.Add(action);AcceptButton=action;CancelButton=cancel;
        FormClosing+=(o,e)=>{if(busy)e.Cancel=true;};
    }
    [STAThread] static int Main(string[] args){
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        bool auto=args.Contains("/install");
        try{
            bool first;
            using(var m=new Mutex(true,@"Local\CraftPanelSetup2",out first)){
                if(!first)return 2;
                if(args.Length==2&&(args[0]=="/update"||args[0]=="/onexit"))return Handoff(args);
                if(args.Contains("/uninstall"))Remove();
                else if(auto)Install(true,(n,s)=>{});
                else Application.Run(new Setup());
            }
            return 0;
        }catch(Exception ex){
            if(!auto)MessageBox.Show(ex.Message,"CraftPanel",MessageBoxButtons.OK,MessageBoxIcon.Error);
            else Console.Error.WriteLine(ex.Message);
            return 1;
        }
    }
}
