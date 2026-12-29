//! Additional windows on the scrolling desktop. All icons are drawn on the
//! same one-bit grid, so zoom and the projected shadows work across windows.
use super::{Desktop, NaiveDateTime, TAU, Timelike};

const MAC: &[u16] = &[
    0xfffe, 0x8002, 0xbffa, 0xa00a, 0xa44a, 0xa44a, 0xa00a, 0xa92a, 0xa60a, 0xa00a, 0xbffa, 0x8002,
    0x80f2, 0x8002, 0xfffe, 0x7ffc,
];
const DISK: &[u16] = &[
    0x7ffe, 0xc006, 0xc806, 0xc806, 0xc006, 0xfffe, 0x8002, 0xbffa, 0xa00a, 0xa38a, 0xa44a, 0xa08a,
    0xa10a, 0xa00a, 0xa10a, 0xfffe,
];
const BIN: &[u16] = &[
    0x07c0, 0x0440, 0xfffe, 0x8002, 0xfffe, 0x4004, 0x5554, 0x5554, 0x5554, 0x5554, 0x5554, 0x5554,
    0x5554, 0x4004, 0x7ffc,
];
const MOUSE: &[u16] = &[
    0x100, 0x200, 0x200, 0x1fc0, 0x2020, 0x2fa0, 0x2fa0, 0x2020, 0x2020, 0x2020, 0x2020, 0x2020,
    0x2020, 0x1040, 0xf80,
];
const PEN: &[u16] = &[
    0x000e, 0x0013, 0x0025, 0x004a, 0x0094, 0x0128, 0x0250, 0x04a0, 0x0940, 0x1280, 0x2500, 0x4a00,
    0x5400, 0x6800, 0xf000,
];
const HAND: &[u16] = &[
    0x00c0, 0x0720, 0x0938, 0x0924, 0x0926, 0x0925, 0x6925, 0x9805, 0x8801, 0x8001, 0x4001, 0x3002,
    0x0804, 0x0408, 0x0408, 0x07f8,
];
const BRUSH: &[u16] = &[
    0x180, 0x240, 0x240, 0x240, 0x240, 0x240, 0xff0, 0x1008, 0x1ff8, 0x1008, 0x1558, 0x1558,
    0x1558, 0x1ff8,
];
const PHONE: &[u16] = &[
    0x3ffc, 0x7ffe, 0xe007, 0xe427, 0x2420, 0x1ff8, 0x3ffc, 0x3c3c, 0x799e, 0x7a5e, 0xf99f, 0xfc3f,
    0xffff,
];
const GLASSES: &[u16] = &[
    0x0000, 0x0c30, 0x1008, 0x2004, 0x4002, 0x8001, 0xb81d, 0xc423, 0x83c1, 0x8241, 0x8241, 0x4422,
    0x381c,
];
const HEART: &[u16] = &[
    0, 0x3c3c, 0x7e7e, 0xffff, 0xffff, 0xffff, 0xffff, 0x7ffe, 0x3ffc, 0x1ff8, 0xff0, 0x7e0, 0x3c0,
    0x180,
];
const WATCH: &[u16] = &[
    0x7e0, 0x7e0, 0x1ff8, 0x2004, 0x4182, 0x4182, 0x4182, 0x41e2, 0x4002, 0x4002, 0x2004, 0x1ff8,
    0x7e0, 0x7e0,
];
const ICONS: &[&[u16]] = &[
    MAC, DISK, HEART, MOUSE, BIN, GLASSES, PHONE, PEN, HAND, BRUSH, WATCH,
];

impl Desktop {
    pub(super) fn scenes(&mut self, now: NaiveDateTime) {
        for y in 328..1110 {
            for x in (y % 2..420).step_by(2) {
                self.dot(x, y, true)
            }
        }
        self.accessories(now);
        self.settings();
        self.paint();
        self.menus();
        self.gallery();
    }
    fn invert(&mut self, x: i32, y: i32, w: i32, h: i32) {
        for j in y..y + h {
            for i in x..x + w {
                self.0.rg[2 * (j * self.0.w as i32 + i) as usize] ^= 255;
            }
        }
    }
    fn button(&mut self, x: i32, y: i32, w: i32, name: &str) {
        self.frame(x, y, w, 14);
        self.label(x + 5, y + 4, name, 1);
    }
    fn accessories(&mut self, now: NaiveDateTime) {
        self.window(8, 340, 172, 137, "Control Panel");
        self.frame(13, 359, 97, 23);
        self.label(18, 364, &now.format("%H:%M:%S").to_string(), 2);
        self.frame(112, 359, 63, 23);
        self.label(118, 367, &now.format("%m/%d/%y").to_string(), 1);
        self.label(16, 389, "Volume", 1);
        for n in 0..8 {
            self.button(54 + n * 15, 385, 15, &n.to_string());
        }
        self.invert(54 + 15 * (now.second() % 8) as i32, 385, 15, 14);
        self.label(18, 408, "Double Click Time", 1);
        self.label(18, 428, "Slow", 1);
        self.label(148, 428, "Fast", 1);
        for x in [57, 80, 103, 126] {
            self.frame(x, 427, 9, 9);
        }
        self.fill(82, 429, 5, 5, true);
        self.label(18, 453, "Desktop Pattern", 1);
        for y in 444..470 {
            for x in 116..170 {
                self.dot(x, y, (x + y) % 3 == 0)
            }
        }
        self.frame(128, 449, 30, 16);
        self.label(132, 454, "Text", 1);
        self.window(191, 340, 105, 137, "Calculator");
        self.frame(196, 359, 95, 20);
        let step = now.second() % 4;
        let display = ["12", "12 +", "7", "19"][step as usize];
        self.label(285 - display.len() as i32 * 12, 362, display, 2);
        for (i, key) in "C=/*789-456+123=0.".chars().enumerate() {
            let (x, y) = (199 + 23 * (i as i32 % 4), 383 + 18 * (i as i32 / 4));
            self.button(x, y, 20, &key.to_string());
            if [13, 11, 4, 15][step as usize] == i {
                self.invert(x, y, 20, 14)
            }
        }
        self.window(307, 340, 105, 117, "Puzzle");
        self.invert(308, 341, 103, 13);
        let mut tiles = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0];
        let mut hole = 15;
        for &idx in [14, 10, 9, 13, 14, 10, 9, 13, 14, 10, 9, 13, 14, 15]
            .iter()
            .take((now.second() % 15) as usize)
        {
            tiles.swap(hole, idx);
            hole = idx;
        }
        for (i, n) in tiles.iter().enumerate() {
            let (x, y) = (312 + 24 * (i as i32 % 4), 357 + 24 * (i as i32 / 4));
            if *n == 0 {
                for j in 0..12 {
                    for k in 0..12 {
                        self.dot(x + 2 * k, y + 2 * j, true)
                    }
                }
            } else {
                self.frame(x, y, 24, 24);
                self.label(x + if *n < 10 { 9 } else { 6 }, y + 8, &n.to_string(), 1);
            }
        }
        self.sprite(319, 462, DISK);
        self.label(340, 467, "Startup", 1);
    }

    fn settings(&mut self) {
        self.frame(9, 496, 192, 50);
        self.frame(11, 498, 188, 46);
        self.sprite(21, 513, MAC);
        self.label(49, 517, "Welcome to Macintosh.", 1);
        self.frame(9, 559, 192, 69);
        self.frame(11, 561, 188, 65);
        self.sprite(19, 571, DISK);
        self.label(42, 571, "Save changes before", 1);
        self.label(42, 583, "quitting?", 1);
        for (x, w, t) in [(25, 37, "Yes"), (78, 35, "No"), (127, 53, "Cancel")] {
            self.button(x, 601, w, t);
        }
        self.frame(23, 599, 41, 18);
        self.button(25, 601, 37, "Yes");
        self.window(211, 492, 198, 147, "Control Panel");
        self.fill(276, 508, 1, 130, true);
        self.frame(226, 516, 34, 13);
        for y in 0..3 {
            for x in 0..10 {
                self.fill(228 + x * 3, 518 + y * 3, 2, 2, true)
            }
        }
        self.label(221, 533, "Keyboard", 1);
        for j in -11..=11 {
            let width = (144. - (j * j) as f32).sqrt();
            for a in [-1., -0.5, 0., 0.5, 1.] {
                self.dot(242 + (a * width).round() as i32, 561 + j, true)
            }
            if j % 5 == 0 {
                self.fill(242 - width as i32, 561 + j, 2 * width as i32, 1, true)
            }
        }
        self.label(234, 578, "Map", 1);
        self.sprite(235, 593, MOUSE);
        self.label(229, 615, "Mouse", 1);
        self.label(294, 516, "Rate of Insertion", 1);
        self.label(299, 528, "Point Blinking", 1);
        for x in [301, 341, 381] {
            self.frame(x, 561, 9, 9);
            self.label(x + 2, 543, "I", 1);
            for j in 0..4 {
                self.dot(x - 6 + j * 2, 545 + j, true);
                self.dot(x + 14 - j * 2, 545 + j, true)
            }
        }
        self.fill(343, 563, 5, 5, true);
        self.label(296, 575, "Slow", 1);
        self.label(377, 575, "Fast", 1);
        self.label(289, 596, "Speaker Volume", 1);
        for n in 0..7 {
            self.fill(292 + n * 15, 626 - n * 2, 11, 3 + n * 2, true)
        }
        self.frame(390, 592, 9, 39);
        self.frame(387, 605, 15, 7);
    }
    fn paint(&mut self) {
        self.window(9, 654, 63, 148, "Tools");
        for (i, icon) in [HAND, PEN, BRUSH, MOUSE, DISK, GLASSES].iter().enumerate() {
            let (x, y) = (12 + 28 * (i as i32 % 2), 671 + 25 * (i as i32 / 2));
            self.frame(x, y, 29, 26);
            self.sprite(x + 7, y + 5, icon);
        }
        self.invert(13, 697, 27, 24);
        self.frame(12, 746, 29, 26);
        self.frame(40, 746, 29, 26);
        self.label(49, 752, "A", 2);
        for n in 0..15 {
            self.dot(18 + n, 753 + n / 2, true)
        }
        self.frame(12, 771, 29, 26);
        self.frame(40, 771, 29, 26);
        self.frame(17, 778, 18, 11);
        for n in 0..90 {
            let a = n as f32 * TAU / 90.;
            self.dot(
                54 + (9. * a.cos()).round() as i32,
                783 + (6. * a.sin()).round() as i32,
                true,
            )
        }
        self.window(85, 653, 240, 123, "Hello");
        // Quadratic pen strokes. Each pixel retains the first contact time.
        let mut start = (104., 738.);
        let curves = [
            (129., 730., 143., 689.),
            (127., 670., 119., 744.),
            (137., 711., 138., 735.),
            (136., 750., 162., 736.),
            (183., 716., 159., 720.),
            (138., 750., 184., 739.),
            (215., 714., 211., 689.),
            (192., 677., 183., 732.),
            (182., 752., 211., 738.),
            (245., 701., 239., 689.),
            (220., 681., 211., 730.),
            (207., 752., 242., 736.),
            (251., 705., 271., 727.),
            (278., 751., 250., 746.),
            (232., 743., 251., 721.),
            (272., 732., 292., 717.),
        ];
        for (i, &(cx, cy, bx, by)) in curves.iter().enumerate() {
            for j in 0..80 {
                let t = j as f32 / 80.;
                let eval = |a: f32, c: f32, b: f32| {
                    ((1. - t).powi(2) * a + 2. * (1. - t) * t * c + t * t * b).round() as i32
                };
                let x = eval(start.0, cx, bx);
                let y = eval(start.1, cy, by);
                for dy in -2..=2 {
                    for dx in -2..=2 {
                        if dx * dx + dy * dy > 5 {
                            continue;
                        }
                        let k = 2 * ((y + dy) * 420 + x + dx) as usize;
                        if self.0.rg[k] == 0 {
                            self.0.rg[k] = 255;
                            self.0.rg[k + 1] = 16 + (14 * i + j * 14 / 80) as u8;
                        }
                    }
                }
            }
            start = (bx, by);
        }
        self.fill(288, 745, 5, 5, true);
        for y in 745..750 {
            for x in 288..293 {
                self.0.rg[2 * (420 * y + x) + 1] = 251;
            }
        }
        for n in 0..12 {
            self.frame(86 + 20 * n, 783, 21, 17);
            for j in 0..15 {
                for i in 0..19 {
                    if (i * (1 + n / 4) + j) % (2 + n % 4) == 0 {
                        self.dot(87 + 20 * n + i, 784 + j, true)
                    }
                }
            }
        }
        for (i, (icon, name)) in [(MAC, "System"), (DISK, "Disk"), (BIN, "Trash")]
            .iter()
            .enumerate()
        {
            let y = 657 + i as i32 * 52;
            self.fill(348, y, 51, 39, false);
            self.sprite(366, y + 4, icon);
            self.label(358, y + 25, name, 1);
        }
    }

    fn menu(&mut self, x: i32, y: i32, w: i32, items: &[&str]) {
        let h = items.len() as i32 * 14 + 4;
        self.fill(x + 2, y + 2, w, h, true);
        self.frame(x, y, w, h);
        for (i, item) in items.iter().enumerate() {
            self.label(x + 6, y + 5 + i as i32 * 14, item, 1);
        }
    }

    fn menus(&mut self) {
        self.fill(0, 814, 420, 17, false);
        self.label(
            11,
            819,
            "File   Edit   Search   Format   Font   Style   Size",
            1,
        );
        self.fill(0, 831, 420, 1, true);
        self.window(6, 839, 163, 123, "The Crazy Ones");
        for i in 0..38 {
            let x = 13 + 4 * i;
            let h = if i % 10 == 0 {
                10
            } else if i % 5 == 0 {
                6
            } else {
                2
            };
            self.fill(x, 874 - h, 1, h, true);
            if i % 10 == 0 {
                self.label(x + 3, 859, &(i / 10 + 1).to_string(), 1);
            }
        }
        self.fill(7, 877, 161, 1, true);
        for (i, line) in [
            "Here's to the crazy ones.",
            "The misfits. The rebels.",
            "The troublemakers.",
            "The round pegs...",
        ]
        .iter()
        .enumerate()
        {
            let y = 887 + 15 * i as i32;
            let mut x = 15;
            for (j, c) in line.chars().enumerate() {
                let end = self.label(x, y, &c.to_string(), 1);
                for yy in y..y + 7 {
                    for xx in x..end {
                        self.0.rg[2 * (yy * 420 + xx) as usize + 1] = (16 + i * 60 + j * 2) as u8;
                    }
                }
                x = end;
            }
        }
        self.menu(
            172,
            832,
            68,
            &[
                "Plain Text",
                "Bold",
                "Italic",
                "Underline",
                "Outline",
                "Shadow",
            ],
        );
        // Render the styles in the menu itself.
        self.fill(178, 884, 49, 1, true);
        for j in 0..7 {
            let at = |y: usize| 2 * ((y + j) * 420 + 178);
            for x in (0..22).rev() {
                let k = at(851) + 2 * x;
                self.0.rg[k + 2] |= self.0.rg[k];
            }
            let k = at(865);
            let shift = 2 * ((7 - j) / 2);
            self.0.rg.copy_within(k..k + 54, k + shift);
            self.0.rg[k..k + shift].fill(0);
        }
        self.menu(
            244,
            832,
            68,
            &["9 Point", "12 Point", "14 Point", "18 Point", "24 Point"],
        );
        self.menu(
            317,
            832,
            98,
            &[
                "About Finder",
                "Alarm Clock",
                "Calculator",
                "Control Panel",
                "Key Caps",
                "Note Pad",
                "Puzzle",
                "Scrapbook",
            ],
        );
        self.sprite(326, 816, MAC);
        self.label(349, 819, "Apple", 1);
    }
    fn gallery(&mut self) {
        self.fill(0, 974, 420, 136, false);
        for row in 0..5 {
            for col in 0..15 {
                let n = (col * 7 + row * 4 + col * row % 5) % ICONS.len();
                let x = (col * 28 + 6 + row % 2 * 6) as i32;
                let y = 982 + row as i32 * 26;
                self.sprite(x, y, ICONS[n]);
            }
        }
        self.frame(154, 1019, 115, 38);
        self.label(165, 1031, "Macintosh", 2);
    }
}
