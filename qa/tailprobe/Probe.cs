using System;
using System.IO;
using System.Diagnostics;
class Test {
 public static void Main(string[] args) {
    int rounds=int.Parse(args[1]);
    long total=0;
    var watch = Stopwatch.StartNew();
    for(int i=0;i<rounds;i++){
        using(var file = File.Open(args[0], FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
            bool skip;total+=CraftPanelLog.Window(file,500,out skip).Length;
        }
    }
    Console.WriteLine("{0} {1}",total,watch.ElapsedTicks*1000000/Stopwatch.Frequency);
 }
}