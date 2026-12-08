use std::env;
use std::fs::{self, File};
use std::io::{self, BufWriter, Read, Write};
use std::path::Path;

#[derive(Clone, Copy, PartialEq)]
enum Mode {
    Size,
    Both,
    Lines,
    EntryBoth,
}

#[derive(Clone, Copy, Default)]
struct Metrics {
    bytes: u64,
    lines: u64,
}

fn count_lines(path: &Path) -> io::Result<u64> {
    let mut file = File::open(path)?;
    let mut buffer = [0; 64 * 1024];
    let mut lines = 0;
    loop {
        let count = file.read(&mut buffer)?;
        if count == 0 {
            return Ok(lines);
        }
        lines += buffer[..count]
            .iter()
            .filter(|&&byte| byte == b'\n')
            .count() as u64;
    }
}

fn measure(path: &Path, mode: Mode, follow_root: bool) -> io::Result<Metrics> {
    let metadata = if follow_root {
        fs::metadata(path)?
    } else {
        fs::symlink_metadata(path)?
    };
    let mut metrics = Metrics {
        bytes: metadata.len(),
        lines: 0,
    };
    if metadata.is_dir() {
        if mode == Mode::Lines {
            return Ok(metrics);
        }
        let child_mode = if mode == Mode::Both {
            Mode::Both
        } else {
            Mode::Size
        };
        for entry in fs::read_dir(path)? {
            let child = measure(&entry?.path(), child_mode, false)?;
            metrics.bytes += child.bytes;
            metrics.lines += child.lines;
        }
    } else if mode != Mode::Size && metadata.is_file() {
        metrics.lines = count_lines(path)?;
    }
    Ok(metrics)
}

fn main() -> io::Result<()> {
    let mut args = env::args_os().skip(1);
    let mode = args.next();
    let mode = match mode.as_deref().and_then(|mode| mode.to_str()) {
        Some("size") => Mode::Size,
        Some("both") => Mode::Both,
        Some("lines") => Mode::Lines,
        Some("entry-both") => Mode::EntryBoth,
        _ => {
            eprintln!("Usage: powerpath-metrics size|both|lines|entry-both PATH...");
            std::process::exit(2);
        }
    };

    let mut output = BufWriter::new(io::stdout().lock());
    for path in args {
        match measure(Path::new(&path), mode, true) {
            Ok(metrics) if mode != Mode::Size => {
                write!(output, "{}\t{}\0", metrics.bytes, metrics.lines)?
            }
            Ok(metrics) => write!(output, "{}\0", metrics.bytes)?,
            Err(_) => output.write_all(b"?\0")?,
        }
    }
    output.flush()
}
