using System;
using System.IO;

public static class ArchiveIntegrity {
    // ZipArchiveEntry does not expose Crc32 on .NET Framework 4.8.
    private static readonly uint[] Table = BuildTable();
    private static uint[] BuildTable() {
        var table = new uint[256];
        for (uint i=0;i<256;i++) {
            uint value=i;
            for (int bit=0;bit<8;bit++)
                value=(value>>1) ^ ((value&1)==0?0U:0xedb88320U);
            table[i]=value;
        }
        return table;
    }
    public static void Check(Stream input, long remaining, uint expected, byte[] buffer) {
        uint crc=0xffffffff;
        int n;
        while ((n=input.Read(buffer,0,buffer.Length))>0) {
            remaining-=n;
            if(remaining<0) throw new InvalidDataException("ZIP size mismatch");
            for(int i=0;i<n;i++) crc=Table[(byte)(crc^buffer[i])]^(crc>>8);
        }
        if(remaining!=0 || ~crc!=expected) throw new InvalidDataException("ZIP CRC32 mismatch");
    }
}
