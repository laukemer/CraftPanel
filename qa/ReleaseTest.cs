using System;
using System.IO;
using System.Web.Script.Serialization;
using System.Collections.Generic;
internal static class ReleaseTests {
    public static int Main(string[] args) {
        try {
            if(args.Length>0&&args[0]=="bridge"){
                Console.OutputEncoding=Console.InputEncoding=new System.Text.UTF8Encoding(false);
                var client=new UpdateClient(args[1]);
                string row;
                while((row=Console.ReadLine())!=null){
                    try{
                        var req=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(row);
                        Console.WriteLine(client.Command(req));
                    }catch(Exception e){Console.WriteLine(new JavaScriptSerializer().Serialize(new {ok=false,error=e.Message}));}
                }
                return 0;
            }
            var ordered=new[]{"1.0.0-alpha.0","1.0.0-beta.1","1.0.0-rc.2","1.0.0-rc.10","1.0.0","1.0.1","1.2.0","1.10.0","2.0.0"};
            for(int i=1;i<ordered.Length;i++){
                var a=ordered[i-1];var b=ordered[i];
                if(UpdateClient.CompareVersions(a,b)>=0||UpdateClient.CompareVersions(b,a)<=0||UpdateClient.CompareVersions(a,a)!=0)throw new Exception("SemVer");
            }
            if(args.Length==2){
                byte[] info=File.ReadAllBytes(Path.Combine(args[0],"update.json"));
                byte[] sig=File.ReadAllBytes(Path.Combine(args[0],"update.sig"));
                var m=UpdateClient.Verify(info,sig,args[1]);
                if(m.name!="CraftPanel-Setup-"+args[1]+"-x64.exe")throw new Exception("Wrong platform");
                int denied=0;
                foreach(string tag in new[]{BuildInfo.Version,"12.34.56"}){
                    try{UpdateClient.Verify(info,sig,tag);}catch(InvalidDataException){denied++;}
                }
                sig[0]^=1;
                try{UpdateClient.Verify(info,sig,args[1]);}catch(InvalidDataException){denied++;}
                if(denied!=3)throw new Exception("Signature/version rejection failed");
                Console.WriteLine("Signed manifest OK, three rejections OK");
            }
            Console.WriteLine("SemVer ordering passed");
            return 0;
        }catch(Exception e){Console.Error.WriteLine(e.Message);return 1;}
    }
}
