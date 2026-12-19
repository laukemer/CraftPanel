using System;
using System.IO;
using System.Text;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;

internal sealed partial class Setup {
    static readonly string Journal=Path.Combine(Root,"pending.install");
    static void BeginSwitch(string old){
        if(File.Exists(Maintenance))File.Copy(Maintenance,old+".exe",false);
        var tmp=old+".tmp";
        using(var file=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
            var line=Encoding.ASCII.GetBytes(Path.GetFileName(old));
            file.Write(line,0,line.Length);file.Flush(true);
        }
        File.Move(tmp,Journal);
    }
    // A previous application and its maintenance installer are kept together until commit.
    static void Recover(){
        if(!File.Exists(Journal))return;
        if((File.GetAttributes(Journal)&FileAttributes.ReparsePoint)!=0||new FileInfo(Journal).Length>64)
            throw new InvalidDataException("Invalid update journal.");
        string name=File.ReadAllText(Journal);
        if(!System.Text.RegularExpressions.Regex.IsMatch(name,@"\Aprevious-[a-f0-9]{32}\z"))throw new InvalidDataException("Invalid journal path.");
        var old=Path.Combine(Root,name);
        VerifyRoot(old);VerifyRoot(Bin);
        Mutex m;
        if(Mutex.TryOpenExisting(RunningKey,out m)){m.Dispose();throw new IOException("Закройте панель и снова запустите установщик для восстановления.");}
        if(Directory.Exists(old)){
            var marker=Path.Combine(old,"craftpanel.install");
            if(!File.Exists(marker)||File.ReadAllText(marker)!="CraftPanel 2"||!File.Exists(Path.Combine(old,"CraftPanel.exe")))
                throw new InvalidDataException("Previous package not found.");
            if(Directory.Exists(Bin))Directory.Move(Bin,Path.Combine(Root,"incomplete-"+Guid.NewGuid().ToString("N")));
            Directory.Move(old,Bin);
        }
        if(!File.Exists(Exe))throw new IOException("Missing previous application.");
        if(File.Exists(old+".exe")){
            if((File.GetAttributes(old+".exe")&FileAttributes.ReparsePoint)!=0)throw new IOException("Unexpected link.");
            if(!File.Exists(Maintenance)||FileHash(Maintenance)!=FileHash(old+".exe")){
                var copy=Path.Combine(Root,"recover-"+Guid.NewGuid().ToString("N")+".exe");
                File.Copy(old+".exe",copy);
                if(File.Exists(Maintenance))File.Replace(copy,Maintenance,null);else File.Move(copy,Maintenance);
            }
            Registry.SetValue(Settings,"SetupSHA256",FileHash(Maintenance));
        }
        using(var key=Registry.CurrentUser.CreateSubKey(Key)){
            key.SetValue("DisplayVersion",FileVersionInfo.GetVersionInfo(Exe).ProductVersion??"");
        }
        File.Delete(Journal);File.Delete(old+".exe");
    }
    static void StartAndCheck(){
        using(var proc=Process.Start(new ProcessStartInfo(Exe,"/verify-start"){WorkingDirectory=Bin,UseShellExecute=false}))
        using(var ev=new EventWaitHandle(false,EventResetMode.ManualReset,@"Local\CraftPanelReady-"+proc.Id)){
            for(int i=0;i<180;i++){
                if(ev.WaitOne(250))return;
                if(proc.HasExited)throw new IOException("Новая версия закрылась до запуска библиотеки.");
            }
            throw new IOException("Запуск не подтверждён. Закройте панель и повторно откройте установщик для восстановления.");
        }
    }
    static int Handoff(string[] args){
        int pid;bool restart=args[0]=="/update";
        if(!Int32.TryParse(args[1],out pid)||pid<=0)return 1;
        try{
            using(var owner=Process.GetProcessById(pid)){
                if(!owner.WaitForExit(45000))throw new IOException("CraftPanel ещё работает. Серверы не остановлены.");
            }
        }catch(ArgumentException){}
        int result=1;
        using(var ui=new Setup()){
#if QA
            ui.ShowInTaskbar=false;ui.Opacity=0;
#endif
            ui.busy=true;ui.desktop.Visible=false;ui.action.Visible=false;ui.bar.Visible=true;
            ui.ControlBox=false;ui.state.Text=T("Подготовка обновления","Preparing update");
            ui.Shown+=async (sender,e)=>{
                try{
                    await Task.Run(()=>Install(File.Exists(Links[1]),(n,s)=>ui.Invoke(new Action(()=>{
                        ui.bar.Value=n;ui.state.Text=s;
                    })),restart));
                    result=0;
                }catch(Exception ex){
                    try{File.AppendAllText(Path.Combine(Root,"update.log"),DateTime.UtcNow.ToString("o")+" "+BuildInfo.Version+" "+ex.GetType().Name+Environment.NewLine);}catch{}
#if QA
                    File.WriteAllText(Path.Combine(Root,"error.txt"),ex.Message);
#else
                    MessageBox.Show(ui,ex.Message,"CraftPanel",MessageBoxButtons.OK,MessageBoxIcon.Error);
                    if(restart&&File.Exists(Exe)&&!File.Exists(Journal))Process.Start(Exe);
#endif
                }finally{ui.busy=false;ui.Close();}
            };
            Application.Run(ui);
        }
        return result;
    }
}
