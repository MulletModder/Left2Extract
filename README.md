# Left2Extract

**An isometric, Left 4 Dead–inspired zombie shooter for the Nintendo 3DS, by JCSuperstud.**
Native homebrew (C + citro3d + Lua), PS1-style low-poly art, an AI director, and a banjo soundtrack.

![Title and loading screens](docs/title_and_loading.png)

## Download

Get the latest **Left2Extract.cia** (or **Left2Extract.3dsx**) from the [Releases page](https://github.com/MulletModder/Left2Extract/releases/latest).

<img src="docs/install_qr.png" width="200" alt="Install QR code" align="right">

- **CIA** - install with FBI: *Remote Install → Scan QR Code* and scan this code. It always points to the newest release:
  `https://github.com/MulletModder/Left2Extract/releases/latest/download/Left2Extract.cia`
  Or copy the CIA to your SD card and install it from *SD*.
- **3DSX** - copy to `sdmc:/3ds/` and launch from the Homebrew Launcher.

Needs a 3DS with custom firmware (Luma3DS). **Sound** needs `sdmc:/3ds/dspfirm.cdc` (dump it once with *DSP1*). Runs on Old and New 3DS / 2DS; the C-stick aims on New models.

## The game

You are **The Carrier**. Get in, do the job, get out.

| Mode | Goal |
|---|---|
| **Schmitts Creek** (night) | Restore the power, find the supply case, radio for evac, hold the park until the helicopter lands |
| **The Maul** (midday, 3 storeys) | Wire three signal relays, call the convoy, survive until the humvee smashes through the front glass |
| **Survival - The Park / The Maul** | Endless waves. Medals at 4, 7 and 10 minutes |

- **AI director** builds tension up, peaks, then lets you breathe; waves, specials and supplies follow how you're doing
- **Infected that act like L4D2's**: wanderers notice you by sight and sound, gunfire draws them in, chasers give up when they lose you
- **Specials**: Leaper, Bloater, Screamer - and the **Juggernaut** at the finale
- **Weapons**: carbine, shotgun, SMG, pistol, revolver, frying pan, brass knuckles, katana, axe
- **Throwables**: pipe bombs, bile jars (the horde turns on whatever is drenched), molotovs (fire spreads)
- Bots (0–3), **Easy mode**, optional Juggernaut health bars

## Co-op (2-4 players)

Pick **CO-OP** on the title screen. Every console needs the game, in the same version.

- **Local wireless** - consoles in the same room, no router needed. One hosts, the others pick the game from the list.
- **Wi-Fi / online** - on the same network, games show up in the list. Over the internet, either
  - run `python3 tools/relay.py` on a computer or small server that is reachable on UDP port 24873, enter its address under
    **ONLINE SERVER** on every console, and share the 4-letter room code; or
  - forward UDP port 24872 on the host's router to the host's 3DS and give friends your public address to type in.

Hold **A** next to a downed teammate to revive him. A teammate who dies is back after 45 seconds if anyone is still standing.
START opens a menu, but the game keeps running.

## Controls

| Button | Action |
|---|---|
| Circle Pad | Move |
| C-stick (New 3DS) | Aim |
| R | Fire / swing |
| L | Lock on |
| B | Shove (shoulder check) |
| X | Reload |
| Y | Swap weapon |
| A | Use / interact |
| D-pad ↓ / ↑ / → | Medkit / adrenaline / throw |
| START | Pause |
| START + SELECT + L + R | Quit to Homebrew Launcher |

## Building

1. Install [devkitPro](https://devkitpro.org/wiki/Getting_Started) with the `3ds-dev` group (devkitARM, libctru, citro3d).
2. `make` → `Left2Extract.3dsx`
3. `make cia` → `Left2Extract.cia` (needs `makerom` and `bannertool` on your PATH)

`romfs/` is committed, so steps 1–3 are all you need. To regenerate it from the sources run `tools/build_assets.sh` (Python 3 with numpy, scipy and Pillow).

| Folder | Contents |
|---|---|
| `source/` | engine: renderer, maps and collision, audio, characters, Lua API |
| `scripts/` | Lua that runs on top of the game logic (director, AI, title, options…) |
| `game-src/3dsmaker/` | the original game logic, translated to Lua at build time |
| `assets-src/` | models (GLB + generator scripts), map sources and builder, sprites, art |
| `tools/` | asset converters, sound and music synthesisers, emulator test harness |
| `tests/` | headless script tests: `gcc -Isource/lua -o tests/lua tests/main.c source/lua/*.c -lm`, then `tests/lua tests/auto.lua 0 god`; co-op with four simulated consoles: `tests/coop/run.sh` |

## Version history

See [CHANGELOG.md](CHANGELOG.md).

## License

Code: [MIT](LICENSE). Third-party components: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

*Fan-made homebrew, not affiliated with or endorsed by Valve Corporation. Left 4 Dead is a trademark of Valve Corporation.*
