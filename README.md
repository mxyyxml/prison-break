# DEADLOCK: The Escape

*Malik Carter didn't kill anyone. Now he has to get out.*

A third-person prison-escape game for Windows (x64), built in **Godot 4.3**. Characters, props, environment
kit, materials and key art were made in **Blender 4.2**. Every sound effect, ambience bed and music cue
was synthesized from scratch.

## Play it

| Option | How |
|---|---|
| **Installer** | Run `build/DeadlockTheEscape-Setup-1.0.0.exe`. It adds Start-menu and desktop shortcuts and an uninstaller. |
| **Portable** | Keep `DeadlockTheEscape.exe` and `DeadlockTheEscape.pck` together in one folder (`build/windows/`), then double-click the `.exe`. |

No browser, server or editor is needed. Saves and settings live in `%APPDATA%\DeadlockTheEscape\`.

**Requirements:**
- Windows 10/11, 64-bit.
- A Vulkan-capable GPU (GTX 1060 / RX 580 class or better) for the *High* preset. *Low* and *Medium* scale down shadows, global illumination, reflections, volumetric fog and render resolution (FSR 2).

## Controls

Keyboard/mouse bindings are rebindable in Settings → Controls. Xbox-style controllers work out of the box.

| Action | Keyboard / Mouse | Controller |
|---|---|---|
| Move / look | WASD / mouse | Left / right stick |
| Sprint · Crouch | Shift · C | LT / L3 · B |
| Jump · vault · climb (ledges, drainpipes, ladders) | Space | A |
| Interact / talk / pickpocket | E | X |
| Attack · Heavy · Block · Dodge | LMB · F · RMB · Q | RT/RB · – · LB · R3 |
| Inventory · Map · Journal · Missions | Tab · M · J · O | Y · Back · D-pad |
| Quick heal · Flashlight · Camera | H · L · V | D-pad |
| Dialogue choices | 1–4 | – |
| Quick save / load · Pause | F5 / F9 · Esc | Start |

## The game

- **Ashgrove Maximum Security Penitentiary:**
  - Two multi-tier cell blocks with 100+ enterable cells.
  - Yard, mess hall and kitchen, gym and showers, infirmary with pharmacy and morgue basement, library and chapel, workshop, warehouse and loading dock, power house, administration (offices, records, guard station, visitation, checkpoint) and solitary.
  - Six watchtowers with sweeping searchlights, the perimeter wall and outer fence.
  - Underground: a pipe chase, utility tunnels, a boiler room, a 1974 storm drain to the river, and the medical tunnel.
  - Beyond the fence: forest, river, bridge, road, parking lot, a diner and a farmhouse.
- **Daily routine:** counts, meals, work detail, yard, free time, lockdown and lights-out. Cell doors follow the schedule. There's a full day/night cycle with dynamic weather (rain, storms, lightning, fog).
- **NPCs:** 56 of them, including 14 named characters with their own schedules. Inmates eat, work, train, shoot hoops, preach, gossip, start fights, gather to watch fights, join friends' fights and remember what you did to them.
- **Guards:**
  - They patrol and man posts.
  - They build suspicion from what they actually see (sight cones, line of sight, darkness, crouching) and hear (footsteps, fights, cutting metal).
  - They investigate, radio for backup, chase, search, and arrest you.
  - Cameras and searchlights raise alarms.
- **Systems:**
  - Health, stamina, hunger, energy, and injuries (bleeding, bruised ribs, sprained ankle).
  - Melee combat with combos, blocking and dodging.
  - Stealth, pickpocketing, lockpicking, crafting, a hidden stash, and trading with cigarettes as currency.
  - Reputation with five factions, plus per-character opinion and memory.
  - A heat level, and a three-strikes rule.
- **Story:** the main missions, side jobs and 10 collectible documents.
  - Betrayal: your cellmate is an informant.
  - Mystery: who framed you, and why.
- **Five ways out** (the four escape routes plus the truth). Each route has its own preparation, and a failed attempt gets you solitary, confiscation, and the route patched.
  1. **The Drain**: vent → pipe chase → tunnels → storm drain → river.
  2. **Clean Sheets**: hide in a laundry cart on the 10 a.m. truck.
  3. **Blue Line**: a stolen uniform and the captain's keycard, out through the front gate.
  4. **Blackout**: kill the power, rope from the library roof, cut the wire.
  5. **The Truth**: gather the ledger, Danny's statement and the confession, survive the night, and walk out exonerated.
- **Endings:** seven, with variations depending on Ray, Tomas and the evidence.
- **Menus:** main, pause, save/load (3 slots plus autosave and checkpoints), settings, inventory/crafting/stash, trade, map (surface and underground), journal (story, documents, people, escape plans, stats), missions, dialogue with lip-sync, document viewer, loading screen and endings.
- **Settings:**
  - Display: window mode (fullscreen, exclusive, borderless, windowed), resolution, V-Sync, FPS cap, FSR render scale, MSAA/TAA.
  - Graphics: four presets plus individual toggles.
  - Audio: five volume buses.
  - Controls: key rebinding.
  - Gameplay: subtitles, hints, camera shake, time speed.

## Repository layout

```
game/                      Godot project (open project.godot in Godot 4.3)
  assets/models/characters 25 rigged, animated characters (.glb) — from tools/blender/characters.py
  assets/models/props      70 modular kit pieces & props (.glb) — from tools/blender/props.py
  assets/textures          18 tileable PBR sets baked in Blender — from tools/blender/materials.py
  assets/audio             SFX / ambience / music (.wav) — from tools/audio/synth.py
  assets/ui, assets/fonts  key art (Blender render), icon, Oswald & Inter (OFL)
  scripts/                 game code (GDScript): world/, actors/, ui/, story.gd, main.gd …
tools/blender/             asset-generation scripts (run headless with Blender 4.2)
tools/audio/               sound synthesis (Python + NumPy)
tools/build/               icon patcher + NSIS installer script
build/windows/             packaged Windows x64 release (DeadlockTheEscape.exe + .pck)
build/DeadlockTheEscape-Setup-1.0.0.exe   Windows installer
```

## Rebuilding from source

```bash
blender -b -P tools/blender/materials.py  -- game/assets/textures 1024
blender -b -P tools/blender/characters.py -- game/assets/models/characters
blender -b -P tools/blender/props.py      -- game/assets/models/props
python3 tools/audio/synth.py game/assets/audio
godot --headless --path game --editor --quit-after 3          # import assets
godot --headless --path game --export-release "Windows Desktop" ../build/windows/DeadlockTheEscape.exe
python3 tools/build/patch_icon.py build/windows/DeadlockTheEscape.exe game/assets/ui/icon.ico
cd tools/build && makensis installer.nsi
```

Self-tests:
- `DeadlockTheEscape --headless -- --smoke-test` boots the whole game and exits with `SMOKE_OK`.
- In the editor build, `-- --sim` runs a scripted 40-step simulation (fights, save/load, arrest, sleep).
- In the editor build, `-- --shots` captures UI and scene screenshots.

## Honest notes

- **Testing.**
  - Development and testing happened on Linux, with a software Vulkan renderer (llvmpipe) and a virtual display.
  - The packaged Linux build of the same project and the same `.pck` passed the boot test.
  - The Windows `.exe` is the official Godot 4.3 x64 release template with the game pack. Its PE structure and embedded icon were verified, but **it was not executed**: Wine would not start in the build sandbox. Please report anything that misbehaves on real Windows hardware.
- **Engine.** Unreal Engine 5 and Substance Painter weren't available in the build environment. Godot 4.3 (Forward+ with SDFGI, volumetric fog, SSR, SSAO and subsurface skin) and Blender procedural material baking were used instead.
- **Characters** are procedurally sculpted and rigged in Blender. They are stylised-realistic, not scan-quality humans. Lip-sync drives viseme shape keys from dialogue text; there is no recorded voice acting.
