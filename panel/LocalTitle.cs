using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Web.Script.Serialization;
using Microsoft.Win32.SafeHandles;

public static class CraftLocalTitle
{
    const int MaxBytes = 8 * 1024 * 1024;
    sealed class Entry
    {
        public int index;
        public string name, address;
        internal int start, end;
        internal bool hidden;
    }

    // Only the root servers list and direct entry fields have meaning here.
    // Keep offsets so unknown tags (including icons) survive byte for byte.
    sealed class Nbt
    {
        readonly byte[] data;
        int pos, budget = 100000;
        public readonly List<Entry> entries = new List<Entry>();

        static void Check(bool ok)
        {
            if (!ok) throw new InvalidDataException("Неверный или неподдерживаемый формат servers.dat.");
        }

        int Take(int n)
        {
            Check(n >= 0 && n <= data.Length - pos);
            pos += n;
            return pos - n;
        }

        int Byte() { return data[Take(1)]; }
        int Count()
        {
            int n = (Byte() << 24) | (Byte() << 16) | (Byte() << 8) | Byte();
            Check(n >= 0);
            return n;
        }

        // Java DataInput.readUTF encodes each UTF-16 code unit separately.
        string Utf()
        {
            int size = (Byte() << 8) | Byte();
            int i = Take(size);
            var text = new StringBuilder(size);
            while (i < pos)
            {
                int a = data[i++];
                Check(a > 0 && a < 240);
                if (a >= 128)
                {
                    Check(a >= 192 && i < pos);
                    int b = data[i++];
                    Check((b & 192) == 128);
                    if (a < 224)
                    {
                        a = ((a & 31) << 6) | (b & 63);
                        Check(a == 0 || a >= 128);
                    }
                    else
                    {
                        Check(i < pos && (data[i] & 192) == 128);
                        a = ((a & 15) << 12) | ((b & 63) << 6) | (data[i++] & 63);
                        Check(a >= 2048);
                    }
                }
                text.Append((char)a);
            }
            return text.ToString();
        }

        public Nbt(byte[] bytes)
        {
            data = bytes;
            Check(Byte() == 10);
            Utf();
            Compound(0, null);
            Check(pos == data.Length);
        }

        void Compound(int depth, Entry entry)
        {
            Check(depth <= 32);
            var keys = new HashSet<string>();
            int type;
            while ((type = Byte()) != 0)
            {
                Check(--budget >= 0);
                string key = Utf();
                Check(keys.Add(key));
                if (depth == 0 && key == "servers")
                {
                    Check(type == 9);
                    int kind = Byte(), count = Count();
                    Check(count <= 1024 && (kind == 10 || (count == 0 && kind == 0)));
                    for (int i = 0; i < count; i++)
                    {
                        var item = new Entry { index = i };
                        Compound(1, item);
                        Check(item.name != null && item.address != null);
                        if (!item.hidden) entries.Add(item);
                    }
                }
                else if (entry != null && key == "name")
                {
                    Check(type == 8);
                    entry.start = pos;
                    entry.name = Utf();
                    entry.end = pos;
                }
                else if (entry != null && key == "ip")
                {
                    Check(type == 8);
                    entry.address = Utf();
                }
                else if (entry != null && key == "hidden")
                {
                    Check(type == 1);
                    entry.hidden = Byte() != 0;
                }
                else Skip(type, depth + 1);
            }
            Check(depth != 0 || keys.Contains("servers"));
        }

        void Skip(int type, int depth)
        {
            Check(depth <= 32);
            switch (type)
            {
                case 1: Take(1); break;
                case 2: Take(2); break;
                case 3: case 5: Take(4); break;
                case 4: case 6: Take(8); break;
                case 7: case 11: case 12:
                    int width = type == 7 ? 1 : type == 11 ? 4 : 8;
                    int count = Count();
                    Check(count <= data.Length / width);
                    Take(count * width);
                    break;
                case 8: Utf(); break;
                case 9:
                    int kind = Byte(), length = Count();
                    Check(length <= budget && kind <= 12 && (kind != 0 || length == 0));
                    budget -= length;
                    for (int i = 0; i < length; i++) Skip(kind, depth + 1);
                    break;
                case 10: Compound(depth, null); break;
                default: Check(false); break;
            }
        }
    }

    static string PathFor(string profile)
    {
        if (profile != "legacy" && profile != "default")
            throw new ArgumentException("Выберите профиль Minecraft.");
        string root = Environment.GetEnvironmentVariable("APPDATA");
        if (String.IsNullOrEmpty(root) || root.Length < 3 || root[1] != ':' || root[2] != '\\')
            throw new IOException("Недоступна локальная папка AppData.");
        return Path.Combine(root, profile == "default" ? @".minecraft\servers.dat" :
            @".tlauncher\legacy\Minecraft\game\servers.dat");
    }

    static string Proof(string profile, byte[] data)
    {
        using (var sha = SHA256.Create())
            return profile + "-" + Convert.ToBase64String(sha.ComputeHash(data));
    }

    static string Json(string proof, Nbt nbt)
    {
        var serializer = new JavaScriptSerializer { MaxJsonLength = 2 * 1024 * 1024 };
        try { return serializer.Serialize(new { proof, entries = nbt.entries }); }
        catch (InvalidOperationException) { throw new InvalidDataException("Список серверов слишком большой."); }
    }

    [StructLayout(LayoutKind.Sequential)]
    struct FileIdentity
    {
        public uint attributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME created, accessed, written;
        public uint volume, sizeHigh, sizeLow, links, idHigh, idLow;
    }

    [DllImport("kernel32.dll")]
    static extern bool GetFileInformationByHandle(SafeFileHandle file, out FileIdentity info);

    static void CheckPath(string path)
    {
        if (new DriveInfo(Path.GetPathRoot(path)).DriveType != DriveType.Fixed)
            throw new InvalidDataException("Выберите профиль на локальном диске.");
        var parts = new Stack<string>();
        for (string part = path; part != null; part = Path.GetDirectoryName(part))
            parts.Push(part);
        foreach (string part in parts)
            if ((File.GetAttributes(part) & FileAttributes.ReparsePoint) != 0)
                throw new InvalidDataException("Ссылки в пути к servers.dat не поддерживаются.");
    }

    static FileIdentity Identity(FileStream file)
    {
        FileIdentity info;
        if (!GetFileInformationByHandle(file.SafeFileHandle, out info) || info.links != 1)
            throw new InvalidDataException("Не удалось исключить ссылки на servers.dat.");
        return info;
    }

    static void CheckClient()
    {
        foreach (string process in new[] { "javaw", "Minecraft", "java" })
        {
            var group = Process.GetProcessesByName(process);
            try
            {
                foreach (var p in group)
                {
                    if (process == "java")
                    {
                        string title;
                        try { title = p.MainWindowTitle; }
                        catch (InvalidOperationException) { continue; } // Already exited.
                        if (title.IndexOf("Minecraft", StringComparison.OrdinalIgnoreCase) < 0 ||
                            title.StartsWith("Minecraft server", StringComparison.OrdinalIgnoreCase)) continue;
                    }
                    throw new InvalidDataException("Закройте Minecraft и другие окна Java (javaw.exe), затем повторите.");
                }
            }
            finally { foreach (var p in group) p.Dispose(); }
        }
    }

    static byte[] Change(byte[] bytes, Entry entry, string name)
    {
        using (var output = new MemoryStream())
        {
            output.Write(bytes, 0, entry.start);
            output.WriteByte(0);
            output.WriteByte(0);
            foreach (int c in name)
            {
                if (c < 128) output.WriteByte((byte)c);
                else
                {
                    if (c < 2048) output.WriteByte((byte)(192 | (c >> 6)));
                    else
                    {
                        output.WriteByte((byte)(224 | (c >> 12)));
                        output.WriteByte((byte)(128 | ((c >> 6) & 63)));
                    }
                    output.WriteByte((byte)(128 | (c & 63)));
                }
            }
            // At most 64 UTF-16 code units = 192 bytes.
            output.GetBuffer()[entry.start + 1] = (byte)(output.Length - entry.start - 2);
            output.Write(bytes, entry.end, bytes.Length - entry.end);
            if (output.Length > MaxBytes) throw new InvalidDataException("Размер servers.dat превысит 8 МиБ.");
            return output.ToArray();
        }
    }

    public static string Read(string profile)
    {
        return Access(profile, -1, null, null);
    }

    public static string Rename(string profile, int index, string proof, string name)
    {
        if (String.IsNullOrWhiteSpace(name) || name.Length > 64 || Array.Exists(name.ToCharArray(), Char.IsControl))
            throw new ArgumentException("Введите название от 1 до 64 символов без переносов строк.");
        try { new UTF8Encoding(false, true).GetByteCount(name); }
        catch (EncoderFallbackException) { throw new ArgumentException("Название содержит недопустимые символы."); }
        return Access(profile, index, proof, name.Trim());
    }

    static string Access(string profile, int index, string proof, string name)
    {
        string path = PathFor(profile);
        try
        {
            CheckPath(path);
            // CreateNew avoids following any pre-existing lock file. The original
            // stays open without write sharing until ReplaceFile has completed.
            using (var gate = name == null ? null : new FileStream(path + ".craftpanel.lock",
                FileMode.CreateNew, FileAccess.Write, FileShare.None, 1, FileOptions.DeleteOnClose))
            using (var file = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
            {
                FileIdentity original = Identity(file);
                if (file.Length > MaxBytes) throw new InvalidDataException("Размер servers.dat превышает 8 МиБ.");
                byte[] bytes = new BinaryReader(file).ReadBytes((int)file.Length);
                var nbt = new Nbt(bytes);
                string current = Proof(profile, bytes);
                if (name == null) return Json(current, nbt);
                if (current != proof) throw new InvalidDataException("Список изменился. Обновите список серверов.");
                Entry entry = nbt.entries.Find(e => e.index == index);
                if (entry == null) throw new InvalidDataException("Выберите видимую запись сервера.");
                if (name == entry.name) return Json(current, nbt);
                byte[] updated = Change(bytes, entry, name);
                string response = Json(Proof(profile, updated), new Nbt(updated));
                CheckClient();
                string stem = path + ".craftpanel-" + Guid.NewGuid().ToString("N");
                string temp = stem + ".tmp";
                var staged = File.Open(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                try
                {
                    using (staged)
                    {
                        staged.Write(updated, 0, updated.Length);
                        staged.Flush(true);
                    }
                    CheckPath(path);
                    using (var check = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
                    {
                        FileIdentity live = Identity(check);
                        if (original.volume != live.volume || original.idHigh != live.idHigh || original.idLow != live.idLow)
                            throw new InvalidDataException("Список изменился. Обновите список серверов.");
                        File.Replace(temp, path, stem + ".bak");
                    }
                    return response;
                }
                finally { if (File.Exists(temp)) File.Delete(temp); }
            }
        }
        catch (FileNotFoundException) { throw Missing(); }
        catch (DirectoryNotFoundException) { throw Missing(); }
        catch (UnauthorizedAccessException) { throw new IOException("Нет доступа к servers.dat."); }
        catch (IOException) { throw new IOException("Файл servers.dat занят или недоступен. Обновите список и повторите."); }
    }

    static IOException Missing()
    {
        return new IOException("Файл servers.dat не найден. Добавьте сервер в выбранном профиле Minecraft.");
    }
}
