# Dungeon Dash — 6-hour jam project

A side-scrolling action platformer for Android, built in Godot 4. An overworld map of
levels, each one a run to the flag at the far right.

**The whole game is written and Godot is already installed.** It runs with zero assets —
every sprite is generated in code — so you can play it right now, then swap in real art
without touching any script.

---

## 1. Open it

1. Run `D:\godot\Godot_v4.7.2-stable_win64.exe` (portable, no installer).
2. **Import** → `D:\dungeon-jam\project.godot` → **Import & Edit**.
3. **F5**.

Android export templates are already downloaded to
`D:\godot\Godot_v4.7.2-stable_export_templates.tpz` (1.2 GB). Install from inside the
editor: **Editor → Manage Export Templates → Install from File**.

## 2. Controls

| | Keyboard | Touch |
|---|---|---|
| Move | A / D or ← / → | Thumbstick, left half of screen |
| Jump | Space, W, ↑ | Blue button, bottom right |
| Attack | J, X, Ctrl | Red button — attacks also fire automatically in range |
| Select level | ← / → then Space | Tap a level node |

Actions are registered in code in `game_state.gd`, not in `project.godot` — the
InputEvent serialisation in the project file is fragile to hand-edit.

## 3. What is built

**Overworld** (`map.gd`, `level_node.gd`, `map_player.gd`)
- 10 levels along a serpentine path, drawn as a cased line that lights up as you unlock it.
- Nodes read locked (grey), unlocked (orange), cleared (green); the one you stand on pulses.
- Sky gradient and three bands of rolling hills behind the path, matching the stage.
- The marker walks the path with a tween and refuses to step onto a locked node.
- Progress saves to `user://progress.txt`; you start on the newest level you unlocked.

**Stage** (`main.gd`)
- Side-on platformer generated from a seed derived from the level index — level 4 is the
  same level 4 every time, with no level data stored anywhere.
- The ground is a heightmap sampled every 40 px. Contiguous runs become one StaticBody2D
  with a CollisionPolygon2D tracing the surface, so the rolling hills are *real* slope
  collision, not decoration. Pits are gaps in that sampling.
- Hand-drawn look: sky gradient, pink cloud clusters, two bands of rolling hills at
  different parallax rates, a lit grass band over darker soil, loose scribble texture on
  the turf, bushes and flowers, and a heavy ink line along every surface.
- Reach the flag to clear the level and unlock the next; fall in a pit or lose all HP and retry.
- Levels get longer (`9 + level * 2` segments) and denser; a boss appears from level 4.

**Movement** (`player.gd`)
- Momentum: you accelerate into a run and skid out of it rather than snapping between speeds.
- Jump feel is four things together — variable height (release early to cut the rise),
  coyote time (0.10 s of grace after leaving a ledge), jump buffer (0.12 s of grace before
  landing), and squash-and-stretch on launch and impact.
- Auto-attack on anything in range, with a manual attack button on top.
- 5 hearts, invulnerability frames with a blink, knockback that pops you up and back.

**Characters** (`figure.gd`)
- Drawn to match the reference art: pure black stick body, white circle head with a heavy
  ink outline, swept-back hair spikes, baggy orange trousers as the whole lower silhouette,
  and a pencil for a sword. Enemies are squat inked blobs in their own colour.
- All generated in code — polygons, circles and bars, no art files.
- Two-bone limbs, so knees and elbows actually bend.
- Rig: `figure` (facing) → `_rig` (squash, pivoted at the feet) → `_upper` (leans with
  speed) → arms, torso, head; the trousers hang off the hip and swing a beat behind.
- States: idle (breathing, blinking), run (bent-knee cycle that speeds up with velocity,
  forward lean, bob), jump (legs tucked, arms up), fall (legs spread).
- Attack: a three-stage pencil swing plus an ink slash arc that sweeps and fades.
- `KINDS` at the top of the file drives hero / chaser / tank / boss proportions and palette.

**Enemies** (`enemy.gd`)
- Gravity applies. They patrol a stretch of ground, turn at walls, and charge when you get
  close and roughly level with them. Walk into a pit and they are culled.
- Scale with the level: `+1 HP per 3 levels`, up to `+70` speed.

## 4. Drop in your art (no code changes)

Select the **Main** node; the Inspector has a **Textures** group with a slot per sprite.
Drag a PNG in and it replaces the generated placeholder. Assigning a character texture
swaps the animated figure for a plain sprite.

| Need | Source (all CC0) |
|---|---|
| Tiles + characters | **0x72 "Dungeon Tileset II"** on itch.io |
| Alternative art | **kenney.nl** — *Tiny Dungeon*, *Roguelike/RPG Pack*, *1-Bit Pack* |
| Sound effects | **jsfxr / ChipTone / Bfxr** — six sounds in five minutes, and you own them |
| Music | **FreePD.com** (CC0). incompetech is CC-BY: usable, but you must credit |
| Font | Kenney Pixel, or `Press Start 2P` from Google Fonts (OFL) |

Record every pack in `CREDITS.md` as you download it.

## 5. Tuning knobs

Movement is all `@export` on the player, live in the Inspector: `run_speed`,
`accel_ground`, `friction_ground`, `gravity`, `jump_velocity`, `jump_cut`, `coyote_time`,
`jump_buffer`, `attack_cooldown`, `invuln_ms`.

Stage shape: `main.gd` → `_gen_terrain()` (hill amplitude, pit chance and width) and
`_spawn_enemies()` (enemy mix). Palette: the colour constants at the top of `main.gd`.
Enemy base stats: `enemy.gd` → `setup()`.
Character look: `figure.gd` → `KINDS`.

## 6. Export the APK

Two downloads remain — start them early, they run unattended:

1. **JDK 17** — [adoptium.net](https://adoptium.net), Temurin 17, Windows x64 `.msi`.
   Version 17 specifically; newer JDKs have caused Gradle failures with Godot.
2. **Android Studio** — [developer.android.com/studio](https://developer.android.com/studio),
   which installs the SDK and accepts its licences through a GUI.

Then:

3. Run Android Studio once and let it finish the SDK install. Note the path, normally
   `C:\Users\Gunasekaran\AppData\Local\Android\Sdk`.
4. **Editor → Editor Settings → Export → Android**: set **Java SDK Path** and
   **Android SDK Path**. Godot 4 creates the debug keystore itself; if that field is blank,
   use **Create Android Debug Keystore** in the same panel.
5. On the phone: **Settings → About phone → tap Build number 7 times**, then enable
   **USB debugging**. Plug in and accept the RSA prompt.
6. **Project → Export → Add… → Android**. Read the red text at the bottom of the dialog —
   it names exactly what is missing.
7. Press the **Android one-click-deploy icon** in the editor's top-right.

Already set in `project.godot`: Compatibility renderer, landscape, `canvas_items` stretch,
nearest-neighbour filtering, mouse-to-touch emulation, and the `GameState` autoload.

## 7. Before you submit

- [ ] Play levels 1–4 end to end. The flag clears, the next node unlocks, progress survives a restart.
- [ ] **On the phone:** thumbstick steers, jump button responds, no dead zone or drift.
- [ ] No HUD element under a notch or off the edge.
- [ ] Background the app and resume — no crash. Android-only failure that never shows on desktop.
- [ ] Export a release APK, uninstall the dev build, install fresh, play. One-click deploy
      working does *not* prove the exported APK works.
- [ ] Set the icon: **Project Settings → Application → Config → Icon**.
- [ ] Upload to itch.io with a screenshot, controls, and credits on the page itself.

**Insurance:** a Web export takes ten minutes and gives a browser-playable build, so an
Android failure never leaves you with nothing to submit.

## 8. File map

```
project.godot   engine, Android, display, GameState autoload
game_state.gd   autoload: selected level, unlock progress, input actions, scene changes
map.tscn/gd     overworld: the path, the nodes, the marker
level_node.gd   one stop on the path — locked / unlocked / cleared
map_player.gd   the marker that walks between nodes
main.tscn/gd    the stage: heightmap terrain, scenery, exit flag, states, juice, audio
player.gd       platformer controller — momentum, jump feel, attack, HP
enemy.gd        gravity, patrol, charge — one script for all three flavours
figure.gd       stick-figure characters — ink body, orange trousers, pencil
hud.gd          hearts, HP, level, progress bar, touch buttons, overlays
joystick.gd     floating thumbstick, left half of the screen only
pickup.gd       health drop
util.gd         generated placeholder textures
```
