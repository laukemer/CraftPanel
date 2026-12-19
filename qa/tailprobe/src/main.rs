#![forbid(unsafe_code)]
use std::{
    env,
    error::Error,
    fs::File,
    hint::black_box,
    io::{self, Read, Seek, SeekFrom},
    time::Instant,
};

fn window<R: Read + Seek>(f: &mut R, n: usize) -> io::Result<Vec<u8>> {
    let len = f.seek(SeekFrom::End(0))?;
    let cap = len.min(2 * 1024 * 1024) as usize;
    let mut size = (n.saturating_mul(128)).clamp(8192, 512 * 1024).min(cap);
    loop {
        let mut buf = vec![0u8; size];
        f.seek(SeekFrom::Start(len - size as u64))?;
        f.read_exact(&mut buf)?;
        if size == cap || buf.iter().rev().filter(|&&b| b == b'\n').nth(n).is_some() {
            return Ok(buf);
        }
        size = (size * 2).min(cap);
    }
}
fn main() -> Result<(), Box<dyn Error>> {
    let mut args = env::args_os().skip(1);
    let path = args.next().ok_or("missing path")?;
    let loops = args
        .next()
        .ok_or("missing rounds")?
        .into_string()
        .map_err(|_| "rounds")?
        .parse::<u32>()?;
    let mut total = 0u64;
    let start = Instant::now();
    for _ in 0..loops {
        let buf = black_box(window(&mut File::open(&path)?, 500)?);
        total += buf.len() as u64;
    }
    println!("{} {}", total, start.elapsed().as_micros());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Cursor;
    #[test]
    fn boundaries() -> io::Result<()> {
        for len in [0, 1, 8192, 2 * 1024 * 1024, 3 * 1024 * 1024] {
            let raw = vec![b'a'; len];
            let got = window(&mut Cursor::new(&raw), 500)?;
            assert_eq!(got, &raw[len.saturating_sub(2 * 1024 * 1024)..]);
        }
        Ok(())
    }
    #[test]
    fn enough_lines() -> io::Result<()> {
        let raw = "Привет\r\n".repeat(10_000);
        let got = window(&mut Cursor::new(raw.as_bytes()), 500)?;
        assert_eq!(got.len(), 64000);
        assert!(raw.as_bytes().ends_with(&got));
        Ok(())
    }
    #[test]
    fn expand() -> io::Result<()> {
        let raw = ("\u{1f60a}".repeat(60) + "\n").repeat(1500);
        assert_eq!(window(&mut Cursor::new(raw.as_bytes()), 500)?.len(), 128000);
        Ok(())
    }
}
