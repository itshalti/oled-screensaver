//! One-bit desktop. The green channel schedules the typing and drawing.
//! Only the camera and the pixel transitions need to run at display rate.
use crate::text::Mask;
use chrono::{NaiveDateTime, Timelike};
use std::f32::consts::TAU;

#[path = "macintosh/scenes.rs"]
mod scenes;

struct Desktop(Mask);
impl Desktop {
    fn dot(&mut self, x: i32, y: i32, ink: bool) {
        let i = 2 * (y as usize * self.0.w as usize + x as usize);
        debug_assert!(x >= 0 && x < self.0.w as i32 && y >= 0 && y < self.0.h as i32);
        self.0.rg[i] = if ink { 255 } else { 0 };
    }
    fn fill(&mut self, x: i32, y: i32, w: i32, h: i32, ink: bool) {
        for j in y..y + h {
            for i in x..x + w {
                self.dot(i, j, ink)
            }
        }
    }
    fn frame(&mut self, x: i32, y: i32, w: i32, h: i32) {
        self.fill(x, y, w, h, true);
        self.fill(x + 1, y + 1, w - 2, h - 2, false);
    }
    fn sprite(&mut self, x: i32, y: i32, rows: &[u16]) {
        for (j, bits) in rows.iter().enumerate() {
            for i in 0..16 {
                if bits & (0x8000 >> i) != 0 {
                    self.dot(x + i, y + j as i32, true)
                }
            }
        }
    }
    fn label(&mut self, mut x: i32, y: i32, s: &str, scale: i32) -> i32 {
        for c in s.chars() {
            let rows = glyph(c);
            let width = if c == ' ' {
                3
            } else {
                5 - rows.iter().fold(0, |a, b| a | b).trailing_zeros().min(4) as i32
            };
            for (j, bits) in rows.iter().enumerate() {
                for i in 0..width {
                    if bits & (16 >> i) != 0 {
                        self.fill(x + i * scale, y + j as i32 * scale, scale, scale, true)
                    }
                }
            }
            x += (width + 1) * scale;
        }
        x
    }
    fn window(&mut self, x: i32, y: i32, w: i32, h: i32, title: &str) {
        self.fill(x + 2, y + 2, w, h, true);
        self.frame(x, y, w, h);
        for j in (3..12).step_by(2) {
            self.fill(x + 2, y + j, w - 4, 1, true)
        }
        self.fill(x + 6, y + 1, 13, 12, false);
        self.frame(x + 8, y + 3, 9, 9);
        let half = title.len() as i32 * 3;
        self.fill(x + w / 2 - half - 3, y + 1, half * 2 + 6, 12, false);
        self.label(x + w / 2 - half, y + 4, title, 1);
        self.fill(x, y + 14, w, 1, true);
    }
    fn clock(&mut self, now: NaiveDateTime) {
        self.window(230, 37, 158, 115, "Alarm Clock");
        let (x, y) = (309, 82);
        let point = |turn: f32, r: f32| {
            (
                x + ((turn * TAU).sin() * r).round() as i32,
                y - ((turn * TAU).cos() * r).round() as i32,
            )
        };
        for i in 0..360 {
            let (a, b) = point(i as f32 / 360., 25.);
            self.dot(a, b, true)
        }
        for i in 0..12 {
            let (a, b) = point(i as f32 / 12., 21.);
            self.fill(a, b, 2, 2, true)
        }
        let minutes = now.minute() as f32 / 60.;
        for (turn, len) in [((now.hour12().1 as f32 + minutes) / 12., 13), (minutes, 18)] {
            for i in 0..=len * 2 {
                let (a, b) = point(turn, i as f32 / 2.);
                self.fill(a, b, 2, 2, true)
            }
        }
        self.sprite(
            251,
            77,
            &[
                0x600, 0x1f80, 0x30c0, 0x2040, 0x2040, 0x2040, 0x2040, 0x4020, 0x8010, 0xfff0, 0,
                0x600,
            ],
        );
        self.sprite(
            355,
            77,
            &[
                0x0100, 0x0310, 0x0708, 0x0f44, 0xff24, 0xff24, 0xff24, 0x0f44, 0x0708, 0x0310,
                0x0100,
            ],
        );
        for x in [237, 345] {
            self.frame(x, 114, 36, 14);
        }
        self.label(244, 118, "Time", 1);
        self.label(352, 118, "Date", 1);
        self.label(282, 114, &now.format("%H:%M").to_string(), 2);
        self.label(266, 136, &now.format("%a %d %b %Y").to_string(), 1);
    }
}

pub fn render(now: NaiveDateTime) -> Mask {
    let mut d = Desktop(Mask {
        w: 420,
        h: 1110,
        rg: vec![0; 420 * 1110 * 2],
    });
    for y in 18..280 {
        for x in (y % 2..420).step_by(2) {
            d.dot(x, y, true)
        }
    }
    d.fill(0, 17, 420, 1, true);
    d.sprite(
        10,
        1,
        &[
            0x0180, 0x0300, 0x0400, 0x39c0, 0x7fe0, 0xffc0, 0xff80, 0xff80, 0xffc0, 0xffe0, 0x7fe0,
            0x7fc0, 0x3180,
        ],
    );
    d.label(34, 5, "File   Edit   View   Special", 1);
    d.label(377, 5, &now.format("%H:%M").to_string(), 1);
    d.window(24, 36, 184, 100, "Macintosh HD");
    d.label(30, 55, "3 items      65K in disk", 1);
    for y in [66, 68] {
        d.fill(25, y, 182, 1, true)
    }
    d.sprite(
        46,
        81,
        &[
            0xfff0, 0x8018, 0x8014, 0x801e, 0x8002, 0x8882, 0x8882, 0x8082, 0x8182, 0x8002, 0x9222,
            0x8c42, 0x8782, 0x8002, 0xfffe,
        ],
    );
    d.sprite(
        105,
        82,
        &[
            0x7ffc, 0xfffe, 0xc006, 0xd006, 0xd006, 0xc006, 0xfffe, 0x8002, 0xbffa, 0xa00a, 0xafea,
            0xa00a, 0xafea, 0xa00a, 0xfffe,
        ],
    );
    d.sprite(
        165,
        83,
        &[
            0x7c00, 0x8200, 0xffff, 0x8001, 0x8001, 0x8001, 0x8001, 0x8001, 0x8001, 0x8001, 0x8001,
            0x8001, 0xffff,
        ],
    );
    d.label(33, 104, "System", 1);
    d.label(92, 104, "Paint 1.4", 1);
    d.label(159, 104, "Fonts", 1);
    d.clock(now);
    d.window(35, 153, 220, 110, "Write");
    for i in 0..26 {
        d.fill(
            42 + i * 8,
            182 - if i % 4 == 0 { 7 } else { 3 },
            1,
            if i % 4 == 0 { 8 } else { 4 },
            true,
        )
    }
    for x in (42..250).step_by(2) {
        d.dot(x, 183, true)
    }
    d.sprite(42, 184, &[0x1000, 0x3800, 0x7c00, 0xfe00, 0x3800]);
    d.fill(36, 192, 218, 1, true);
    let mut x = 50;
    for (n, c) in "Hello, world!".chars().enumerate() {
        let end = d.label(x, 205, &c.to_string(), 2);
        for col in x..end {
            for y in 204..221 {
                d.0.rg[2 * (420 * y + col as usize) + 1] = (n + 1) as u8;
            }
        }
        x = end;
    }
    for y in 204..221 {
        d.0.rg[2 * (420 * y + x as usize) + 1] = 14;
    }
    d.label(50, 232, &now.format("%A, %d %B %Y").to_string(), 1);
    d.window(270, 168, 122, 93, "Paint");
    for i in 0..4 {
        d.frame(277, 189 + i * 16, 17, 17);
        for j in 0..13 {
            for k in 0..13 {
                if (j + k) % (i + 1) == 0 {
                    d.dot(279 + k, 191 + i * 16 + j, true)
                }
            }
        }
    }
    for i in 0..360 {
        let t = i as f32 * TAU / 360.;
        let x = 342. + 32. * t.sin().powi(3);
        let y = 216.
            - 2. * (13. * t.cos() - 5. * (2. * t).cos() - 2. * (3. * t).cos() - (4. * t).cos());
        for row in y as usize..y as usize + 2 {
            for col in x as usize..x as usize + 2 {
                let idx = 2 * (420 * row + col);
                if d.0.rg[idx] == 0 {
                    d.0.rg[idx] = 255;
                    d.0.rg[idx + 1] = 16 + (i * 239 / 360) as u8;
                }
            }
        }
    }
    // A strip of desk accessories below the windows also borders the menu
    // above when the camera travels past the top of the desktop.
    d.fill(0, 280, 420, 1, true);
    d.fill(0, 325, 420, 1, true);
    for col in 0..15 {
        for row in 0..2 {
            let x = 6 + 28 * col + row * 6;
            let y = 284 + 21 * row;
            match (col + row * 3) % 6 {
                0 => d.sprite(
                    x,
                    y,
                    &[
                        0x0ff0, 0x1818, 0x300c, 0x6006, 0x4422, 0xc423, 0x8001, 0x8001, 0x8001,
                        0x8811, 0xc423, 0x63c6, 0x6006, 0x300c, 0x1818, 0xff0,
                    ],
                ),
                1 => d.sprite(
                    x,
                    y,
                    &[
                        0, 0, 0xffff, 0xc003, 0xa005, 0x9009, 0x8811, 0x8421, 0x8241, 0x8181,
                        0x8001, 0x8001, 0x8001, 0xffff,
                    ],
                ),
                2 => d.sprite(
                    x,
                    y,
                    &[
                        0x001e, 0x01fe, 0x0ffe, 0x0f02, 0x0802, 0x0802, 0x0802, 0x0802, 0x080e,
                        0x083e, 0x083e, 0x381c, 0xf800, 0xf800, 0x7000,
                    ],
                ),
                3 => {
                    d.frame(x, y, 16, 16);
                    d.fill(x + 1, y + 1, 14, 4, true);
                    d.label(x + 6, y + 7, "?", 1);
                }
                4 => d.sprite(
                    x,
                    y,
                    &[
                        0x0180, 0x03c0, 0x03c0, 0x07e0, 0xffff, 0x7ffe, 0x3ffc, 0x1ff8, 0x1ff8,
                        0x3ffc, 0x3e7c, 0x781e, 0x6006,
                    ],
                ),
                _ => d.sprite(
                    x,
                    y,
                    &[
                        0x3ffc, 0x2004, 0x2004, 0x2004, 0xffff, 0x8001, 0x800d, 0x8001, 0xbffd,
                        0xa005, 0xffff, 0x2004, 0x2ff4, 0x2004, 0x3ffc,
                    ],
                ),
            }
        }
    }
    d.scenes(now);
    d.0
}

// Small proportional bitmap alphabet, rows packed left to right.
fn glyph(c: char) -> [u8; 7] {
    match c {
        '0' => [14, 17, 19, 21, 25, 17, 14],
        '1' => [4, 12, 4, 4, 4, 4, 31],
        '2' => [14, 17, 1, 2, 4, 8, 31],
        '3' => [30, 1, 1, 14, 1, 1, 30],
        '4' => [2, 6, 10, 18, 31, 2, 2],
        '5' => [31, 16, 16, 30, 1, 1, 30],
        '6' => [14, 16, 16, 30, 17, 17, 14],
        '7' => [31, 1, 2, 4, 8, 8, 8],
        '8' => [14, 17, 17, 14, 17, 17, 14],
        '9' => [14, 17, 17, 15, 1, 1, 14],
        'A' => [14, 17, 17, 31, 17, 17, 17],
        'B' => [30, 17, 17, 30, 17, 17, 30],
        'C' => [15, 16, 16, 16, 16, 16, 15],
        'D' => [30, 17, 17, 17, 17, 17, 30],
        'E' => [31, 16, 16, 30, 16, 16, 31],
        'F' => [31, 16, 16, 30, 16, 16, 16],
        'H' => [17, 17, 17, 31, 17, 17, 17],
        'J' => [7, 2, 2, 2, 2, 18, 12],
        'K' => [17, 18, 20, 24, 20, 18, 17],
        'M' => [17, 27, 21, 21, 17, 17, 17],
        'N' => [17, 25, 25, 21, 19, 19, 17],
        'O' => [14, 17, 17, 17, 17, 17, 14],
        'P' => [30, 17, 17, 30, 16, 16, 16],
        'S' => [15, 16, 16, 14, 1, 1, 30],
        'T' => [31, 4, 4, 4, 4, 4, 4],
        'V' => [17, 17, 17, 17, 17, 10, 4],
        'W' => [17, 17, 17, 21, 21, 21, 10],
        'a' => [0, 0, 14, 1, 15, 17, 15],
        'b' => [16, 16, 30, 17, 17, 17, 30],
        'c' => [0, 0, 14, 16, 16, 16, 14],
        'd' => [1, 1, 15, 17, 17, 17, 15],
        'e' => [0, 0, 14, 17, 31, 16, 14],
        'f' => [6, 8, 28, 8, 8, 8, 8],
        'g' => [0, 0, 15, 17, 15, 1, 14],
        'h' => [16, 16, 30, 17, 17, 17, 17],
        'i' => [16, 0, 16, 16, 16, 16, 16],
        'j' => [4, 0, 4, 4, 4, 20, 8],
        'k' => [16, 16, 18, 20, 24, 20, 18],
        'l' => [16; 7],
        'm' => [0, 0, 26, 21, 21, 21, 21],
        'n' => [0, 0, 30, 17, 17, 17, 17],
        'o' => [0, 0, 14, 17, 17, 17, 14],
        'p' => [0, 0, 30, 17, 30, 16, 16],
        'r' => [0, 0, 22, 24, 16, 16, 16],
        's' => [0, 0, 15, 16, 14, 1, 30],
        't' => [8, 8, 28, 8, 8, 8, 6],
        'u' => [0, 0, 17, 17, 17, 17, 15],
        'v' => [0, 0, 17, 17, 17, 10, 4],
        'w' => [0, 0, 17, 17, 21, 21, 10],
        'y' => [0, 0, 17, 17, 15, 1, 14],
        ':' => [0, 24, 24, 0, 24, 24, 0],
        '.' => [0, 0, 0, 0, 0, 24, 24],
        ',' => [0, 0, 0, 0, 8, 8, 16],
        '?' => [14, 17, 1, 2, 4, 0, 4],
        'I' => [28, 8, 8, 8, 8, 8, 28],
        'R' => [30, 17, 17, 30, 20, 18, 17],
        'U' => [17, 17, 17, 17, 17, 17, 14],
        'Y' => [17, 17, 10, 4, 4, 4, 4],
        'q' => [0, 0, 15, 17, 15, 1, 1],
        'x' => [0, 0, 17, 10, 4, 10, 17],
        'z' => [0, 0, 31, 2, 4, 8, 31],
        '/' => [1, 1, 2, 4, 8, 16, 16],
        '+' => [0, 4, 4, 31, 4, 4, 0],
        '=' => [0, 0, 31, 0, 31, 0, 0],
        '-' => [0, 0, 0, 31, 0, 0, 0],
        '*' => [0, 21, 14, 31, 14, 21, 0],
        '\'' => [8, 8, 16, 0, 0, 0, 0],
        '!' => [16, 16, 16, 16, 16, 0, 16],
        _ => [0; 7],
    }
}

// The incoming camera starts moving during the last second of the old shot.
// Each track is (centre x, centre y, field width factor, dx, dy, zoom).
pub const SHOT: f32 = 12.;
const TRACKS: &[[f32; 6]] = &[
    [309., 118., 65., 32., 15., -14.],    // Live clock
    [110., 90., 76., 105., -14., 14.],    // Finder
    [373., 730., 67., -12., 94., -12.],   // System disk and trash
    [88., 378., 76., 65., 16., 12.],      // Time and volume
    [104., 442., 68., 75., -9., -9.],     // Double click speed and pattern
    [244., 405., 79., -8., 63., 19.],     // Calculator
    [360., 396., 84., 15., 42., -12.],    // Puzzle
    [102., 521., 104., 38., -5., -12.],   // Welcome
    [243., 568., 64., 4., 80., -14.],     // Keyboard, Map and Mouse
    [343., 550., 72., 34., 29., 8.],      // Blinking rate
    [348., 610., 57., 68., -7., -9.],     // Volume
    [105., 594., 94., 50., 19., 14.],     // Save changes
    [40., 727., 64., -6., 93., -12.],     // MacPaint tools
    [165., 790., 56., 110., -13., 7.],    // Patterns
    [18., 7., 35., 54., 5., 8.],          // Apple
    [201., 714., 118., 44., 11., -12.],   // Handwritten hello
    [85., 891., 98., 29., 39., 13.],      // Ruler and text
    [205., 865., 68., 9., 41., -10.],     // Style
    [278., 867., 57., -7., 35., 10.],     // Point size
    [367., 887., 77., 8., 55., -8.],      // Desk accessories
    [309., 82., 88., -48., 32., 16.],     // Alarm clock
    [337., 216., 84., -59., 12., -12.],   // Paint
    [123., 207., 92., 83., 18., -18.],    // Typing
    [217., 1038., 92., 113., -19., -18.], // Icon collage
];

pub const LOOP_SECONDS: f32 = SHOT * TRACKS.len() as f32;

pub fn camera(t: f32) -> [[f32; 4]; 2] {
    let index = (t / SHOT) as usize;
    let phase = t % SHOT;
    std::array::from_fn(|i| {
        let [x, y, z, dx, dy, dz] = TRACKS[(index + i) % TRACKS.len()];
        let age = phase - i as f32 * SHOT;
        let p = (age + 1.) / (SHOT + 1.) - 0.5;
        [
            x + dx * p,
            y + dy * p,
            z + dz * (p * std::f32::consts::PI).sin() * 0.5,
            age,
        ]
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn midnight_updates_hands_digits_and_calendar() {
        let before = chrono::NaiveDate::from_ymd_opt(2026, 12, 31)
            .unwrap()
            .and_hms_opt(23, 59, 59)
            .unwrap();
        let a = render(before);
        let b = render(before + chrono::Duration::seconds(1));
        for (start, end) in [(56, 109), (114, 128), (136, 143)] {
            assert!((start..end).any(|y| {
                let region = 2 * (420 * y + 232)..2 * (420 * y + 386);
                a.rg[region.clone()] != b.rg[region]
            }));
        }
    }
    #[test]
    fn seconds_update_control_panel_without_changing_alarm_clock() {
        let start = chrono::NaiveDate::from_ymd_opt(2026, 1, 1)
            .unwrap()
            .and_hms_opt(12, 0, 0)
            .unwrap();
        let a = render(start);
        let b = render(start + chrono::Duration::seconds(1));
        assert_eq!(a.rg[..420 * 328 * 2], b.rg[..420 * 328 * 2]);
        assert!((364..378).any(|y| {
            let row = 2 * (420 * y + 18)..2 * (420 * y + 110);
            a.rg[row.clone()] != b.rg[row]
        }));
    }

    #[test]
    fn alphabet_covers_calendar() {
        for n in 0..366 {
            let day = chrono::NaiveDate::from_yo_opt(2024, n + 1).unwrap();
            for c in day.format("%A%B").to_string().chars() {
                assert_ne!(glyph(c), [0; 7], "{c}");
            }
        }
    }
    #[test]
    fn incoming_shot_matches_next_camera_at_cut() {
        for shot in 1..=TRACKS.len() {
            let t = shot as f32 * SHOT;
            let incoming = camera(t - 0.001)[1];
            let next = camera(t)[0];
            for i in 0..4 {
                assert!((incoming[i] - next[i]).abs() < 0.01);
            }
        }
    }

    #[test]
    fn camera_loops() {
        let period = SHOT * TRACKS.len() as f32;
        for i in 0..period as usize {
            let t = i as f32;
            assert_eq!(camera(t), camera(t + period));
            assert!(camera(t).iter().all(|c| c[2] > 0.));
        }
    }
}
