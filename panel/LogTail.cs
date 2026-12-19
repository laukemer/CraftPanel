using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;

// Shared with the Windows PowerShell bridge via CraftPanel.exe. No extra process.
public static class CraftPanelLog {
    static readonly Regex Ansi = new Regex(@"\x1b\[[0-9;]*m", RegexOptions.Compiled);
    static readonly Regex Secret = new Regex(@"((?:token|password|secret|accesskey)\s*[=:]\s*)\S+",
        RegexOptions.Compiled | RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    // Take one bounded snapshot. Keep an extra delimiter so that a partial first
    // line, including any split UTF-8 code point, can be discarded safely.
    internal static byte[] Window(FileStream file, int count, out bool skip, bool fullWindow = false) {
        long end = file.Length;
        int cap = (int)Math.Min(end, 2 * 1024 * 1024);
        int size = fullWindow ? cap : Math.Min(cap, Math.Max(8192, Math.Min(count,4096) * 128));
        for (;;) {
            file.Position = end - size;
            byte[] data = new byte[size];
            int pos = 0;
            while (pos < size) {
                int read = file.Read(data, pos, size - pos);
                if (read == 0) break; // Truncated while reading
                pos += read;
            }
            skip = end > size;
            if (pos != size) {
                Array.Resize(ref data, pos);
                return data;
            }
            if (size == cap) return data;
            int lines = 0;
            for (int i = size - 1; i >= 0; --i)
                if (data[i] == 10 && ++lines > count) return data;
            size = Math.Min(cap, size * 2);
        }
    }

    static Encoding WideEncoding(FileStream file) {
        if (file.Length < 2) return null;
        file.Position = 0;
        int a = file.ReadByte(), b = file.ReadByte();
        if (a == 0xfe && b == 0xff) return Encoding.BigEndianUnicode;
        if (a == 0xff && b == 0xfe)
            return file.ReadByte() == 0 && file.ReadByte() == 0 ? Encoding.UTF32 : Encoding.Unicode;
        if (a == 0 && b == 0 && file.ReadByte() == 0xfe && file.ReadByte() == 0xff)
            return new UTF32Encoding(true, true);
        return null;
    }

    public static string[] Read(FileStream file, int count) {
        if (count < 1 || count > 3500) throw new ArgumentOutOfRangeException("count");
        bool skip;
        // A bytewise LF scan is only valid for UTF-8. Preserve UTF-16/32 BOMs
        // and code unit alignment even for a writer in the middle of a character.
        var wide = WideEncoding(file);
        var data = Window(file, count, out skip, wide != null);
        int start = 0;
        if (skip && wide != null) {
            int unit = wide.GetByteCount("A");
            start = (int)((unit - (file.Position - data.Length) % unit) % unit);
            start = Math.Min(start, data.Length);
        }
        var lines = new Queue<string>(count);
        using (var stream = new MemoryStream(data, start, data.Length - start, false))
        using (var reader = new StreamReader(stream, wide ?? Encoding.UTF8, !skip)) {
            if (skip) reader.ReadLine();
            string line;
            while ((line = reader.ReadLine()) != null) {
                if (lines.Count == count) lines.Dequeue();
                lines.Enqueue(line);
            }
        }
        var result = lines.ToArray();
        for (int i = 0; i < result.Length; ++i) {
            var line = result[i];
            if (line.Length > 2500) line = line.Substring(0,2500) + "…";
            if (line.IndexOf('\x1b') >= 0) line = Ansi.Replace(line,"");
            result[i] = Secret.Replace(line,"$1***");
        }
        return result;
    }
}
