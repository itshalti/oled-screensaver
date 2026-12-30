use rustix::{
    fs::OFlags,
    ioctl::{Getter, ioctl, opcode},
};
use std::{
    collections::{HashMap, HashSet},
    fs::{self, File},
    io::{self, Read},
    os::unix::fs::OpenOptionsExt,
    path::PathBuf,
};

#[derive(Default)]
pub struct Gamepads(HashMap<PathBuf, Pad>);

struct Pad {
    file: File,
    axes: [u8; 64],
    held: HashSet<(u8, u8)>,
}

impl Gamepads {
    pub fn scan(&mut self) {
        let Ok(entries) = fs::read_dir("/dev/input") else {
            return;
        };
        for entry in entries.flatten() {
            let name = entry.file_name();
            if !name
                .to_string_lossy()
                .strip_prefix("js")
                .is_some_and(|s| s.parse::<u8>().is_ok())
            {
                continue;
            }
            let path = entry.path();
            if !self.0.contains_key(&path)
                && let Ok(pad) = Pad::open(&path)
            {
                eprintln!("watching gamepad {}", path.display());
                self.0.insert(path, pad);
            }
        }
    }

    pub fn connected(&self) -> bool {
        !self.0.is_empty()
    }

    pub fn active(&mut self) -> bool {
        let mut active = false;
        self.0.retain(|_, pad| match pad.read() {
            Ok(used) => {
                active |= used;
                true
            }
            Err(_) => false, // unplugged; the next scan picks up reconnects
        });
        active
    }
}

impl Pad {
    fn open(path: &std::path::Path) -> io::Result<Self> {
        let file = File::options()
            .read(true)
            .custom_flags(OFlags::NONBLOCK.bits() as i32)
            .open(path)?;
        type AxisMap = Getter<{ opcode::read::<[u8; 64]>(b'j', 0x32) }, [u8; 64]>;
        // SAFETY: Linux JSIOCGAXMAP writes ABS_CNT (64) bytes to the supplied buffer.
        let axes = unsafe { ioctl(&file, AxisMap::new()) }?;
        Ok(Self {
            file,
            axes,
            held: HashSet::new(),
        })
    }

    fn read(&mut self) -> io::Result<bool> {
        let mut buf = [0; 512];
        let mut active = !self.held.is_empty();
        loop {
            let n = match self.file.read(&mut buf) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(n) => n,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(active),
                Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                Err(e) => return Err(e),
            };
            for event in buf[..n].chunks_exact(8) {
                let value = i16::from_ne_bytes([event[4], event[5]]);
                active |= self.update(event[6], event[7], value);
            }
        }
    }

    fn update(&mut self, kind: u8, number: u8, value: i16) -> bool {
        let kind = kind & 0x7f; // JS_EVENT_INIT also reports held controls
        let down = match kind {
            1 => value != 0,
            2 => match self.axes.get(number as usize) {
                Some(2 | 5 | 9 | 10) => value > -30_000, // Xbox triggers rest at -32767
                Some(_) => value.unsigned_abs() > 5_000,
                None => return false,
            },
            _ => return false,
        };
        let key = (kind, number);
        if down {
            self.held.insert(key);
            true
        } else {
            self.held.remove(&key)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn short_tap_and_held_button_between_reads() {
        use std::{io::Write, os::fd::OwnedFd};
        let (reader, mut writer) = io::pipe().unwrap();
        rustix::fs::fcntl_setfl(&reader, OFlags::NONBLOCK).unwrap();
        let mut pad = Pad {
            file: File::from(OwnedFd::from(reader)),
            axes: [0; 64],
            held: HashSet::new(),
        };
        let [lo, hi] = 1i16.to_ne_bytes();
        let press = [0, 0, 0, 0, lo, hi, 1, 0];
        let release = [0, 0, 0, 0, 0, 0, 1, 0];
        writer.write_all(&press).unwrap();
        writer.write_all(&release).unwrap();
        assert!(pad.read().unwrap());
        assert!(!pad.read().unwrap());
        writer.write_all(&press).unwrap();
        assert!(pad.read().unwrap());
        assert!(pad.read().unwrap());
        writer.write_all(&release).unwrap();
        assert!(pad.read().unwrap());
        assert!(!pad.read().unwrap());
    }

    #[test]
    fn xbox_rest_drift_hold_and_release() {
        let mut pad = Pad {
            file: File::open("/dev/null").unwrap(),
            axes: [0; 64],
            held: HashSet::new(),
        };
        pad.axes[..8].copy_from_slice(&[0, 1, 2, 3, 4, 5, 16, 17]);
        for n in [2, 5] {
            assert!(!pad.update(0x82, n, -32767));
        }
        assert!(!pad.update(2, 0, -1800));
        assert!(pad.update(2, 5, -12000));
        assert!(pad.update(1, 0, 1));
        assert!(pad.update(2, 5, -32767));
        assert!(!pad.held.is_empty());
        assert!(pad.update(1, 0, 0));
        assert!(pad.held.is_empty());
        assert!(pad.update(2, 6, -32767));
        assert!(pad.update(2, 0, 12000));
    }
}
