# ss-for-oled

## Branches and publishing

- Commit and push all changes to `dev`, including documentation, bug fixes and release preparation.
- Before editing, run `git status -sb` and `git fetch origin`. Work on `dev` even if cloning the repository checks out `main`. Preserve other people's changes and make a backup before editing.
- Before pushing, run the tests and review the commit contents. Confirm that the current branch is `dev`, then run `git push origin dev`.
- `main` is the stable branch. Update it only when the owner explicitly approves the specific changes to bring over from `dev`. This applies to direct pushes, GitHub merges and all other ways of updating the branch. A request to “push” or “install” alone does not grant that approval.
- After an approved update, verify the result on GitHub and switch back to `dev`.

## Project structure

- `Cargo.toml` and `Cargo.lock` define the `oled-screensaver` Rust package and its `ss-for-oled` binary, and pin dependency versions.
- `src/main.rs` handles commands, the Wayland window, input, idle detection and the systemd user service.
- `src/config.rs` provides the configuration template and loads and validates `~/.config/ss-for-oled/config.toml`.
- `src/gamepad.rs` monitors Linux joystick activity for the idle daemon.
- `src/media.rs` checks media playback through MPRIS.
- `src/render.rs` contains the wgpu renderer, the `MODES` list, mode switching and transitions.
- `shaders/screensaver.wgsl` contains the shaders for all modes, including projection and shadows for Macintosh.
- `src/text.rs` renders the time and date for Clock.
- `src/pipes.rs` generates 3D pipes for Pipes.
- `src/macintosh.rs` defines the pixel art desktop, font, clock and camera paths.
- `src/macintosh/scenes.rs` defines additional Macintosh windows, tools and icons.
- `README.md` covers installation, usage and configuration. Tests validate its TOML examples.

## Verification

Run `cargo test --locked` and `git diff --cached --check`. Build with `cargo build --release --locked`. The resulting binary is `target/release/ss-for-oled`. When changing an animation, also verify that the affected mode renders correctly.
