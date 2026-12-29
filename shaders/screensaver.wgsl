// All modes in one module. Output is premultiplied alpha, blended additively over
// the black backdrop. Pixel coordinates: origin top-left, y down.

struct U {
    res: vec2f,
    time: f32,
    fade: f32,          // content opacity (mode fade in/out)
    text_rect: vec4f,   // clock quad (x,y,w,h) or Macintosh camera (x,y,field,age)
    next_camera: vec4f,
    dark_macintosh: f32,
};
@group(0) @binding(0) var<uniform> u: U;
@group(0) @binding(1) var tex: texture_2d<f32>;
@group(0) @binding(2) var samp: sampler;

struct VOut {
    @builtin(position) pos: vec4f,
    @location(0) uv: vec2f,
    @location(1) col: vec4f,
};

fn hash(n: f32) -> f32 { return fract(sin(n) * 43758.5453); }
fn hash2(p: vec2f) -> f32 { return fract(sin(dot(p, vec2f(127.1, 311.7))) * 43758.5453); }

fn hsl(h: f32, s: f32, l: f32) -> vec3f {
    let k = (vec3f(0.0, 8.0, 4.0) + fract(h) * 12.0) % 12.0;
    let a = s * min(l, 1.0 - l);
    return l - a * clamp(min(k - 3.0, 9.0 - k), vec3f(-1.0), vec3f(1.0));
}

fn ndc(p: vec2f) -> vec4f { return vec4f(p.x / u.res.x * 2.0 - 1.0, 1.0 - p.y / u.res.y * 2.0, 0.0, 1.0); }
fn out(c: vec3f, a: f32) -> vec4f { let k = clamp(a, 0.0, 1.0) * u.fade; return vec4f(c * k, k); }
// tiny noise against banding in dark gradients
fn dither(p: vec2f) -> f32 { return (hash2(p) - 0.5) / 255.0; }

// ---------- full-screen triangle ----------
@vertex fn vs_full(@builtin(vertex_index) i: u32) -> VOut {
    let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    var o: VOut;
    o.pos = vec4f(p * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

// ---------- anti-aliased strips (lines, star streaks) ----------
// Builds one strip vertex `v` of a line through points a->b with half-width w px.
// uv.x = signed distance from the centre line, uv.y = half-width.
fn strip_vertex(p: vec2f, dir: vec2f, side: f32, w: f32, col: vec4f) -> VOut {
    let n = vec2f(-dir.y, dir.x);
    var o: VOut;
    o.pos = ndc(p + n * side * (w + 1.0));
    o.uv = vec2f(side * (w + 1.0), w);
    o.col = col;
    return o;
}

@fragment fn fs_line(i: VOut) -> @location(0) vec4f {
    let cover = 1.0 - smoothstep(i.uv.y - 0.5, i.uv.y + 0.75, abs(i.uv.x));
    return out(i.col.rgb, i.col.a * cover);
}

// ---------- Topo: animated contour lines of 3D gradient noise ----------
fn grad3(p: vec3f) -> vec3f {
    let h = vec3f(dot(p, vec3f(127.1, 311.7, 74.7)), dot(p, vec3f(269.5, 183.3, 246.1)), dot(p, vec3f(113.5, 271.9, 124.6)));
    return fract(sin(h) * 43758.5453) * 2.0 - 1.0;
}
fn gnoise(p: vec3f) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let c000 = dot(grad3(i + vec3f(0., 0., 0.)), f - vec3f(0., 0., 0.));
    let c100 = dot(grad3(i + vec3f(1., 0., 0.)), f - vec3f(1., 0., 0.));
    let c010 = dot(grad3(i + vec3f(0., 1., 0.)), f - vec3f(0., 1., 0.));
    let c110 = dot(grad3(i + vec3f(1., 1., 0.)), f - vec3f(1., 1., 0.));
    let c001 = dot(grad3(i + vec3f(0., 0., 1.)), f - vec3f(0., 0., 1.));
    let c101 = dot(grad3(i + vec3f(1., 0., 1.)), f - vec3f(1., 0., 1.));
    let c011 = dot(grad3(i + vec3f(0., 1., 1.)), f - vec3f(0., 1., 1.));
    let c111 = dot(grad3(i + vec3f(1., 1., 1.)), f - vec3f(1., 1., 1.));
    return mix(mix(mix(c000, c100, s.x), mix(c010, c110, s.x), s.y),
               mix(mix(c001, c101, s.x), mix(c011, c111, s.x), s.y), s.z);
}

@fragment fn fs_topo(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let p = fc.xy / u.res.y;
    let t = u.time * 0.02;
    let q = vec3f(p * 1.3 + vec2f(t * 0.7, t * 0.4), t);
    let hgt = gnoise(q) + 0.5 * gnoise(q * 2.1 + 3.7) + 0.2 * gnoise(q * 4.3 + 7.1);
    let n = hgt * 9.0;                              // contour levels
    let d = abs(fract(n - 0.5) - 0.5) / fwidth(n);  // px to the nearest contour
    let major = f32(i32(floor(n + 0.5)) % 4 == 0);   // every 4th line is thicker
    let w = mix(0.6, 1.7, major);
    let line = 1.0 - smoothstep(w - 0.5, w + 0.8, d);
    return out(vec3f(mix(0.7, 0.92, major)), line);
}

// ---------- Starfield: radial warp streaks ----------
@vertex fn vs_star(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> VOut {
    let fi = f32(i) + 1.0;
    let dir = vec2f(hash(fi * 1.31) * 2.0 - 1.0, hash(fi * 7.17) * 2.0 - 1.0);
    let speed = 0.18 + 0.05 * sin(u.time * 0.2);
    let z = max(1.0 - fract(hash(fi * 3.7) + u.time * speed * 0.5), 0.02);
    let zt = min(z + 0.025, 1.0);
    let c = u.res * 0.5;
    let k = u.res.x * 0.25;
    let head = c + dir / z * k;
    let tail = c + dir / zt * k;
    let b = 1.0 - z;
    let w = 0.35 + b * 1.25;
    let ax = head - tail;
    let dn = ax / max(length(ax), 0.001);
    let along = f32(v >> 1u);
    let side = f32(v & 1u) * 2.0 - 1.0;
    let p = mix(tail - dn * w, head + dn * w, along);
    let hue = (200.0 + 40.0 * sin(u.time * 0.05)) / 360.0;
    return strip_vertex(p, dn, side, w, vec4f(hsl(hue, 0.5, 0.7 + b * 0.25), min(1.0, 0.25 + b * 1.2)));
}

// ---------- Aurora: drifting soft glows ----------
@fragment fn fs_aurora(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let t = u.time;
    let r = min(u.res.x, u.res.y) * 0.55;
    var c = vec3f(0.0);
    for (var k = 0; k < 5; k++) {
        let fk = f32(k);
        let fx = 0.03 + 0.012 * fk + 0.017 * f32(k % 2);
        let fy = 0.06 - 0.008 * fk;
        let ph = fk * 1.4;
        let ctr = u.res * vec2f(0.5 + 0.4 * sin(t * fx * 3.0 + ph), 0.5 + 0.35 * sin(t * fy * 3.0 + ph * 1.3));
        let a = 0.3 + 0.12 * sin(t * 0.3 + ph);
        let fall = max(1.0 - length(fc.xy - ctr) / r, 0.0);
        c += hsl((120.0 + fk * 50.0 + t * 4.0) / 360.0, 0.85, 0.5) * a * fall;
    }
    return out(max(c + dither(fc.xy), vec3f(0.0)), 1.0);
}

// ---------- Lissajous: morphing curve with echo trail ----------
const LSEG: f32 = 600.0;
fn liss(s: f32, tt: f32) -> vec2f {
    let a = 3.0 + sin(tt * 0.021) * 2.0;
    let b = 2.0 + cos(tt * 0.017) * 2.0;
    let c = u.res * 0.5 + vec2f(sin(tt * 0.05) * u.res.x * 0.15, cos(tt * 0.04) * u.res.y * 0.12);
    let r = min(u.res.x, u.res.y) * 0.38;
    return c + r * vec2f(sin(a * s + tt * 0.4), sin(b * s));
}
@vertex fn vs_liss(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> VOut {
    let k = (f32(i) + 1.0) / 6.0;            // 6 echoes, newest brightest
    let tt = u.time - (1.0 - k) * 0.5;
    let s = f32(v >> 1u) / LSEG * 6.2831853;
    let p = liss(s, tt);
    let d = liss(s + 0.002, tt) - liss(s - 0.002, tt);
    let side = f32(v & 1u) * 2.0 - 1.0;
    return strip_vertex(p, d / max(length(d), 1e-4), side, 0.8 + k * 1.6, vec4f(hsl(tt * 8.0 / 360.0, 0.75, 0.62), k * k));
}

// ---------- Waves: layered sine ribbons ----------
const WSEG: f32 = 256.0;
fn wave_y(x: f32, i: f32, k: f32) -> f32 {
    let t = u.time;
    let h = u.res.y;
    let xh = x * 0.5;
    return h * (0.5 + 0.2 * sin(t * 0.03)) + (k - 0.5) * h * 0.35
        + sin(xh * 0.006 + t * 0.6 + i * 0.5) * h * 0.08
        + sin(xh * 0.013 - t * 0.4 + i) * h * 0.04;
}
@vertex fn vs_wave(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> VOut {
    let fi = f32(i);
    let k = fi / 8.0;
    let x = f32(v >> 1u) / WSEG * u.res.x;
    let p = vec2f(x, wave_y(x, fi, k));
    let d = vec2f(2.0, wave_y(x + 1.0, fi, k) - wave_y(x - 1.0, fi, k));
    let side = f32(v & 1u) * 2.0 - 1.0;
    let sk = sin(3.14159265 * k);
    let col = vec4f(hsl((190.0 + k * 120.0 + u.time * 5.0) / 360.0, 0.65, 0.58), 0.3 + 0.5 * sk);
    return strip_vertex(p, normalize(d), side, 1.0 + 1.5 * sk, col);
}

// ---------- Clock: floating dots + moving text texture ----------
@vertex fn vs_dot(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> VOut {
    let fi = f32(i) + 1.0;
    let vel = (vec2f(hash(fi * 5.3), hash(fi * 9.1)) - 0.5) * 24.0;  // px/s
    let pos = fract(vec2f(hash(fi * 1.1), hash(fi * 2.3)) + vel * u.time / u.res) * u.res;
    let r = 1.2 + hash(fi * 4.7) * 3.6;
    let h = hash(fi * 6.1);
    let corner = vec2f(f32(v & 1u), f32(v >> 1u)) * 2.0 - 1.0;
    let q = corner * (r + 1.0);
    var o: VOut;
    o.pos = ndc(pos + q);
    o.uv = vec2f(length(q), r);  // distance from centre, radius
    o.col = vec4f(hsl(h + u.time * 6.0 / 360.0, 0.7, 0.65), 0.45 + 0.35 * sin(u.time * 0.8 + h * 360.0));
    return o;
}
@fragment fn fs_dot(i: VOut) -> @location(0) vec4f {
    let cover = 1.0 - smoothstep(i.uv.y - 0.5, i.uv.y + 0.5, i.uv.x);
    return out(i.col.rgb, i.col.a * cover);
}

@vertex fn vs_text(@builtin(vertex_index) v: u32) -> VOut {
    let corner = vec2f(f32(v & 1u), f32(v >> 1u));
    var o: VOut;
    o.pos = ndc(u.text_rect.xy + corner * u.text_rect.zw);
    o.uv = corner;
    return o;
}
@fragment fn fs_text(i: VOut) -> @location(0) vec4f {
    let m = textureSample(tex, samp, i.uv).rg;
    let hue = fract(u.time * 0.01);
    let c = hsl(hue, 0.45, 0.7) * m.r + hsl(hue + 0.1, 0.3, 0.6) * m.g;
    let a = max(m.r, m.g) * 0.75;
    return vec4f(c * 0.75 * u.fade, a * u.fade);
}

// ---------- Pipes: tubes through a 3D grid (instances from pipes.rs) ----------
const PL: u32 = 8u;       // rings along one piece
const PS: u32 = 16u;      // sides around the tube
const PSTEP: f32 = 0.22;  // seconds per cell, as STEP in pipes.rs
const PR: f32 = 0.17;     // tube radius in cells

struct PipeOut {
    @builtin(position) pos: vec4f,
    @location(0) n: vec3f,
    @location(1) w: vec3f,
    @location(2) @interpolate(flat) color: u32,
};

var<private> PIPE_COLORS: array<vec3f, 8> = array<vec3f, 8>(
    vec3f(1.0, 0.42, 0.12), vec3f(0.85, 0.75, 0.15), vec3f(0.35, 0.9, 0.4), vec3f(0.9, 0.9, 0.9),
    vec3f(0.25, 0.5, 1.0), vec3f(0.95, 0.2, 0.25), vec3f(0.2, 0.85, 0.9), vec3f(0.7, 0.35, 0.95));

fn dir3(i: u32) -> vec3f {
    let s = 1.0 - 2.0 * f32(i & 1u);
    if (i < 2u) { return vec3f(s, 0.0, 0.0); }
    if (i < 4u) { return vec3f(0.0, s, 0.0); }
    return vec3f(0.0, 0.0, s);
}

// slow orbit around the grid, gently bobbing up and down
fn pipe_eye() -> vec3f {
    let a = u.time * 0.06;
    return vec3f(sin(a) * 12.5, 3.0 + 4.0 * sin(u.time * 0.037), cos(a) * 12.5);
}

fn pipe_clip(p: vec3f) -> vec4f {
    let eye = pipe_eye();
    let f = normalize(-eye);
    let r = normalize(cross(f, vec3f(0.0, 1.0, 0.0)));
    let up = cross(r, f);
    let q = p - eye;
    let v = vec3f(dot(q, r), dot(q, up), dot(q, f)); // view space, +z forward
    let fl = 1.0 / tan(0.45);                          // ~52 degree vertical field of view
    let near = 0.1;
    let far = 80.0;
    return vec4f(v.x * fl * u.res.y / u.res.x, v.y * fl, (v.z - near) * far / (far - near), v.z);
}

@vertex fn vs_pipe(@builtin(vertex_index) v: u32, @location(0) pb: vec4f, @location(1) info: vec4u) -> PipeOut {
    // 6 vertices per quad; corner pattern (0,0)(1,0)(0,1) (0,1)(1,0)(1,1)
    let quad = v / 6u;
    let k = v % 6u;
    let i = quad / PS + ((50u >> k) & 1u); // ring 0..PL
    let j = quad % PS + ((44u >> k) & 1u); // side 0..PS
    let kind = info.z;
    let len = select(1.0, 0.5, kind == 1u || kind == 2u);
    let grow = clamp((u.time - pb.w) / (PSTEP * len), 0.0, 1.0);
    let phi = f32(j) / f32(PS) * 6.2831853;
    var p: vec3f;
    var n: vec3f;
    if (kind == 3u) {
        // ball at a pipe's start or end
        let th = f32(i) / f32(PL) * 3.14159265;
        n = vec3f(sin(th) * cos(phi), cos(th), sin(th) * sin(phi));
        p = pb.xyz + n * PR * 1.4 * grow;
    } else {
        let s = f32(i) / f32(PL) * grow;
        let din = dir3(info.x);
        let dout = dir3(info.y);
        var c: vec3f;
        var t: vec3f;
        var b: vec3f;
        if (kind == 0u && info.x != info.y) {
            // quarter-torus elbow from the entry midpoint to the exit midpoint
            let a = s * 1.5707963;
            let ctr = pb.xyz + dout * 0.5;
            c = ctr - dout * 0.5 * cos(a) + din * 0.5 * sin(a);
            t = din * cos(a) + dout * sin(a);
            b = normalize(cross(din, dout));
        } else {
            let d = select(din, dout, kind == 1u);
            c = pb.xyz + d * s * len;
            t = d;
            b = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(d.y) > 0.5);
        }
        n = cross(t, b) * cos(phi) + b * sin(phi);
        p = c + n * PR;
    }
    var o: PipeOut;
    o.pos = pipe_clip(p);
    o.n = n;
    o.w = p;
    o.color = info.w;
    return o;
}

@fragment fn fs_pipe(i: PipeOut) -> @location(0) vec4f {
    let n = normalize(i.n);
    let to_eye = pipe_eye() - i.w;
    let vdir = normalize(to_eye);
    let l = normalize(vdir + vec3f(0.3, 0.9, 0.2)); // light from above, following the camera
    let h = normalize(l + vdir);
    let base = PIPE_COLORS[i.color % 8u];
    let diff = max(dot(n, l), 0.0);
    let spec = pow(max(dot(n, h), 0.0), 48.0);
    let depth = exp(-max(length(to_eye) - 9.0, 0.0) * 0.07); // farther pipes are darker
    return out((base * (0.1 + 0.9 * diff) + vec3f(0.55) * spec) * depth, 1.0);
}


// ---------- Sandbox: an original 2D pixel-art world, panning sideways through day and night ----------
const SB_ROWS: f32 = 240.0;              // virtual pixels per screen height
const SB_BLOCK: f32 = 4.0;               // virtual pixels per block
const SB_DAY: f32 = 160.0;               // seconds per full day, starting at midnight
const SB_CELL: vec2f = vec2f(12.0, 9.0); // one possible room per cell

fn sb_hash(p: vec2f) -> f32 { return fract(sin(dot(p, vec2f(127.1, 311.7))) * 43758.5453); }
fn sb_noise(p: vec2f) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(sb_hash(i), sb_hash(i + vec2f(1.0, 0.0)), s.x),
               mix(sb_hash(i + vec2f(0.0, 1.0)), sb_hash(i + vec2f(1.0, 1.0)), s.x), s.y);
}
// surface row of block column bx (blocks, y down): between 18 and 33
fn sb_surface(bx: f32) -> f32 {
    return floor(18.0 + 6.0 * sb_noise(vec2f(bx * 0.07, 0.5)) + 9.0 * sb_noise(vec2f(bx * 0.017, 3.5)));
}

struct SbRoom { pos: vec2f, kind: u32, size: f32, };
// the room of a cell: kind 0 none, 1 torch, 2 pool (water, torch on the back wall), 3 lava
fn sb_room(cell: vec2f) -> SbRoom {
    var r: SbRoom;
    r.pos = cell * SB_CELL + floor(vec2f(5.0 + sb_hash(cell) * 3.0, 4.0 + sb_hash(cell + 7.3) * 3.0));
    r.size = sb_hash(cell + 5.5);
    let h = sb_hash(cell + 3.1);
    r.kind = 0u;
    if (cell.y >= 4.0 && h < 0.7) { // rows 40+ are always below the surface
        r.kind = select(select(1u, 2u, h < 0.3), 3u, cell.y >= 6.0 && h < 0.14);
    }
    return r;
}
fn sb_torch_pos(r: SbRoom) -> vec2f { return r.pos - vec2f(0.0, select(0.0, 1.0, r.kind == 2u)); }

// what fills block b: 0 rock, 1 air, 2 water, 3 lava
fn sb_fill(b: vec2f) -> u32 {
    let r = sb_room(floor(b / SB_CELL));
    if (r.kind != 0u) {
        let rx = 2.8 + 1.8 * r.size;
        let e = (b - r.pos + vec2f(0.0, 1.4)) / vec2f(rx, 1.7 + 0.9 * r.size);
        let inside = b.y <= r.pos.y && dot(e, e) < 1.0;
        let basin = b.y == r.pos.y + 1.0 && abs(b.x - r.pos.x) < rx - 1.0;
        if (r.kind >= 2u && (basin || (inside && b.y == r.pos.y))) { return select(2u, 3u, r.kind == 3u); }
        if (inside) { return 1u; }
    }
    let depth = b.y - sb_surface(b.x);
    let n = sb_noise(b * vec2f(0.075, 0.12)) * 0.7 + sb_noise(b * 0.22 + 4.0) * 0.3;
    return select(0u, 1u, depth > 4.0 && n > 0.6 - min(depth, 30.0) * 0.004);
}

// one possible tree per 6-block cell: x, height, exists
fn sb_tree(cell: f32) -> vec3f {
    let x = cell * 6.0 + floor(sb_hash(vec2f(cell, 9.1)) * 5.0);
    return vec3f(x, 4.0 + floor(sb_hash(vec2f(cell, 4.2)) * 5.0), select(0.0, 1.0, sb_hash(vec2f(cell, 1.7)) < 0.55));
}

fn sb_sky(fc: vec2f, v: vec2f, b: vec2f, t: vec2f, px: f32, scroll: f32, day: f32, surf: f32, sun: vec3f) -> vec3f {
    let s = -cos(u.time / SB_DAY * 6.2831853);
    let dusk = clamp(1.0 - abs(s) / 0.35, 0.0, 1.0);  // dawn and dusk glow
    let low = clamp(fc.y / u.res.y * 1.6, 0.0, 1.0);   // 0 at the top, 1 near the horizon
    let night = 1.0 - day;
    var col = mix(vec3f(0.12, 0.24, 0.48), vec3f(0.3, 0.46, 0.68), low) * day + vec3f(0.35, 0.12, 0.16) * dusk * low;

    // twinkling stars, far away so they barely move
    let st = sb_hash(floor(vec2f(fc.x + scroll * 0.06, fc.y) / px));
    if (st > 0.9975) { col += vec3f(0.45 + 0.3 * sin(u.time * (1.0 + st * 3.0) + st * 90.0)) * night; }

    // a shooting star in about half of the 12 s periods, under a second long
    let k = floor(u.time / 12.0);
    let ls = u.time - k * 12.0;
    if (sb_hash(vec2f(k, 0.3)) < 0.5 && ls < 0.9) {
        let start = vec2f(100.0 + sb_hash(vec2f(k, 1.1)) * 300.0, 8.0 + sb_hash(vec2f(k, 2.2)) * 40.0);
        let dir = normalize(vec2f(-1.0, 0.45));
        let p = floor(fc / px) - (start + dir * ls * 170.0);
        let behind = -dot(p, dir);
        if (behind > -0.5 && behind < 14.0 && abs(p.x * dir.y - p.y * dir.x) < 0.75) {
            col += vec3f(0.9, 0.9, 1.0) * (1.0 - behind / 14.0) * night;
        }
    }

    // sun and moon on opposite ends of a big arc across the sky
    let a = u.time / SB_DAY * 6.2831853 - 3.14159265; // sun angle, 0 = noon
    for (var i = 0; i < 2; i++) {
        let ang = a + f32(i) * 3.14159265;
        let m = floor((fc - vec2f(0.5 + 0.55 * sin(ang), 0.8 - 0.65 * cos(ang)) * u.res) / px);
        if (length(m + 0.5) < 9.0) {
            if (i == 0) {
                col = vec3f(1.0, 0.86, 0.45);
            } else {
                col = vec3f(0.8, 0.8, 0.7) * (0.75 + 0.25 * step(0.3, sb_hash(floor(m / 3.0)))) * (0.4 + 0.6 * night);
            }
        }
    }

    // two layers of far hills (parallax)
    let h1 = 62.0 + 30.0 * sb_noise(vec2f(floor((fc.x + scroll * 0.2) / px) * 0.012, 1.0));
    if (v.y > h1) { col = mix(vec3f(0.025, 0.04, 0.09), vec3f(0.17, 0.28, 0.42), day); }
    let h2 = 80.0 + 28.0 * sb_noise(vec2f(floor((fc.x + scroll * 0.45) / px) * 0.02, 5.0));
    if (v.y > h2) { col = mix(vec3f(0.03, 0.07, 0.06), vec3f(0.16, 0.34, 0.25), day); }

    // fireflies over the grass at night
    let fcell = floor(v.x / 64.0);
    for (var j = -1; j <= 1; j++) {
        for (var n = 0; n < 2; n++) {
            let id = vec2f(fcell + f32(j), f32(n));
            let h = sb_hash(id + 0.7);
            let fx = (id.x + sb_hash(id)) * 64.0 + 6.0 * sin(u.time * 0.7 + h * 20.0);
            let fy = sb_surface(floor(fx / SB_BLOCK)) * SB_BLOCK - 5.0 - h * 14.0 + 3.0 * sin(u.time * 1.1 + h * 9.0);
            if (all(v == floor(vec2f(fx, fy)))) {
                col += vec3f(0.75, 1.0, 0.35) * (0.5 + 0.5 * sin(u.time * 2.3 + h * 40.0)) * night;
            }
        }
    }

    // trees standing on the surface
    let cell = floor(b.x / 6.0);
    for (var k2 = -1; k2 <= 1; k2++) {
        let tr = sb_tree(cell + f32(k2));
        if (tr.z < 0.5) { continue; }
        let base = sb_surface(tr.x);
        let top = base - tr.y;
        if (b.x == tr.x && b.y >= top && b.y < base && t.x >= 1.0 && t.x <= 2.0) {
            col = vec3f(0.33, 0.2, 0.11) * (0.8 + 0.2 * t.x) * (0.8 + 0.2 * day);
        }
        let d = length(v + 0.5 - vec2f((tr.x + 0.5) * SB_BLOCK, (top - 0.5) * SB_BLOCK));
        if (d < 9.5) {
            let g = sb_hash(floor(v / 2.0));
            col = mix(vec3f(0.1, 0.36, 0.13), vec3f(0.18, 0.55, 0.2), g) * (1.0 - 0.25 * step(7.5, d)) * (0.8 + 0.2 * day);
        }
    }
    // grass tufts poking above the top block
    if (b.y == surf - 1.0 && t.y == 3.0 && sb_hash(vec2f(v.x, 0.9)) > 0.55) { col = vec3f(0.24, 0.62, 0.2) * sun; }
    return col;
}

@fragment fn fs_sandbox(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let px = u.res.y / SB_ROWS;                                  // real pixels per virtual pixel
    let scroll = u.time * 30.0;                                  // smooth sideways pan, crisp pixels
    let drift = 12.0 * px * sin(u.time * 6.2831853 / 80.0);      // slow vertical drift against burn-in
    let v = floor((fc.xy + vec2f(scroll, drift)) / px);
    let b = floor(v / SB_BLOCK);
    let t = v - b * SB_BLOCK;                                    // texel inside the block, 0..3
    let surf = sb_surface(b.x);
    let day = smoothstep(-0.2, 0.3, -cos(u.time / SB_DAY * 6.2831853));
    let sun = mix(vec3f(0.6, 0.64, 0.78), vec3f(1.05, 1.0, 0.92), day); // moonlight or daylight
    if (b.y < surf) {
        return out(sb_sky(fc.xy, v, b, t, px, scroll, day, surf, sun), 1.0);
    }

    // block textures (all original): grainy dirt, cracked stone, ore nuggets with a glint
    let depth = b.y - surf;
    let speck = sb_hash(v);
    let fill = sb_fill(b);
    var mat: vec3f;
    if (depth < 3.0 + floor(sb_noise(vec2f(b.x * 0.2, 2.0)) * 3.0)) {
        mat = mix(vec3f(0.44, 0.29, 0.16), vec3f(0.34, 0.21, 0.11), step(0.62, sb_hash(floor(v / vec2f(2.0, 1.0)) + 1.7)));
        if (speck > 0.97) { mat = vec3f(0.4, 0.4, 0.42); }
        if (depth == 0.0 && t.y < 1.5) { mat = vec3f(0.24, 0.62, 0.2) * (0.9 + 0.2 * speck); }
    } else {
        mat = vec3f(0.4, 0.4, 0.44) * (0.88 + 0.12 * speck);
        if (abs(sb_noise(v * 0.35) - 0.5) < 0.035) { mat *= 0.68; }
        if (sb_noise(b * 0.3 + 11.0) > 0.8 && sb_hash(floor(v / 2.0) + 3.3) > 0.45) {
            let kind = sb_hash(floor(b / 6.0) + 2.0);
            mat = select(select(vec3f(0.9, 0.78, 0.25), vec3f(0.62, 0.66, 0.78), kind < 0.66), vec3f(0.85, 0.48, 0.25), kind < 0.33);
            mat *= 1.0 + 0.35 * step(0.85, speck);
        }
    }
    if (fill == 0u) {
        // edge where solid ground meets open space: lit top, shaded bottom
        if (t.y == 0.0 && sb_fill(b - vec2f(0.0, 1.0)) != 0u) { mat *= 1.25; }
        if (t.y == 3.0 && sb_fill(b + vec2f(0.0, 1.0)) != 0u) { mat *= 0.7; }
    } else {
        mat *= 0.3; // back wall behind open space
    }

    // light: from the sky near the surface, otherwise torches and lava
    var light = sun * exp(-depth * 0.5);
    let pos = b + (t + 0.5) / SB_BLOCK;
    let cell = floor(b / SB_CELL);
    var glow = vec3f(0.0);
    var bat = false;
    for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
            let r = sb_room(cell + vec2f(f32(dx), f32(dy)));
            if (r.kind == 0u) { continue; }
            if (r.kind == 3u) {
                let d = length(pos - (r.pos + vec2f(0.5, 1.0)));
                light += vec3f(1.0, 0.38, 0.1) * (0.9 + 0.1 * sin(u.time * 2.0 + r.pos.x)) * pow(max(1.0 - d / 10.0, 0.0), 1.5) * 1.4;
                continue;
            }
            let tp = sb_torch_pos(r);
            let flick = 0.88 + 0.12 * sin(u.time * 9.0 + tp.x * 3.1) * sin(u.time * 5.3 + tp.y);
            let d = length(pos - (tp + vec2f(0.5, 0.7)));
            light += vec3f(1.0, 0.72, 0.42) * flick * pow(max(1.0 - d / 9.0, 0.0), 1.6) * 1.3;
            if (all(b == tp) && t.x >= 1.0 && t.x <= 2.0) {
                glow = select(vec3f(0.45, 0.3, 0.16), vec3f(1.0, 0.85, 0.4) * flick, t.y < 1.5); // stick and flame
            }
            // a bat circling half of the plain torch rooms, two flap frames
            if (r.kind == 1u && r.size < 0.5) {
                let ang = u.time * 1.3 + r.size * 20.0;
                let bp = floor((tp + vec2f(0.5 + 2.5 * cos(ang), -1.5 + 0.8 * sin(ang))) * SB_BLOCK);
                let q = v - bp + vec2f(2.0, 1.0);
                if (all(q >= vec2f(0.0)) && all(q < vec2f(5.0, 3.0))) {
                    let rows = select(vec3u(0u, 31u, 21u), vec3u(17u, 14u, 4u), fract(u.time * 6.0) < 0.5);
                    if (((rows[u32(q.y)] >> (4u - u32(q.x))) & 1u) == 1u) { bat = true; }
                }
            }
        }
    }

    var col = mat * min(light, vec3f(1.3));
    if (fill == 2u) {
        // water over the back wall, shimmering on top
        col = mix(col, vec3f(0.1, 0.28, 0.65) * min(light, vec3f(1.3)), 0.75);
        if (t.y == 0.0 && sb_fill(b - vec2f(0.0, 1.0)) != 2u) {
            col += vec3f(0.3, 0.45, 0.6) * (0.6 + 0.4 * sin(v.x * 0.8 + u.time * 3.0)) * min(light, vec3f(1.0));
        }
    }
    if (fill == 3u) {
        // glowing lava with slowly rising bubbles
        let n = sb_noise(v * vec2f(0.25, 0.4) + vec2f(0.0, -u.time * 0.8));
        col = mix(vec3f(0.95, 0.3, 0.05), vec3f(1.0, 0.75, 0.2), smoothstep(0.55, 0.8, n));
    }
    if (bat) { col = vec3f(0.07, 0.05, 0.09); }
    if (any(glow > vec3f(0.0))) { col = glow; }
    return out(col, 1.0);
}

// Macintosh: oblique view of raised graphite squares on cool grey paper.
// Rotate on the desktop first, then foreshorten along the screen's vertical.
// This gives the two pixel axes different slopes, as on a tilted display.
fn mac_plane(uv:vec2f) -> vec2f {
    let v = uv * vec2f(1.,1.36) / max(0.75,1.-0.085*uv.y);
    return mat2x2f(0.93358,0.35837,-0.35837,0.93358)*v;
}

fn mac_ink(coord:vec2f, size:vec2f, phase:f32) -> f32 {
    let cell = coord-size*floor(coord/size);
    let mask = textureLoad(tex, vec2i(cell), 0).rg;
    let stage = round(mask.g * 255.);
    let typed = min(13.,floor(max(0.,phase-1.6)*2.5));
    let progress = select(typed, 15.+max(0.,phase-1.)*30., stage >= 16.);
    let visible = step(stage, progress);
    var ink = mask.r * visible;
    // The first column of the next letter carries the blinking insertion point.
    if stage == typed+1. && fract(phase*1.6)<0.55 &&
        round(textureLoad(tex, vec2i(cell)-vec2i(1,0), 0).g*255.) != stage {
        ink = 1.;
    }
    var mouse = floor(mix(vec2f(61.,115.),vec2f(116.,93.),smoothstep(1.,5.,phase))
                    + vec2f(65.,-12.)*smoothstep(7.,11.,phase));
    // A dark selection follows the pointer down each open menu.
    if cell.y>=814. && cell.y<964. && cell.x>=172. {
        var menu=vec3f(172.,68.,5.);
        if cell.x>=244. {menu=vec3f(244.,68.,4.);}
        if cell.x>=317. {menu=vec3f(317.,98.,7.);}
        let cursor = 837.+14.*menu.z*smoothstep(1.,10.,phase);
        let row = 834.+14.*round((cursor-837.)/14.);
        if cell.x>menu.x && cell.x<menu.x+menu.y-1. && cell.y>=row && cell.y<row+14. {
            ink = 1.-ink;
        }
        mouse = vec2f(menu.x+menu.y-19.,floor(cursor));
    }
    if cell.y>=559. && cell.y<628. && cell.x<204. {
        mouse = floor(vec2f(168.-122.*smoothstep(2.,8.,phase),610.));
        if phase>8. && phase<9.5 && all(abs(cell-vec2f(43.,608.))<vec2f(18.,7.)){ink=1.-ink;}
    }
    if cell.x==346. && cell.y>=540. && cell.y<555. && fract(phase*1.6)<0.5 {ink=1.;}
    let pointer = cell-mouse;
    if all(pointer>=vec2f(0.)) && pointer.x<9. && pointer.y<13. {
        let arrow = array<u32,13>(256,384,448,480,496,504,508,510,480,352,48,24,24);
        if (arrow[u32(pointer.y)] & (256u >> u32(pointer.x))) != 0u { ink = 1.; }
    }
    if phase>5. && phase<7. && all(abs(cell-vec2f(112.,89.))<vec2f(10.,10.)) {
        ink = 1.-ink;
    }
    return ink;
}

fn mac_view(uv:vec2f, cam:vec4f) -> f32 {
    let p = cam.xy + mac_plane(uv)*cam.z;
    let size = vec2f(textureDimensions(tex));
    let ink = mac_ink(floor(p),size,cam.w);
    let aa = clamp(fwidth(p)*0.55, vec2f(0.01),vec2f(0.49));
    let q = abs(fract(p)-0.5);
    let edge = 1.-smoothstep(vec2f(0.455)-aa,vec2f(0.455)+aa,q);
    // Project the shadow onto the paper, with a constant screen-space light
    // direction. The footprint scales with the pixel pitch, including zoom.
    let base = p - mac_plane(vec2f(0.06,0.39));
    // Filter after visibility is resolved so undrawn strokes cast no shadow.
    let origin = floor(base-0.5);
    let w = fract(base-0.5);
    let top = mix(mac_ink(origin,size,cam.w),mac_ink(origin+vec2f(1,0),size,cam.w),w.x);
    let bottom = mix(mac_ink(origin+vec2f(0,1),size,cam.w),mac_ink(origin+1.,size,cam.w),w.x);
    let soft = 1.-smoothstep(vec2f(0.21),vec2f(0.72),abs(fract(base)-0.5));
    let shadow = mix(top,bottom,w.y)*(0.13+0.12*soft.x*soft.y);
    return mix(shadow,0.94,ink*edge.x*edge.y);
}

@fragment fn fs_macintosh(i: VOut) -> @location(0) vec4f {
    let uv = (i.pos.xy - 0.5 * u.res) / min(u.res.y, u.res.x * 0.85);
    var shade = mac_view(uv,u.text_rect);
    if u.next_camera.w > -1. {
        shade = mix(shade,mac_view(uv,u.next_camera),smoothstep(-1.,0.,u.next_camera.w));
    }
    let paper = vec3f(0.786,0.781,0.811) - 0.028*dot(uv,uv);
    let light = mix(paper,vec3f(0.265,0.26,0.30),shade);
    let dark = vec3f(0.50,0.57,0.64)*shade;
    let col = select(light,dark,u.dark_macintosh>0.5);
    return out(col + dither(i.pos.xy),1.);
}

// ---------- Black Hole: projected disk, two lensed arcs and bent starlight ----------
fn sky_dust(p: vec2f, seed: f32) -> f32 {
    let id = floor(p);
    let star = hash2(id + seed);
    let q = fract(p) - 0.18 - 0.64*vec2f(hash2(id+2.7),hash2(id+4.3));
    return smoothstep(0.75,1.,star)*exp(-dot(q,q)*230.);
}

fn orbit_noise(p: vec2f) -> f32 {
    let i = floor(p);
    let a = smoothstep(vec2f(0.), vec2f(1.), fract(p));
    return mix(mix(hash2(i),hash2(i+vec2f(1,0)),a.x),
               mix(hash2(i+vec2f(0,1)),hash2(i+1.),a.x),a.y);
}

@fragment fn fs_black_hole(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let t = u.time;
    let centre = 0.5 + vec2f(0.215*sin(0.067*t),0.19*sin(t*0.093+1.));
    let q = (fc.xy-centre*u.res)/min(u.res.y,u.res.x);
    let tilt = -0.22+0.29*sin(0.073*t);
    let p = mat2x2f(cos(tilt),-sin(tilt),sin(tilt),cos(tilt))*q/(0.154+0.022*sin(t*0.13));
    let r = max(length(p),0.005);
    let warped = q*(1.-0.85/(r*r+0.08)) + centre*0.6 + vec2f(t*0.004,0.);
    let stars = sky_dust(warped*46.,5.)+0.5*sky_dust(warped*93.,12.);
    let rim = abs(r-1.);
    let halo = vec3f(1.,0.43,0.12)*(0.15*exp(-rim*4.)+0.65*exp(-rim*95.));
    var col = stars*vec3f(0.54,0.69,0.9)*smoothstep(1.,1.4,r)+halo;
    // The upper image of the far side wraps around the shadow.
    let bend = select(0.89,-0.46,p.y>0.)*exp(-0.74*p.x*p.x);
    let v = p.y+bend;
    let disk = length(vec2f(p.x, v*5.7));
    let a = atan2(v*5.7,p.x);
    let phi = a - t*1.35/pow(max(disk,1.),1.35) + disk*2.7;
    let uv = vec2f(cos(phi),sin(phi));
    let gas = orbit_noise(uv*4.+disk*14.)*0.52+orbit_noise(uv*9.+disk*41.)*0.34+orbit_noise(uv*19.+disk*97.)*0.14;
    let emission = smoothstep(0.68,1.37,disk)*(1.-smoothstep(1.45,4.1,disk));
    let arc = exp(-abs(r-1.11)*12.)*(0.6+0.37*sin(27.*r+phi*4.));
    let heat = clamp(0.95-0.31*(disk-1.)-p.x*0.095,0.,1.);
    let fire = mix(vec3f(0.94,0.18,0.035),vec3f(1.,0.84,0.57),heat);
    col += fire*(emission*(0.14+gas*gas*1.95)+arc*0.9)*(1.-0.15*clamp(p.x,-2.,2.));
    col += vec3f(0.31,0.094,0.022)*exp(-2.2*abs(v)-0.58*abs(p.x));
    return out(min(col,vec3f(1.))*smoothstep(0.965,1.002,r),1.);
}

// ---------- Jellyfish: pulsing bells, radial canals and trailing filaments ----------
fn medusa(p:vec2f, t:f32, tint:vec3f) -> vec3f {
    if abs(p.x)>1.38 || p.y < -1.35 || p.y>3.9 {return vec3f(0.);}
    let beat = sin(t*2.15);
    let x = p.x/(0.93+0.10*beat);
    let y = p.y/(0.95-0.11*beat);
    let lip = 0.055*cos(24.*x+beat)+0.085*cos(9.*x);
    let shell = length(vec2f(x,y));
    let gate = 1.-smoothstep(lip,lip+0.035,y);
    let skirt = sqrt(max(0.,1.-x*x));
    let rear = exp(-30.*abs(y+0.20*skirt-lip))*skirt;
    let front = exp(-36.*abs(y-0.09*skirt-lip))*skirt;
    let inside = (1.-smoothstep(0.96,1.01,shell))*gate;
    let heading = atan2(x, max(0.025,1.+y));
    let veins = pow(0.5+0.5*cos(24.*heading+1.4*y),12.);
    let rim = exp(-40.*abs(shell-0.97))*gate;
    let edge = exp(-32.*abs(y-lip))*(1.-smoothstep(0.87,1.,abs(x)));
    let pearl = exp(-8.*(x*x+(y+0.32)*(y+0.32)));
    var col = tint*(inside*(0.095+0.23*veins+0.12*shell)+0.59*rim+0.49*edge+0.34*rear+0.44*front);
    col += vec3f(0.83,0.47,0.77)*pearl*(0.48+0.20*beat);
    col += tint*exp(-5.*abs(shell-0.99))*0.14*gate;
    if p.y>0. {
        let d = p.y;
        for(var i=0;i<13;i++){
            let k=f32(i);
            let f=k/6.-1.;
            let len=1.6+1.95*hash(42.+k);
            let env=(1.-smoothstep(0.28*len,len,d))*smoothstep(0.,0.13,d);
            let trail = f*(0.72+0.055*sin(2.15*t-d*3.)) + d*0.115*sin(3.*d-t*1.6+k*0.53)
                         + 0.08*sin(d*7.-t*2.3+k)*min(d,1.);
            let delta = abs(p.x-trail);
            let strand = exp(-delta*85.)+0.16*exp(-delta*19.);
            let frill = exp(-delta*12.)*(0.5+0.5*cos(28.*d+3.*k-t*3.));
            col += env*tint*(0.54*strand+select(0.,0.19*frill,abs(f)<0.42));
        }
    }
    return col;
}

@fragment fn fs_jellyfish(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let uv=fc.xy/u.res;
    let t=u.time;
    let aspect=vec2f(u.res.x/u.res.y,1.);
    var col = vec3f(0.18,0.6,0.93)*0.46*sky_dust((uv*aspect+vec2f(0.003,0.024)*t)*16.,3.);
    for(var i=0;i<6;i++){
        let k=f32(i);
        let phase=t*(0.73+0.09*k)+k*5.;
        let radius=0.053+0.019*k;
        let x=0.135+0.144*k+0.085*sin(t*0.21+k*3.);
        let y=1.2-1.8*fract(t*(0.019+0.003*k)+k*0.378+0.54)+0.012*sin(2.15*phase);
        let q=(uv-vec2f(x,y))*aspect/radius;
        let a=0.18*cos(t*0.21+k*3.);
        let p=mat2x2f(cos(a),-sin(a),sin(a),cos(a))*q;
        let tint=mix(vec3f(0.1,0.9,1.),vec3f(0.93,0.31,0.94),0.5+0.5*sin(k*4.+0.12*t));
        col += medusa(p,phase,tint)*(0.56+0.084*k);
    }
    return out(min(col,vec3f(1.)),1.);
}

// ---------- Fluid: advected dye folds in a time-varying curl field ----------
@fragment fn fs_fluid(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let t=u.time*0.26;
    let q=(fc.xy-0.5*u.res)/min(u.res.x,u.res.y);
    var p=q*3.1+vec2f(sin(t*0.75),cos(t*0.53));
    for(var j=1;j<=6;j++){
        let f=f32(j);
        p.x+=0.67*sin(p.y*f+t+0.4*f)/f;
        p.y+=0.71*cos(p.x*f-t*0.72+f)/f;
    }
    let stream = p.y+sin(p.x*1.25+t*0.83)+0.24*cos(t+p.x*2.45);
    let width=0.66+0.23*sin(p.x*2.+t);
    // Broaden compressed folds to avoid single-pixel flashes at sharp bends.
    let spread=clamp(fwidth(stream)*min(u.res.x,u.res.y)*0.024,0.,0.6);
    let body=exp(-abs(stream)/(width+spread)*2.15);
    let silk=0.5+0.5*cos(27.*stream+2.4*sin(11.*stream+t)+t*2.);
    let detail=0.5+0.5*cos(89.*stream+p.x*3.5-t);
    let hue=0.6+0.28*sin(t*0.34+p.x*0.91+stream*1.3);
    let ink=hsl(hue,0.86,0.52);
    let line=pow(silk,6.)*(0.7+0.3*detail)*(1.-spread);
    let col=body*(ink*(0.30+0.47*silk)+vec3f(0.45,0.74,0.93)*line*0.57)
          + 0.14*ink*exp(-abs(stream)*11.);
    return out(min(col,vec3f(1.)),1.);
}

// ---------- Neon City: scrolling waterfront with five layers of parallax ----------
fn neon_tower(pos:vec2f, layer:f32, t:f32, base:vec3f) -> vec3f {
    let zoom=0.075+layer*0.036;
    let x=pos.x/zoom + t*(0.075+0.045*layer)+layer*39.;
    let id=floor(x);
    let seed=hash(id*1.76+layer*181.);
    let height=(0.12+0.42*seed*seed)*(1.13-0.155*layer);
    let y=pos.y-height;
    let u=fract(x);
    let w=0.34+0.14*hash(id+7.);
    let edge=abs(u-0.5)-w;
    let hue=select(vec3f(0.06,0.68,1.),vec3f(1.,0.105,0.52),hash(id+43.)>0.48);
    var col=base;
    if seed>0.71 && abs(u-0.5)<0.013 && y<0.073 {col=vec3f(0.025,0.02,0.06);}
    if seed>0.71 {
        col+=vec3f(0.95,0.035,0.08)*exp(-length(vec2f((u-0.5)*zoom,y-0.073))*245.)*(0.6+0.35*sin(t*3.+id));
    }
    if edge>0. || y>0. {
        return col+hue*0.14*exp(-190.*length(max(vec2f(edge*zoom,y),vec2f(0.))));
    }
    let side=u>0.70;
    let brick=vec2f(u*12.,pos.y/zoom*8.);
    let lit=hash2(floor(brick)+vec2f(id,31.*id));
    let pane=abs(fract(brick)-0.5);
    let glass=(1.-smoothstep(0.22,0.39,pane.x))*(1.-smoothstep(0.16,0.33,pane.y));
    let light=mix(hue,vec3f(1.,0.62,0.25),step(0.83,lit));
    let fog=1.-layer*0.23;
    col=vec3f(0.046,0.04,0.125)*fog+0.035*hue*pos.y;
    col+=light*glass*smoothstep(0.5,0.95,lit)*0.63;
    col*=select(1.,0.48,side);
    let strip=min(abs(y+0.006),abs(u-0.7)*zoom);
    if seed>0.5 {col+=hue*0.80*exp(-strip*450.);}
    if seed<0.26 && u>0.23 && u<0.63 && y> -0.07 && y< -0.02 {
        col+=hue*(0.36+0.46*step(0.42,hash2(floor(vec2f(u*30.,y*200.))+id)));
    }
    return col;
}

@fragment fn fs_neon_city(@builtin(position) fc: vec4f) -> @location(0) vec4f {
    let t=u.time;
    let uv=(fc.xy-0.5*u.res)/u.res.y;
    let h=0.245+0.105*sin(t*0.091);
    let water=uv.y-h;
    let ripple=sin(471.*water+t*3.+uv.x*12.)+sin(950.*water-t*2.+uv.x*25.);
    let p=vec2f(uv.x+max(water,0.)*0.095*ripple,abs(water));
    let sky=vec2f(uv.x+0.008*t,uv.y);
    let moon=length(uv-vec2f(0.55*sin(t*0.057),h-0.54+0.082*sin(t*0.13)));
    var col=vec3f(0.27,0.053,0.37)*exp(-abs(p.y-0.25)*6.);
    col+=vec3f(0.48,0.28,0.57)*sky_dust(sky*29.,4.);
    col+=vec3f(0.95,0.33,0.43)*(0.33*exp(-moon*8.)+0.61*(1.-smoothstep(0.081,0.083,moon)));
    for(var i=0;i<5;i++){
        col=neon_tower(p,f32(i),t,col);
    }
    // Passing lights above the quay and broken trails on the water.
    for(var i=0;i<2;i++){
        let k=f32(i);
        let x=fract((p.x+t*(0.31-0.75*k))*1.6)-0.5;
        let y=p.y-0.018-0.017*k;
        col+=mix(vec3f(0.96,0.08,0.23),vec3f(0.12,0.73,1.),k)*exp(-abs(y)*359.-abs(x)*16.);
    }
    if water>0. {col*=exp(-5.*water)*(0.48+0.21*ripple);}
    return out(min(col,vec3f(1.)),1.);
}
