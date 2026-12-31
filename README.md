# Realm Builder — Fantasy Kingdom Sim

A real-time, indirect-control fantasy kingdom sim (Godot 4), prototyped
headless on a Raspberry Pi 5 and playable on any device via the web build.

- `MANUAL.md` — player manual, also readable in-game from the book button
- `design-concept.md` — project brief and constraints
- `content-design.md` — bestiary, heroes, buildings, ecology (data-ready tables)

## Requirements

- Godot 4.7+ (standard/GDScript build, ARM64 Linux is fine)
- Python 3 (for the HTTPS dev server)
- A browser on any device on the LAN (phone or Mac)

## Install

The Pi runs the official Godot binary from `~/.local/opt/godot`, symlinked to
`~/.local/bin/godot`:

```sh
mkdir -p ~/.local/opt ~/.local/bin
cd ~/.local/opt
curl -L -o godot.zip "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.arm64.zip"
unzip godot.zip && rm godot.zip
mv Godot_v4.7.2-stable_linux.arm64 godot && chmod +x godot
ln -sf ~/.local/opt/godot ~/.local/bin/godot
```

System dependencies:

```sh
sudo apt-get install -y libfontconfig1
```

Web export templates (needed for `--export-release`) go to
`~/.local/share/godot/export_templates/<version>.stable/`:

```sh
curl -L -o /tmp/templates.tpz "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
mkdir -p ~/.local/share/godot/export_templates/4.7.2.stable
unzip /tmp/templates.tpz -d /tmp/godot_tpz
mv /tmp/godot_tpz/templates/* ~/.local/share/godot/export_templates/4.7.2.stable/
```

## Common commands (from the repo root)

```sh
# Import project assets (builds .godot/ cache; needed once after clone
# before running individual tests or exporting)
godot --headless --import

# Run the whole suite (long suites can take a few minutes)
./run_tests.sh
# Quick shallow validation (skips long-running suites)
./run_tests.sh --quick

# Run the sim logic test (headless)
godot --headless --script tests/sim_test.gd

# Run the agent tests (peasants, builders, tax collector)
godot --headless --script tests/agents_test.gd

# Run the inspector content tests (blurbs, statuses)
godot --headless --script tests/inspect_test.gd

# Run the raid tests (dens, warbands, guards, den clearing)
godot --headless --script tests/raids_test.gd

# Run the hero tests (attraction, incentive scoring, bounties, explore flags, loot)
godot --headless --script tests/heroes_test.gd

# Run the fog-of-war tests (reveal, landmarks, gating, perf budget)
godot --headless --script tests/fog_test.gd

# Run the ecology tests (wild dens, creatures, food chains, migration)
godot --headless --script tests/ecology_test.gd

# Run the faction tests (tension, kobold/gnome feud, bandits, hags)
godot --headless --script tests/factions_test.gd

# Run the terrain tests (drain/clear, marsh chain, druid reaction)
godot --headless --script tests/terrain_test.gd

# Run the hall tests (new buildings, attraction, production, new classes)
godot --headless --script tests/halls_test.gd

# Run the progression tests (activity XP, core pursuits, gear shopping)
godot --headless --script tests/hero_progression_test.gd

# Run the M7.3 tests (graveyard/undead, sewers/rats/plague, tribute)
godot --headless --script tests/m7_rest_test.gd

# Run the manual tests (file present, major sections, BBCode renderer)
godot --headless --script tests/manual_test.gd

# Run the settings tests (schema vs code defaults, layered persistence,
# export/import, live + pre-game application, settings screen build)
godot --headless --script tests/settings_test.gd

# Run the save/load tests (state round-trip, current settings on load,
# older saves missing fields, on-disk slot)
godot --headless --script tests/save_test.gd

# Run the main menu tests (initial menu, settings navigation, New Game, Load Game)
godot --headless --script tests/menu_test.gd

# Run the font tests (bundled default font present + glyph coverage for
# all non-ASCII characters used in UI text, manual and scenes)
godot --headless --script tests/font_test.gd

# First editor scan (builds .godot/ cache)
godot --headless --editor --quit

# Run the game headless for a few frames (sanity check)
godot --headless --quit-after 5

# Export the web build (target dir must exist)
mkdir -p builds/web
godot --headless --import
godot --headless --export-release "Web" builds/web/index.html
python3 server/serve_https.py --compress-wasm
```

## Checking the mobile layout locally

For a quick native check, run `godot --resolution 390x844` or resize the Godot
game window. `./run_tests.sh --quick` also checks phone-sized Control layouts and
settings Apply/Cancel behavior headlessly.

To check the actual web canvas on the development machine, export and serve it:

```sh
godot --headless --export-release "Web" builds/web/index.html
python3 -m http.server 8123 --bind 127.0.0.1 --directory builds/web
```

Open `http://localhost:8123` (loopback counts as a secure context). Use Chrome
DevTools **Device Toolbar**, or Safari **Develop → Enter Responsive Design Mode**
on a Mac. Test at **320×568**, **390×844**, and **844×390** CSS pixels, plus a
desktop window. Playwright is useful for repeatable screenshots at those sizes
with touch and a high device-pixel ratio; the controls are painted into a
canvas, so use gestures and screenshots rather than DOM button selectors.

- In **Game Settings**, open **Game Start & World → Map scale**. Drag the
  slider, rotate with the editor open, and check that **Apply** commits the
  draft while **Cancel** discards it. Verify **World seed** can use the keypad.
- In **Vision & Fog**, flip a switch, refresh, and confirm the setting was
  saved. Scroll a long section to check that scrolling doesn't edit a value.
- Start a realm, choose a building from **Build**, then preview and confirm it
  on the map. Check pan/pinch, the minimap, and scrolling the event log and guide.
- On an iPhone, use the LAN HTTPS server below (or use Xcode's iOS Simulator on
  a Mac). Verify portrait and landscape with Safari's toolbars visible, and test
  pasting into **Share, Export & Reset**. Safari Web Inspector on Mac can inspect
  the connected iPhone tab. Desktop emulation doesn't reproduce iOS browser
  chrome, touch handling, or the software keyboard exactly.

## Hosting (HTTPS on the LAN)

Godot web builds require a **secure context**, so use HTTPS when loading the
build from another device. `server/serve_https.py` handles this with a
self-signed certificate.

After exporting, `--compress-wasm` creates `index.wasm.gz`. The HTTPS server
uses it for browsers that accept gzip and falls back to `index.wasm` if the
compressed file is missing or from a previous export.

One-time certificate setup:

```sh
mkdir -p server/certs
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout server/certs/key.pem -out server/certs/cert.pem \
  -subj "/CN=majesty-pi"
```

Serve manually:

```sh
python3 server/serve_https.py   # listens on 0.0.0.0:8443
```

Or as a persistent systemd user service (already configured):

```sh
systemctl --user daemon-reload
systemctl --user enable --now majesty-web
systemctl --user status majesty-web
```

Then open **https://<pi-ip>:8443** on a phone or Mac. The browser will show a
certificate warning (self-signed); accept it to proceed:

- Safari (iOS): Show Details → visit this website
- Safari (macOS): Show Details → Visit Website
- Chrome: Advanced → Proceed

Note: the systemd service stops when the user logs out; to keep it running
unattended, enable linger: `sudo loginctl enable-linger $USER`.

## Project layout

```
project.godot          Godot project config (gl_compatibility renderer; bundled font)
MANUAL.md              Player manual (also loaded by the in-game book button)
fonts/DejaVuSans.ttf   Bundled default UI font (project-wide via gui/theme/custom_font)
fonts/LICENSE-DejaVu.txt  Font license (Bitstream Vera / DejaVu, permissive)
scenes/main.tscn       Main scene (UI + game view)
scripts/kingdom.gd     Pure simulation logic (no UI dependencies)
scripts/agents.gd      Pure sim agents: peasants, tax collector, goblin raiders, guards, heroes, wild creatures
scripts/descriptions.gd  Inspector flavor text (blurbs, vague statuses)
scripts/minimap.gd       Miniature map (charted ground, viewport outline, tap-to-jump)
scripts/manual.gd        Markdown loader and lightweight BBCode renderer
scripts/manual_button.gd Hand-drawn book button for the manual
scripts/game_settings.gd Settings schema + layered persistence (code <
                         shipped settings/game_settings.cfg < saved user
                         values; browser localStorage on web) + apply/export
scripts/settings_screen.gd Pre-game/in-game tuning screen (expandable
                         sections built from the settings schema)
scripts/game_save.gd   Save/load state snapshot (no tuning values; load
                         applies current settings; tolerant of older saves)
settings/game_settings.cfg Shipped tuning defaults (committed; regenerate
                         via the settings screen's Export button)
scripts/main.gd        View layer: wires UI to the sim
scripts/*.gd.uid       Godot stable resource IDs (tracked in git)
tests/sim_test.gd      Headless sim test
tests/agents_test.gd   Headless agent tests (construction, tax, delivery, deadlock)
tests/inspect_test.gd  Headless inspector content tests
tests/raids_test.gd    Headless raid tests (dens, cooldowns, razes, guards, clearing)
tests/heroes_test.gd   Headless hero tests (attraction, scoring, bounties, explore flags, loot)
tests/fog_test.gd      Headless fog tests (reveal, landmarks, gating, perf)
tests/ecology_test.gd  Headless ecology tests (wild dens, food chains, migration)
tests/factions_test.gd  Headless faction tests (tension, feud, bandits, curses)
tests/terrain_test.gd   Headless terrain-action tests (marsh chain, druid)
tests/halls_test.gd    Headless hall tests (new buildings, production, classes)
tests/hero_progression_test.gd  Headless progression tests (activity XP, combat tuning, gear shopping)
tests/m7_rest_test.gd  Headless graveyard/necromancer, sewer/plague, tribute tests
tests/manual_test.gd   Headless manual presence/section/render tests
tests/menu_test.gd     Headless main menu/navigation tests
tests/font_test.gd     Bundled font presence + glyph coverage for all UI text
server/serve_https.py  LAN HTTPS server for the web build
builds/web/            Exported web build (regenerable, not committed)
export_presets.cfg     Web export preset (thread support off)
content-design.md      Starting content: creatures, heroes, buildings, ecology
design-concept.md      Original project brief
```

## Development notes

- The sim (`scripts/kingdom.gd`) is deliberately separate from rendering so it
  runs headless; new mechanics should be testable via CLI before any UI.
- Content additions should follow the tables in `content-design.md` — variety
  comes from data rows, not new code paths.
- Export templates and builds are large; both are gitignored.
- Final macOS/iOS packaging needs a Mac with Xcode (Godot can't sign Apple
  builds from Linux). The web build is the cross-device prototyping path.
