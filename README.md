# ss-for-oled

A Vulkan screensaver for Wayland with 12 modes. It starts after 10 minutes of inactivity, waits during video playback and closes on keyboard or mouse input. The idle service also detects gamepad activity through `/dev/input/js*`.

Stable releases are on `main`. Preview upcoming updates on [`dev`](https://github.com/itshalti/oled-screensaver/tree/dev) by adding `--branch dev` to the `cargo install` command below.

## Install

Requires Cargo, systemd and a Wayland compositor with `wlr-layer-shell` and `ext-idle-notify` (Hyprland, Sway or niri).

```bash
cargo install --git https://github.com/itshalti/oled-screensaver --root ~/.local
~/.local/bin/ss-for-oled install
```

This enables the user service and creates `~/.config/ss-for-oled/config.toml`.

## Preview

```bash
~/.local/bin/ss-for-oled
SCREENSAVER_MODE=Macintosh ~/.local/bin/ss-for-oled
```

## Settings

Edit `config.toml` and save. No restart needed.

```toml
timeout = 600       # idle seconds
output = "DP-1"     # monitor name
modes = []          # all except Macintosh
mode_minutes = 3
black_after_minutes = 45
dark_macintosh = false
fps = 0             # monitor refresh rate
ignore_players = ["spotify"]  # allow the screensaver during playback
```

Each launch starts a new shuffle. Every enabled mode plays once per cycle. With multiple modes, consecutive cycles never repeat the same mode at the boundary.

**Modes** — Topo, Starfield, Aurora, Lissajous, Waves, Clock, Pipes, Sandbox, Macintosh, BlackHole, Jellyfish and Fluid.

**OLED care** — Dimming starts after 5 minutes of playback. After 45 minutes the screen goes black and rendering pauses until input. Mode changes keep the same timer. This reduces exposure but cannot guarantee against burn-in.

Macintosh uses the classic light theme. Preview it manually or include it explicitly in `modes`. Set `dark_macintosh = true` for the dark theme.

<details>
<summary>Example settings</summary>

Replace the corresponding lines in the config.

```toml
modes = ["Clock", "Macintosh"]
```

```toml
modes = ["Sandbox"]
```

```toml
timeout = 300
```

```toml
fps = 60
```

</details>

## Service

```bash
systemctl --user status ss-for-oled
journalctl --user -u ss-for-oled -f
```

## Uninstall

```bash
~/.local/bin/ss-for-oled uninstall
cargo uninstall oled-screensaver --root ~/.local
```
