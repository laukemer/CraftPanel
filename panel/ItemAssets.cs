using System;
using System.IO;
using System.IO.Compression;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using Json = System.Collections.Generic.Dictionary<string,object>;

public sealed class ItemIndex {
    static readonly JavaScriptSerializer json = new JavaScriptSerializer {MaxJsonLength=8000000,RecursionLimit=48};
    static byte[] Bytes(ZipArchiveEntry entry,int limit) {
        if(entry==null || entry.Length>limit || entry.Length<=0) return null;
        using(var reader=new BinaryReader(entry.Open())) return reader.ReadBytes((int)entry.Length);
    }
    static Json Parse(byte[] bytes) {
        if(bytes!=null) try {return json.DeserializeObject(Encoding.UTF8.GetString(bytes)) as Json;} catch(ArgumentException){} catch(InvalidOperationException){}
        return null;
    }
    static Json Read(ZipArchive z,string path,int limit=160000){return Parse(Bytes(z.GetEntry(path),limit));}
    static object Value(Json obj,string key) {object v; return obj!=null&&obj.TryGetValue(key,out v)?v:null;}
    static string Str(Json obj,string key) {return Value(obj,key) as string ?? "";}
    static string Id(string path,string ns) {return path.Contains(":")?path:ns+":"+path;}
    static string Asset(string id,string type) {
        var p=id.Split(':');
        return "assets/"+p[0]+"/"+type+"/"+p[1]+(type=="textures"?".png":".json");
    }
    static readonly Regex safe=new Regex(@"^[a-z0-9._-]+:[a-z0-9_./-]+$");
    static readonly Regex languageKeys=new Regex(@"^(?:effect\.minecraft\.|enchantment\.minecraft\.[a-z_]+$|attribute\.|item\.minecraft\.potion\.effect\.|trim_pattern\.|trim_material\.|instrument\.)");
    static string ResolveModel(Json model,int depth=0) {
        if(model==null || depth>9)return "";
        var val=Value(model,"model");
        if(val is string) return (string)val;
        string key=ResolveModel(val as Json,depth+1);
        if(key!="")return key;
        var cases=Value(model,"cases") as object[];
        if(cases!=null)foreach(var e in cases) {
            var when=Value(e as Json,"when");
            if(when!=null && json.Serialize(when).Contains("\"gui\"")) {
                key=ResolveModel(e as Json,depth+1);if(key!="")return key;
            }
        }
        foreach(string field in new[]{"fallback","on_false","base","on_true"}){
            key=ResolveModel(Value(model,field) as Json,depth+1);
            if(key!="")return key;
        }
        foreach(string field in new[]{"models","entries","cases"}){
            var children=Value(model,field) as object[];
            if(children!=null && children.Length>0) return ResolveModel(children[0] as Json,depth+1);
        }
        return "";
    }
    static Json Textures(ZipArchive z,string name,string ns) {
        Json textures=new Json();
        for(int i=0;i<8 && name!="";i++){
            name=Id(name,ns);
            var model=Read(z,Asset(name,"models"));
            if(model==null)break;
            var tex=Value(model,"textures") as Json;
            if(tex!=null)foreach(var pair in tex)if(!textures.ContainsKey(pair.Key))textures[pair.Key]=pair.Value;
            name=Str(model,"parent");
        }
        return textures;
    }
    static Bitmap Png(ZipArchive z,string id) {
        if(!safe.IsMatch(id))return null;
        var bytes=Bytes(z.GetEntry(Asset(id,"textures")),524288);
        if(bytes==null||bytes.Length<32 || bytes[0]!=137 || bytes[1]!=80 || bytes[2]!=78 || bytes[3]!=71 || bytes[16]!=0 || bytes[17]!=0 || bytes[18]>2 || bytes[20]!=0 || bytes[21]!=0 || bytes[22]>32)return null;
        using(var buffer=new MemoryStream(bytes))
        using(var original=new Bitmap(buffer)) {
            int w=Math.Min(64,Math.Min(original.Width,original.Height));
            var image=new Bitmap(w,w);
            using(var g=Graphics.FromImage(image)){
                g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                g.PixelOffsetMode=System.Drawing.Drawing2D.PixelOffsetMode.Half;
                g.DrawImage(original,new Rectangle(0,0,w,w),0,0,original.Width,Math.Min(original.Height,original.Width),GraphicsUnit.Pixel);
            }
            return image;
        }
    }
    static Bitmap FindPng(ZipArchive z,string ns,Json textures,params string[] keys) {
        foreach(string key in keys) {
            string v=key.StartsWith("=")?key.Substring(1):Str(textures,key);
            for(int i=0;v.StartsWith("#") && i<6;i++)v=Str(textures,v.Substring(1));
            if(v!=""){
                var png=Png(z,Id(v,ns)); if(png!=null)return png;
            }
        }
        return null;
    }
    static void Shade(Bitmap p,int rgb) {
        for(int i=0;i<p.Width;i++)for(int j=0;j<p.Height;j++){
            var c=p.GetPixel(i,j);
            p.SetPixel(i,j,Color.FromArgb(c.A,c.R*((rgb>>16)&255)/255,c.G*((rgb>>8)&255)/255,c.B*(rgb&255)/255));
        }
    }
    static Bitmap Composite(Bitmap first,Bitmap second) {
        if(first==null)return second;
        if(second!=null)using(second)using(var g=Graphics.FromImage(first))g.DrawImage(second,0,0,first.Width,first.Height);
        return first;
    }
    static Bitmap Cube(Bitmap side,Bitmap top,Bitmap front){
        var b=new Bitmap(48,48);
        top=top??new Bitmap(side); front=front??new Bitmap(side);
        using(side)using(top)using(front)using(var g=Graphics.FromImage(b)) {
            g.PixelOffsetMode=System.Drawing.Drawing2D.PixelOffsetMode.Half;
            g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
            Shade(side,0x939393);Shade(front,0xcacaca);
            g.DrawImage(side,new[]{new Point(24,22),new Point(46,11),new Point(24,47)});
            g.DrawImage(front,new[]{new Point(2,11),new Point(24,22),new Point(2,36)});
            g.DrawImage(top,new[]{new Point(24,0),new Point(46,11),new Point(2,11)});
        }
        return b;
    }

    static Bitmap Crop(Bitmap image,int x,int y,int w,int h) {
        return image.Clone(new Rectangle(x,y,w,h),PixelFormat.Format32bppArgb);
    }
    static Bitmap Special(ZipArchive z,string id) {
        string suffix=id.Contains("exposed")?"_exposed":id.Contains("oxidized")?"_oxidized":id.Contains("weathered")?"_weathered":"";
        string skin=null;
        if(id.EndsWith("_banner"))skin="banner/banner_base";
        if(id.EndsWith("copper_golem_statue"))skin="copper_golem/copper_golem"+suffix;
        if(id.EndsWith("copper_chest"))skin="chest/copper"+suffix;
        switch(id) {
            case "shield":skin="shield/shield_base_nopattern";break;
            case "player_head":skin="player/wide/steve";break;
            case "piglin_head":skin="piglin/piglin";break;
            case "skeleton_skull":skin="skeleton/skeleton";break;
            case "wither_skeleton_skull":skin="skeleton/wither_skeleton";break;
            case "zombie_head":skin="zombie/zombie";break;
            case "creeper_head":skin="creeper/creeper";break;
            case "chest":skin="chest/normal";break;
            case "trapped_chest":skin="chest/trapped";break;
            case "ender_chest":skin="chest/ender";break;
        }
        if(skin==null)return null;
        var bytes=Bytes(z.GetEntry("assets/minecraft/textures/entity/"+skin+".png"),524288);
        if(bytes==null||bytes.Length<32||bytes[16]!=0||bytes[17]!=0||bytes[18]!=0||bytes[20]!=0||bytes[21]!=0||bytes[22]!=0)return null;
        using(var stream=new MemoryStream(bytes))
        using(var tex=new Bitmap(stream)) {
            if(tex.Width<56||tex.Height<28)return null;
            if(id=="shield")return Crop(tex,1,1,12,22);
            if(id.EndsWith("_banner")){
                using(var cloth=Crop(tex,1,1,20,40))
                using(var wood=Crop(tex,0,42,42,4)){
                    var block=Png(z,"minecraft:block/"+id.Replace("_banner","_wool"));
                    if(block!=null)using(block)Shade(cloth,block.GetPixel(2,2).ToArgb());
                    var b=new Bitmap(24,44);using(var g=Graphics.FromImage(b)){g.DrawImageUnscaled(cloth,2,2);g.DrawImage(wood,0,0,24,2);}
                    return b;
                }
            }
            if(skin.StartsWith("chest/") && tex.Height>=43){
                var face=new Bitmap(14,14);
                using(var g=Graphics.FromImage(face)){
                    g.DrawImage(tex,new Rectangle(0,0,14,5),14,14,14,5,GraphicsUnit.Pixel);
                    g.DrawImage(tex,new Rectangle(0,5,14,9),14,33,14,9,GraphicsUnit.Pixel);
                    g.DrawImage(tex,new Rectangle(6,3,2,4),1,1,2,4,GraphicsUnit.Pixel);
                }
                return Cube(face,Crop(tex,14,0,14,14),null);
            }
            if(skin.StartsWith("copper_golem/"))return Cube(Crop(tex,0,10,10,8),Crop(tex,10,0,10,10),Crop(tex,10,10,10,8));
            return Cube(Crop(tex,0,8,8,8),Crop(tex,8,0,8,8),Crop(tex,8,8,8,8));
        }
    }
    static Bitmap Render(ZipArchive z,string ns,string id){
        if(ns=="minecraft"){
            var special=Special(z,id);
            if(special!=null)return special;
        }
        string path="assets/"+ns+"/items/"+id+".json";
        string model=ResolveModel(Read(z,path));
        if(model=="")model=ns+":item/"+id;
        Json tex=Textures(z,model,ns);
        var main=FindPng(z,ns,tex,"layer0","=item/"+id);
        if(main!=null){
            if(id.StartsWith("leather_")||id=="wolf_armor")Shade(main,0xb17b50);
            if(id.EndsWith("potion")||id=="tipped_arrow")Shade(main,0xe05fd1);
            main=Composite(main,FindPng(z,ns,tex,"layer1"));
            return Composite(main,FindPng(z,ns,tex,"layer2"));
        }
        var side=FindPng(z,ns,tex,"side","all","=block/"+id,"texture","wall","cross","particle","top","bottom","end","front");
        if(side==null)foreach(var pair in tex){side=FindPng(z,ns,tex,pair.Key);if(side!=null)break;}
        if(side==null)return null;
        if(id.EndsWith("leaves") || id=="short_grass"||id=="vine")Shade(side,0x83bc61);
        if(tex.ContainsKey("cross") || tex.ContainsKey("layer0") || id.Contains("glass_pane") || id.EndsWith("torch") || id.EndsWith("_rail"))return side;
        var top=FindPng(z,ns,tex,"top","end");
        if(id=="grass_block" && top!=null)Shade(top,0x8bc55c);
        var face=FindPng(z,ns,tex,"front");
        return Cube(side,top,face);
    }
    readonly List<object> rows=new List<object>();
    readonly HashSet<string> ids=new HashSet<string>();
    readonly Json labels=new Json();
    readonly string folder;
    readonly Json russian;
    readonly List<string> failures=new List<string>();
    ItemIndex(string path,string lang){
        folder=path;
        russian=string.IsNullOrEmpty(lang)?new Json():Parse(File.ReadAllBytes(lang))??new Json();
    }
    static readonly Regex modelPath=new Regex(@"^assets/([a-z0-9._-]+)/(items|models/item)/([a-z0-9_./-]+)\.json$");
    void Load(string file,bool vanilla) {
        using(var z=ZipFile.OpenRead(file)) {
            if(z.Entries.Count>200000)return;
            var languages=new Dictionary<string,Json[]>();
            bool modern=vanilla && z.GetEntry("assets/minecraft/items/diamond_sword.json")!=null;
            foreach(var entry in z.Entries){
                if(rows.Count>=14000)break;
                var m=modelPath.Match(entry.FullName);
                if(!m.Success || (modern && m.Groups[2].Value=="models/item"))continue;
                string ns=m.Groups[1].Value, item=m.Groups[3].Value,id=ns+":"+item;
                if(vanilla!=(ns=="minecraft") || id.Length>160 || ids.Contains(id) || id.Contains("..") || id=="minecraft:air")continue;
                if(!languages.ContainsKey(ns)){
                    string prefix="assets/"+ns+"/lang/";
                    var en=Read(z,prefix+"en_us.json",4000000)??new Json();
                    var ru=vanilla?russian:Read(z,prefix+"ru_ru.json",4000000)??new Json();
                    languages[ns]=new[]{en,ru};
                    if(vanilla)foreach(var pair in en)if(languageKeys.IsMatch(pair.Key)) labels[pair.Key]=new[]{pair.Value,Str(ru,pair.Key)};
                }
                var l=languages[ns];string key="item."+ns+"."+item.Replace('/','.');
                bool isBlock=false;
                if(Str(l[0],key)=="" && Str(l[1],key)=="") {isBlock=true;key="block."+ns+"."+item.Replace('/','.');}
                string english=Str(l[0],key),ruName=Str(l[1],key);
                if(english==""&&ruName=="" && !(vanilla&&modern))continue;
                ids.Add(id);
                bool hasImage=false;
                try {
                    using(var image=Render(z,ns,item)){
                        if(image!=null){
                            image.Save(Path.Combine(folder,rows.Count+".png"),ImageFormat.Png);
                            hasImage=true;
                        }
                    }
                } catch (ArgumentException){} catch(InvalidDataException){}
                rows.Add(new object[]{id,english,ruName,isBlock,hasImage});
            }
        }
    }
    public static bool Matches(string jar,string version) {
        try {
            using(var z=ZipFile.OpenRead(jar)){
                var v=Read(z,"version.json");
                bool match=Str(v,"id")==version||Str(v,"release_target")==version||Str(v,"name")==version;
                return (match || v==null && Path.GetFileNameWithoutExtension(jar)==version)&&z.GetEntry("assets/minecraft/lang/en_us.json")!=null;
            }
        } catch(InvalidDataException){return false;} catch(IOException){return false;}
    }
    public static void Build(string dir,string jar,string lang,string[] mods) {
        var index=new ItemIndex(dir,lang);
        index.Load(jar,true);
        foreach(string mod in mods) {
            try {index.Load(mod,false);}
            catch(IOException){index.failures.Add(Path.GetFileName(mod));}
            catch(InvalidDataException){index.failures.Add(Path.GetFileName(mod));}
            catch(ArgumentException){index.failures.Add(Path.GetFileName(mod));}
        }
        if(index.rows.Count==0)throw new InvalidDataException("Minecraft item registry is empty.");
        string result=json.Serialize(new{rows=index.rows,labels=index.labels,failures=index.failures});
        File.WriteAllText(Path.Combine(dir,"index.json"),result,new UTF8Encoding(false));
    }
}
