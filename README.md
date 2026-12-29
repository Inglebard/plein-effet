# Plein Effet

A wireframe 3D racket game for Linux handhelds, drawn like an old spaceship computer: phosphor green lines, amber neon ball, live telemetry. Written in Lua with [LÖVE](https://love2d.org/) 11.5 and packaged for [PortMaster](https://portmaster.games/).

![A neon wireframe ball flying down a green wireframe corridor](ports/pleineffet/screenshot.png)

Send the ball to the end of the corridor. Swipe the racket as you hit it and the ball curves. Ten rotating polyhedra stand in the way, from the tetrahedron to the tesseract; each takes three hits.

The game is in English and French, and [anyone can add a language](TRANSLATING.md) with one text file.

## Install on a handheld

1. Install PortMaster on the device and update it.
2. Download `pleineffet.zip` from the Releases page of this repository.
3. Copy the zip, without extracting it, into PortMaster's `autoinstall` folder and start PortMaster; or extract it by hand:
   - `Plein Effet.sh` goes with the other port launch scripts,
   - the `pleineffet` folder goes with the other port folders.

   On most systems both are the same `ports` folder. On muOS, the script goes in `ROMS/Ports/` and the folder in `ports/`, at the root of the SD card.

## Controls

| Button | Action |
|--|--|
| Left or right stick | Move the racket; a quick flick adds spin |
| D-pad | Move the racket, move in the menus |
| L1 / R1 + D-pad | Move faster, to add spin with the D-pad |
| A / B / X / Y | Serve, confirm |
| Start | Pause |
| Select + Start | Quit |

If the game is slow, turn off `CRT EFFECT` in the menu: it is the most expensive effect.

## Language

Change it in the menu, `LANGUAGE` row. The texts are in `lang-en.txt`, `lang-fr.txt`... next to `pleineffet.love`; see [TRANSLATING.md](TRANSLATING.md) to add one.

## Compatibility

The package holds no compiled code. It runs on the LÖVE 11.5 runtime that PortMaster provides, on any system PortMaster supports with an `aarch64` or `x86_64` processor. PortMaster has no LÖVE 11.5 for 32-bit (`armhf`) systems.

The layout adapts to the screen. The automatic tests play the game at 480x320, 640x480, 720x480, 720x720, 854x480, 960x544, 1024x768, 1280x720, 1280x800, 1920x1080 and 1920x1152.

| Tested on a real device | Result |
|--|--|
| Anbernic RG34XXSP, muOS, 720x480 | Runs smoothly |

Reports from other devices are welcome: open an issue with the device, the system and `ports/pleineffet/log.txt`.

## Play on a computer

Install LÖVE 11.5, then:

```shell
PLEINEFFET_WINDOWED=1 love src
```

Arrow keys move, Shift moves faster, Space serves, Escape pauses. A gamepad works too.

## Build

```shell
python3 tools/build.py --author YourName
```

This needs Python 3.8 or later and creates in `dist/`:

- `pleineffet.zip`: the PortMaster package
- `pleineffet.love`: the game alone, for a computer
- `submission/ports/pleineffet/`: the folder to copy into a fork of PortMaster-New

To run the tests (LÖVE 11.5, and `xvfb` without a display):

```shell
tests/run.sh            # every screen size
tests/run.sh 640x480    # one screen size
```

### GitHub Actions

`.github/workflows/build.yml` tests the game and builds the package on every push; the files are attached to the workflow run. To publish a release:

```shell
git tag v1.0.0
git push origin v1.0.0
```

The author name in the package is the owner of the repository. To use another one, set a repository variable named `PORT_AUTHOR`.

## Source layout

| Path | Content |
|--|--|
| `src/game.lua` | Rules and physics |
| `src/main.lua` | Input, sound, menus, rendering |
| `src/lang.lua` | Loading of the translations |
| `src/lang-*.txt` | Translations, one file per language |
| `src/conf.lua` | LÖVE configuration |
| `ports/pleineffet/` | PortMaster files: launch script, metadata, licences |
| `tools/build.py` | Package builder |
| `tests/` | Automatic play-through |

## Submitting to PortMaster

See [docs/PORTMASTER.md](docs/PORTMASTER.md).

## Licence

The game is under the [MIT licence](LICENSE). The fonts VT323 (`src/text.ttf`) and Michroma (`src/title.ttf`) are under the SIL Open Font License 1.1; their licences are in `ports/pleineffet/pleineffet/licenses/`.
