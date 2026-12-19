using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Diagnostics;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

internal sealed class UpdateClient {
    internal sealed class Preferences {
        public bool autoCheck=true, autoFetch=false, notify=true, onExit=false;
        public string channel="stable", checkedAt="", deferred="";
    }
    internal sealed class Manifest {
        public int schema { get; set; }
        public string repository {get;set;}
        public string platform {get;set;}
        public string version {get;set;}
        public string name {get;set;}
        public string sha256 {get;set;}
        public long size {get;set;}
    }
    sealed class Asset {
        public long id {get;set;}
        public string name {get;set;}
        public long size {get;set;}
    }
    sealed class Release {
        public string tag_name {get;set;}
        public bool draft {get;set;}
        public bool prerelease {get;set;}
        public string body {get;set;}
        public string published_at {get;set;}
        public Asset[] assets {get;set;}
    }
    static readonly Regex Semver=new Regex(@"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(alpha|beta|rc)\.(0|[1-9]\d*))?\z",RegexOptions.CultureInvariant);
    static JavaScriptSerializer Serializer(){return new JavaScriptSerializer{MaxJsonLength=8000000,RecursionLimit=30};}
    static readonly UTF8Encoding Utf=new UTF8Encoding(false);
    readonly string data, folder, prefs;
    readonly object gate=new object();
    Preferences options=new Preferences();
    Manifest package;
    long asset;
    string status="idle", error="", notes="", published="", latest="";
    int percent;
    volatile bool cancelled;
    Process active;
    internal UpdateClient(string root) {
        data=root;folder=Path.Combine(data,"Updates");prefs=Path.Combine(folder,"preferences.json");
        try{
            if(File.Exists(prefs)&&new FileInfo(prefs).Length<=8192)options=Serializer().Deserialize<Preferences>(File.ReadAllText(prefs))??new Preferences();
            if(options.channel!="preview")options.channel="stable";
        }catch{options=new Preferences();}
    }
    static void CheckPath(string path){
        for(var d=new DirectoryInfo(path);d!=null;d=d.Parent)
            if(d.Exists&&(d.Attributes&FileAttributes.ReparsePoint)!=0)throw new IOException("Недопустимая ссылка в папке обновлений.");
    }
    void Save(){
        CheckPath(folder);Directory.CreateDirectory(folder);
        var tmp=prefs+"."+Guid.NewGuid().ToString("N");
        using(var file=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
            var b=Utf.GetBytes(Serializer().Serialize(options));file.Write(b,0,b.Length);file.Flush(true);
        }
        if(File.Exists(prefs))File.Replace(tmp,prefs,null);else File.Move(tmp,prefs);
    }
    internal static int CompareVersions(string a,string b){
        var x=Semver.Match(a);var y=Semver.Match(b);
        if(!x.Success||!y.Success)throw new InvalidDataException("Некорректная версия выпуска.");
        for(int i=1;i<=5;i++){
            int cmp;
            if(i==4){
                var order=new[]{"alpha","beta","rc",""};
                cmp=Array.IndexOf(order,x.Groups[i].Value).CompareTo(Array.IndexOf(order,y.Groups[i].Value));
            }else{
                var a1=x.Groups[i].Value;var b1=y.Groups[i].Value;
                cmp=a1.Length.CompareTo(b1.Length);
                if(cmp==0)cmp=String.CompareOrdinal(a1,b1);
            }
            if(cmp!=0)return cmp;
        }
        return 0;
    }
    internal static Manifest Verify(byte[] bytes,byte[] signature,string version){
        using(var rsa=new RSACryptoServiceProvider()){
            rsa.PersistKeyInCsp=false;
            rsa.FromXmlString(BuildInfo.PublicKey);
            if(!rsa.VerifyData(bytes,"SHA256",signature))throw new InvalidDataException("Неверная подпись выпуска.");
        }
        var m=Serializer().Deserialize<Manifest>(Utf.GetString(bytes));
        if(m==null||m.schema!=1||m.repository!=BuildInfo.Repo||m.platform!="win-x64"||m.version!=version||
           m.name!="CraftPanel-Setup-"+version+"-x64.exe"||!Regex.IsMatch(m.sha256??"",@"\A[A-F0-9]{64}\z")||
           m.size<50000||m.size>160000000||CompareVersions(version,BuildInfo.Version)<=0)
            throw new InvalidDataException("Этот выпуск не подходит для установленной версии.");
        return m;
    }
    static bool ValidStream(Stream stream,Manifest m){
        if(stream.Length!=m.size)return false;
        using(var sha=SHA256.Create())return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","")==m.sha256;
    }
    bool IsReady(Manifest m){
        var path=Path.Combine(folder,m.name);
        if(!File.Exists(path)||(File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)return false;
        using(var f=File.OpenRead(path))return ValidStream(f,m);
    }
    string Cli(){
        foreach(var path in new[]{Path.Combine(data,"tools","gh.exe"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"GitHub CLI","gh.exe"),
              Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","GitHub CLI","gh.exe")}){
            if(File.Exists(path))return path;
        }
        throw new IOException("Для закрытых выпусков установите GitHub CLI и войдите через gh auth login.");
    }
    // GitHub CLI owns authentication and handles redirects. Only numeric asset IDs from this repository are allowed.
    void Get(long id,Stream dst,long limit,bool track){
        var endpoint="repos/"+BuildInfo.Repo+"/releases"+(id==0?"?per_page=50":"/assets/"+id);
        var start=new ProcessStartInfo(Cli(),"api --hostname github.com "+endpoint+(id==0?"":" --header Accept:application/octet-stream")){
            CreateNoWindow=true,UseShellExecute=false,RedirectStandardOutput=true,RedirectStandardError=true,RedirectStandardInput=true,
            WorkingDirectory=AppDomain.CurrentDomain.BaseDirectory
        };
        start.EnvironmentVariables["GH_PROMPT_DISABLED"]="1";
        start.EnvironmentVariables["GH_NO_UPDATE_NOTIFIER"]="1";
        start.EnvironmentVariables.Remove("GH_DEBUG");
        using(var p=new Process{StartInfo=start}){
            lock(gate){
                if(cancelled)throw new OperationCanceledException();
                p.Start();active=p;
            }
            try{
                p.StandardInput.Close();
                p.BeginErrorReadLine();
                using(var timer=new Timer(_=>{try{if(!p.HasExited)p.Kill();}catch{}},null,track?180000:30000,Timeout.Infinite)){
                    byte[] buf=new byte[32768];int n;long total=0;
                    while((n=p.StandardOutput.BaseStream.Read(buf,0,buf.Length))>0){
                        if(cancelled)throw new OperationCanceledException();
                        total+=n;
                        if(total>limit)throw new InvalidDataException("Превышен допустимый размер ответа GitHub.");
                        dst.Write(buf,0,n);
                        if(track)lock(gate)percent=(int)(total*99/limit);
                    }
                    p.WaitForExit();
                    if(cancelled)throw new OperationCanceledException();
                    if(p.ExitCode!=0)throw new IOException("GitHub недоступен или нет доступа к приватному проекту. Проверьте сеть и вход в GitHub CLI.");
                }
            }finally{
                lock(gate){active=null;try{if(!p.HasExited)p.Kill();}catch{}}
            }
        }
    }
    byte[] Read(long id,int max){using(var s=new MemoryStream()){Get(id,s,max,false);return s.ToArray();}}
    static Asset Find(Release r,string name){
        var a=(r.assets??new Asset[0]).SingleOrDefault(i=>i.name==name);
        if(a==null||a.id<=0)throw new InvalidDataException("В выпуске отсутствует "+name+".");
        return a;
    }
    void Search(){
        var releases=Serializer().Deserialize<Release[]>(Utf.GetString(Read(0,7600000)));
        Release best=null;
        foreach(var r in releases){
            if(r.draft||String.IsNullOrEmpty(r.tag_name)||!r.tag_name.StartsWith("v"))continue;
            var v=r.tag_name.Substring(1);
            if(!Semver.IsMatch(v)||(options.channel!="preview"&&(r.prerelease||v.Contains("-"))))continue;
            if(best==null||CompareVersions(v,best.tag_name.Substring(1))>0)best=r;
        }
        if(best==null)throw new IOException("В выбранном канале нет опубликованных выпусков.");
        var version=best.tag_name.Substring(1);
        Manifest found=null;
        long downloadId=0;
        if(CompareVersions(version,BuildInfo.Version)>0){
            found=Verify(Read(Find(best,"update.json").id,8192),Read(Find(best,"update.sig").id,1024),version);
            var installer=Find(best,found.name);
            if(installer.size!=found.size)throw new InvalidDataException("Размер не совпал с подписью выпуска.");
            downloadId=installer.id;
        }
        CheckPath(folder);
        bool ready=found!=null&&IsReady(found);
        lock(gate){
            options.checkedAt=DateTime.UtcNow.ToString("o");Save();
            package=found;asset=downloadId;latest=version;published=best.published_at;
            var body=best.body??"";notes=body.Substring(0,Math.Min(12000,body.Length));
            status=found==null?"current":ready?"ready":options.autoFetch?"downloading":"available";
            percent=ready?100:0;
        }
        if(found!=null&&!ready&&options.autoFetch)Download();
    }
    void Download(){
        CheckPath(folder);Directory.CreateDirectory(folder);
        var target=Path.Combine(folder,package.name);
        var tmp=target+"."+Guid.NewGuid().ToString("N")+".part";
        try{
            using(var f=new FileStream(tmp,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None)){
                Get(asset,f,package.size,true);f.Flush(true);f.Position=0;
                if(!ValidStream(f,package))throw new InvalidDataException("Повреждён установщик. SHA-256 не совпадает.");
            }
            lock(gate){
                if(cancelled)throw new OperationCanceledException();
                if(File.Exists(target)){
                    if((File.GetAttributes(target)&FileAttributes.ReparsePoint)!=0)throw new IOException("Недопустимый путь обновления.");
                    File.Replace(tmp,target,null);
                }else File.Move(tmp,target);
                percent=100;status="ready";
            }
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    void Run(bool search){
        try{if(search)Search();else Download();}
        catch(Exception ex){
            lock(gate){
                if(cancelled){status=package==null?"idle":"available";error="";percent=0;}
                else{
                    status="error";error=ex is IOException||ex is InvalidDataException?ex.Message:"Не удалось проверить выпуск. Проверьте подключение и повторите попытку.";
                    try{File.AppendAllText(Path.Combine(data,"operations.log"),DateTime.UtcNow.ToString("o")+" "+BuildInfo.Version+" updater "+ex.GetType().Name+Environment.NewLine);}catch{}
                }
            }
        }
    }
    internal bool OnExit {get{lock(gate)return status=="ready"&&options.onExit&&options.deferred!=latest;}}
    internal string Command(Dictionary<string,object> req){
        lock(gate){
            var action=(string)req["action"];
            bool busy=status=="checking"||status=="downloading";
            if(action=="cancel"){
                if(busy){cancelled=true;try{if(active!=null&&!active.HasExited)active.Kill();}catch{}}
            }else if(action=="later"){
                options.deferred=latest;Save();
            }else if(action=="options"){
                if(busy)throw new InvalidOperationException("Дождитесь завершения загрузки.");
                string channel=(string)req["channel"];
                if(channel!="preview"&&channel!="stable")throw new ArgumentException();
                if(options.channel!=channel){package=null;latest=notes=published=options.checkedAt=options.deferred=error="";status="idle";percent=0;}
                options.channel=channel;options.autoCheck=(bool)req["autoCheck"];options.autoFetch=(bool)req["autoFetch"];
                options.notify=(bool)req["notify"];options.onExit=(bool)req["onExit"];Save();
            }else if(!busy&&(action=="check"||action=="download"||(action=="startup"&&options.autoCheck))){
                bool search=action!="download";
                if(!search&&package==null)throw new InvalidOperationException("Проверьте наличие обновлений.");
                if(!search)options.deferred="";
                percent=0;error="";cancelled=false;
                status=search?"checking":"downloading";
                Task.Run(()=>Run(search));
            }
            return Serializer().Serialize(new{ok=true,data=new{current=BuildInfo.Version,date=BuildInfo.Date,repo=BuildInfo.Repo,
                options,status,error,latest,published,notes,percent,size=package==null?0:package.size}});
        }
    }
    internal void Launch(bool restart){
        lock(gate){
            if(status!="ready"||package==null)throw new InvalidOperationException("Проверенный установщик не найден.");
            CheckPath(folder);
            var file=Path.Combine(folder,package.name);
            if((File.GetAttributes(file)&FileAttributes.ReparsePoint)!=0)throw new IOException("Недопустимый файл.");
            using(var input=File.OpenRead(file)){
                if(!ValidStream(input,package)||FileVersionInfo.GetVersionInfo(file).ProductVersion!=package.version)
                    throw new InvalidDataException("Установщик изменён после проверки.");
                Process.Start(new ProcessStartInfo(file,(restart?"/update ":"/onexit ")+Process.GetCurrentProcess().Id){
                    UseShellExecute=false,WorkingDirectory=folder
                });
            }
        }
    }
}
