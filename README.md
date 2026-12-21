# Shaolin Clash

A 3D Shaolin Monk 1v1 fighting game built with **Godot 4.3+ / 4.6**. Step onto a stylized low-poly Shaolin sanctuary courtyard as **Master Liang** (Saffron/Gold robes) or **Master Shen** (Crimson/Obsidian robes) in a fast-paced **Best-of-3** martial arts duel.

## Quick Start

1. Open **Godot 4.3+** (or **Godot 4.6**).
2. Click **Import** and select `/Users/adrian/Documents/side-projects/ShaolinClash/project.godot`.
3. Press **F5** (or click the **Play** button) to launch `Main.tscn`.
4. Choose **1P VS AI** or **2P LOCAL** on the title screen.

## Controls & Moveset

### Keyboard

| Action | Player 1 — Master Liang | Player 2 — Master Shen | Notes |
| --- | --- | --- | --- |
| 3D Move (X / Z) | `W` / `A` / `S` / `D` | `Arrows` | Full 3D movement & sidestepping |
| Jump | `Space` (or `W` in side-view) | `Up Arrow` | Evade ground strikes & Chi waves |
| Dodge / Dash | `Shift` (or double-tap) | Double-tap `Left`/`Right` | Quick burst movement for spacing & punishes |
| Block | `S` / Guard | `Down Arrow` | Guard stance with 75% damage reduction & Chi gain |
| Light Strike (3-Hit Combo) | `F` | `J` | Lead Strike → Follow-up → Finisher |
| Aerial Flying Kick | Mid-air + `F` | Mid-air + `J` | Airborne jumping strike |
| Heavy Strike | `G` | `K` | High-damage knockback strike (+18 Chi) |
| Dragon Chi Special (40+ Chi) | `H` | `L` | Launches a glowing energy projectile |
| Toggle Camera | `V` | `V` | Switches between 3rd-Person Follow & Side-View |
| Toggle PS1 Retro Shader | `F2` | `F2` | Toggles retro PS1 CRT/dither shader overlay |
| Toggle Fullscreen | `F11` / `Alt+Enter` | `F11` / `Alt+Enter` | Switches between Fullscreen & Windowed |
| Return to Menu | `Esc` | `Esc` | Returns to Title Screen during a match |

### PS5 DualSense Controller

100% PS5 DualSense **Menu + Combat** support:

| Action | DualSense Button |
| --- | --- |
| Menu Navigation | `D-Pad` / `L-Stick` |
| Menu Confirm / Select | `×` (Cross) |
| Menu Back (Match End) | `○` (Circle) |
| Cycle Weapons (Title Screen) | `L1`/`R1` (P1), `L2`/`R2` (P2) |
| 3D Move | `L-Stick` |
| Light Strike | `□` (Square) |
| Heavy Strike | `△` (Triangle) |
| Jump | `×` (Cross) |
| Dodge / Dash (360° Roll) | `○` (Circle) |
| Block | `L1` / `L2` |
| Chi Wave Special | `R1` / `R2` |
| Low Sweep / Dragon Uppercut | `L1`/`L2` or `Down` + `□` / `△` |
| Toggle 3rd-Person / Side-View Cam | `R3` |
| Return to Title Screen (In Match) | `OPTIONS` |

## Shaolin Weapon Loadouts

Select each fighter's weapon directly on the **Title Screen** (both P1 and P2 can equip any weapon):

| Weapon | ID | Profile |
| --- | --- | --- |
| **Iron Fist** | `fists` | `SPD +++ · RCH + · PWR ++` — Fast close-quarters Shaolin palm & fist combos |
| **Bo Staff** | `staff` | `SPD ++ · RCH +++ · PWR ++` — Long-reach sweeping waxwood staff |
| **Twin Dao** | `saber` | `SPD +++ · RCH ++ · PWR ++` — Rapid dual broadsword slashes |
| **Guan Dao** | `guandao` | `SPD + · RCH +++ · PWR +++` — Heavy crescent polearm with massive reach & power |

## Features

- **Low-Poly Shaolin Sanctuary Arena**: Procedural 3D mountain temple courtyard featuring a golden-hour `ProceduralSkyMaterial` skybox, glowing sunset disc, layered misty mountain peaks, crimson-and-jade pagoda roof architecture, carved wooden lattice railings, swaying red paper lanterns, flickering bronze incense braziers, and a center Ying-Yang stone medallion.
- **Best-of-3 Round Loop**: Temple gong round intros (`ROUND 1`, `FIGHT!`), 99-second countdown timer, `K.O.!` and `TIME OVER!` resolution, rematch, and main menu flow.
- **Arcade Fighting HUD**: Saffron/gold and crimson/gold health bars with trailing damage indicators, glowing blue-to-gold Chi gauges, round win pips, dramatic center banners, and floating combo callouts.
- **Two Game Modes**: Battle a reactive AI opponent in **1P VS AI** or challenge a friend in **2P LOCAL** on the same keyboard.
- **Cinematic Combat Feel**: Dual-mode **3rd-Person Follow Cam / Side-View** camera (`V` / `R3`) with zoom/pan framing, impact screen shake, hitstop freeze frames, and procedural martial arts audio.
- **17 Martial Arts Animations**: Full procedural state machine including **Intro Salute**, **Victory Pose**, **360° Dodge Roll**, **Low Sweep**, **Dragon Uppercut**, and **Weapon-Specific Heavies** for every loadout.
- **100% PS5 DualSense Menu + Combat Control**: Navigate Title Screen and Match-End menus, cycle weapons, fight, toggle camera, and return to menu with `OPTIONS` — no keyboard required.
- **Fullscreen Launch (`F11` / `Alt+Enter`)**: Instant fullscreen toggle for arcade play.
- **PS1 Retro Shader (`F2`)**: Toggleable retro PS1 post-process overlay (`res://shaders/ps1_retro.gdshader`) via `PS1Overlay.gd`, paired with authentic chunky low-poly meshes and faceted VFX.
- **4 Shaolin Weapon Loadouts**: Equip `Iron Fist`, `Bo Staff`, `Twin Dao`, or `Guan Dao` for either fighter from the Title Screen.

## Architecture

```mermaid
flowchart TD
    Main["Main.tscn / Main.gd\nMatch Manager & Best-of-3 Loop"]
    Arena["TempleArena\nLow-Poly Sanctuary, Floor & Lighting"]
    P1["Player1 (ShaolinFighter)\nMaster Liang"]
    P2["Player2 (ShaolinFighter)\nMaster Shen"]
    Proj["ChiProjectile\nSpecial Energy Wave"]
    AI["FighterAI\nReactive Spacing, Block & Combos"]
    Cam["FightCamera\nDynamic Framing, Shake & Hitstop"]
    Audio["FightAudio\nProcedural Gong, Hit, Block & KO SFX"]
    HUD["FightHUD\nHealth, Chi, Timer, Banners & Combos"]

    Main --> Arena
    Main --> P1
    Main --> P2
    Main --> AI
    Main --> Cam
    Main --> Audio
    Main --> HUD

    AI -->|set_ai_input| P2
    P1 -->|hit_landed / ko_occurred| Main
    P2 -->|hit_landed / ko_occurred| Main
    P1 -->|spawns on Special| Proj
    P2 -->|spawns on Special| Proj
    Proj -->|apply_hit| P1
    Proj -->|apply_hit| P2
    Main -->|updates| HUD
    Main -->|shake / hitstop| Cam
    Main -->|plays SFX| Audio
```

## Automated Testing (Headless)

Run the headless Godot automated test suite locally:

```bash
Godot --headless --path /Users/adrian/Documents/side-projects/ShaolinClash --script res://tests/run_tests.gd
```

If Godot is on your `PATH` as `godot`, run:

```bash
godot --headless --path /Users/adrian/Documents/side-projects/ShaolinClash --script res://tests/run_tests.gd
```

The suite (`tests/run_tests.gd`) validates:
1. Scene instantiation & wiring of all 7 core `Main.tscn` nodes
2. Low-poly sanctuary arena `StaticBody3D` floor & 3D mesh density (`>= 20` `MeshInstance3D` nodes)
3. Clean melee combat hit, P2 health reduction, P1 Chi gain, combo counter, and `hit_landed` signal
4. Block stance 75% damage reduction (~25% chip damage)
5. Dragon Chi Special spending 40 Chi and spawning a `ChiProjectile`
6. K.O. state, `ko_occurred` signal, and `reset_for_round()` recovery
7. `FighterAI` stability over 15 physics frames within `[-7.5, 7.5]` arena bounds and `z == 0.0`
8. Weapon loadout switching (`staff`, `saber`, `guandao`, `fists`) on `Player1`
9. 3D Z-axis strafe movement within `[-2.8, 3.4]` & `FightCamera.toggle_camera_mode()`
10. `PS1Overlay` existence, `res://shaders/ps1_retro.gdshader` `ShaderMaterial`, and `toggle_ps1()`
11. Expanded martial arts states (`Intro`, `Victory`, `Low Sweep`, `Dragon Uppercut`)
12. PS5 DualSense / keyboard HUD menu navigation (`get_focused_menu_index()` & `navigate_menu()`)

All **12/12 real Godot 4 headless engine tests** pass in CI.

CI runs automatically on every `push` and `pull_request` to `main` via [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

## Project Structure

```text
ShaolinClash/
├── project.godot
├── icon.svg
├── README.md
├── .github/
│   └── workflows/
│       └── ci.yml                # GitHub Actions headless import & test workflow
├── tests/
│   └── run_tests.gd              # Headless Godot SceneTree automated test runner
├── scenes/
│   ├── Main.tscn                 # Root match scene wiring arena, fighters, camera, AI, audio, HUD
│   ├── arena/
│   │   └── TempleArena.tscn      # Low-poly 3D Shaolin sanctuary courtyard stage
│   ├── fighter/
│   │   └── ShaolinFighter.tscn   # Articulated 3D monk fighter scene
│   └── ui/
│       └── FightHUD.tscn         # Arcade fighting HUD & overlays
└── scripts/
    ├── Main.gd                   # Match manager & Best-of-3 round state machine
    ├── arena/
    │   └── TempleArena.gd        # Procedural sanctuary, lanterns, braziers & mountains
    ├── audio/
    │   └── FightAudio.gd         # Procedural SFX (gong, hits, blocks, chi, KO)
    ├── combat/
    │   ├── FightCamera.gd        # Dynamic dual-target camera, shake & hitstop
    │   └── FighterAI.gd          # Reactive AI opponent controller
    ├── fighter/
    │   ├── ShaolinFighter.gd     # Fighter movement, combat state machine & procedural rig
    │   └── ChiProjectile.gd      # Energy wave projectile logic & VFX
    └── ui/
        └── FightHUD.gd           # Programmatic HUD layout, tweens & overlays
```
