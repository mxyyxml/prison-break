# DEADLOCK: The Escape

*Malik Carter didn't kill anyone. Now he has to get out.*

A third-person prison-escape game for Windows (x64), built in **Godot 4.3**. Characters, props, environment
kit, materials and key art were made in **Blender 4.2**. Every sound effect, ambience bed and music cue
was synthesized from scratch.

## Play it

| Option | How |
|---|---|
| **Portable (in this repo)** | Keep everything in `build/windows/` together: `DeadlockTheEscape.exe`, `DeadlockTheEscape.pck` and `chars_1.pck` … `chars_6.pck`. Then double-click the `.exe`. The character packs are split into files under 100 MB so they fit in GitHub. |
| **Installer** | `build/DeadlockTheEscape-Setup-1.1.0.exe` (about 260 MB). It adds Start-menu and desktop shortcuts and an uninstaller. It is too large to commit to GitHub, so build it with `cd tools/build && makensis installer.nsi` after exporting. |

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

## Co-op multiplayer (2–4 players)

Main menu → **Multiplayer**. Pick a name and a character (Malik Carter, Dre, Mateo, Hollis or Tyrell), then:

- **Host Game:** your PC runs the prison. Share your IP address. For internet play, forward **UDP 24680** on your router.
- **Join Game:** enter the host's address (`192.168.1.20` or `192.168.1.20:24680`). Mark yourself **Ready**; the host presses **Start**, or **Resume co-op save**.
- Players can also drop in to a session that is already running.

**Dedicated server** (no local player), plus command-line shortcuts:
```
DeadlockTheEscape.exe --headless -- --server [--port=24680] [--load=mp_1]
DeadlockTheEscape.exe -- --host --name=Ana --char=malik
DeadlockTheEscape.exe -- --join=192.168.1.20 --name=Ben --char=player_1
```

**What the server owns:**
- Movement checks: per-packet speed limits, wall ray-checks, and teleport detection with snap-back.
- Guard and inmate AI.
- Doors, cameras and searchlights.
- Combat, damage and knock-outs.
- Every inventory change: pickups, containers, crafting, trading, stash, item use.
- Dialogue: the dialogue tree runs on the server; clients only see text and send a choice index.
- Missions, arrests, segregation, sleep and escape endings.

Clients send requests. Each request is type-checked, rate-limited (a token bucket per player; flooding gets you kicked), and validated against the server's own state: distance, ownership, recipe, trade value, the dialogue options actually offered.

**What is shared and what is per player:**
- **Shared:** the clock, the story and missions, the prison itself, and the NPCs.
- **Per player:** inventory, stash, health, stamina, hunger, energy, injuries, heat, strikes, and NPC opinions of you.
- **Arrests** send only that player to segregation.
- **Sleeping** happens when everyone is in their bunk.
- **Each escape** ends the game for that player, and the others play on.
- **Saves:** the host saves the whole session (`Save co-op game` / autosave `mp_auto`). Each player's record is stored by name and restored when they rejoin, including after a disconnect.

**Limitations:**
- No host migration. If the host leaves, the session ends for everyone (an autosave is written first).
- Fall damage depends on the client's "on floor" flag.
- Movement is validated, but there is no full server-side physics re-simulation.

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
  assets/models/characters 31 realistic rigged characters (.glb + .json) — from tools/blender/mh_characters.py
  assets/animations        shared motion-capture library (51 clips) — from tools/blender/mocap.py
  assets/models/props      70 modular kit pieces & props (.glb) — from tools/blender/props.py
  assets/textures          18 tileable PBR sets baked in Blender — from tools/blender/materials.py
  assets/audio             SFX / ambience / music (.wav) — from tools/audio/synth.py
  assets/ui, assets/fonts  key art (Blender render), icon, Oswald & Inter (OFL)
  scripts/                 game code (GDScript): world/, actors/, ui/, story.gd, main.gd …
tools/blender/             asset-generation scripts (run headless with Blender 4.2)
tools/audio/               sound synthesis (Python + NumPy)
tools/build/               icon patcher + NSIS installer script
build/windows/             packaged Windows x64 release (DeadlockTheEscape.exe + .pck)
build/DeadlockTheEscape-Setup-1.1.0.exe   Windows installer
```

## Rebuilding from source

```bash
blender -b -P tools/blender/materials.py  -- game/assets/textures 1024
blender -b -P tools/blender/mh_characters.py -- game/assets/models/characters        # needs the MPFB extension + MakeHuman CC0 assets
blender -b -P tools/blender/mocap.py -- <cmu_asf_amc_dir> game/assets/animations/animations.glb game/assets/animations/anim_meta.json
blender -b -P tools/blender/props.py      -- game/assets/models/props
python3 tools/audio/synth.py game/assets/audio
godot --headless --path game --editor --quit-after 3          # import assets
godot --headless --path game --export-release "Windows Desktop" ../build/windows/DeadlockTheEscape.exe
for i in 1 2 3 4 5 6; do godot --headless --path game --export-pack "chars_$i" ../build/windows/chars_$i.pck; done   # character packs (< 100 MB each)
python3 tools/build/patch_icon.py build/windows/DeadlockTheEscape.exe game/assets/ui/icon.ico
cd tools/build && makensis installer.nsi
```

Self-tests:
- `DeadlockTheEscape --headless -- --smoke-test` boots the whole game and exits with `SMOKE_OK`.
- `tools/test_mp.sh` starts a dedicated server and two headless clients on one machine and runs the multiplayer checks: connection, NPC/player sync, movement validation, cheat rejection, reconnect/restore, co-op save, per-player arrest and escape.
- `godot --path game -s scripts/dev/anim_test.gd -- <character> <out_dir> [clips]` renders a character playing clips (animation review).
- In the editor build, `-- --sim` runs a scripted 40-step simulation (fights, save/load, arrest, sleep).
- In the editor build, `-- --shots` captures UI and scene screenshots.

## Honest notes

- **Testing.**
  - Development and testing happened on Linux, with a software Vulkan renderer (llvmpipe) and a virtual display.
  - The packaged Linux build of the same project and the same `.pck` passed the boot test.
  - The Windows `.exe` is the official Godot 4.3 x64 release template with the game pack. Its PE structure and embedded icon were verified, but **it was not executed**: Wine would not start in the build sandbox. Please report anything that misbehaves on real Windows hardware.
- **Engine.** Unreal Engine 5 and Substance Painter weren't available in the build environment. Godot 4.3 (Forward+ with SDFGI, volumetric fog, SSR, SSAO and subsurface skin) and Blender procedural material baking were used instead.
- **Characters** are built from the CC0 MakeHuman base mesh and assets through the MPFB Blender extension. Each one gets:
  - its own body proportions and face shape, including asymmetry;
  - eyes, lids, brows, lashes, teeth and tongue;
  - CC0 skin textures with painted roughness and subsurface scattering in Godot;
  - short hair and beards as alpha-tested shell layers;
  - dyed fabric uniforms, shoes and belts;
  - facial shape keys for blinking, visemes and expressions.

  They are realistic game characters, not photogrammetry scans. Hair is limited to short styles and the MakeHuman hair meshes.
- **Animation** uses real motion capture from the CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu; free for any use). It is retargeted in Blender onto the shared skeleton.
  - Godot re-grounds each clip per character so the feet land on the floor.
  - Locomotion playback speed is matched to ground speed so feet don't slide.
  - A few rare actions are hand-keyed poses: surrender, cuffed, radio, wave, shower, push-ups, bench, swim, mantle, hit, stagger.
  - There is no IK foot placement on slopes or stairs, no turn-in-place clips, and strafing right plays the left-strafe capture in reverse.
  - Lip-sync drives viseme shape keys from the dialogue text; there is no recorded voice acting.
