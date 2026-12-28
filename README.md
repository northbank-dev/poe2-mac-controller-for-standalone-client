# PoE2 Mac Controller, standalone edition

**Controller support for the standalone (non-Steam) Path of Exile 2 client on Apple Silicon Macs.**
No Steam, and no second download of the game.

The Mac version of Path of Exile 2 ships without working controller support: you connect a controller and nothing
happens, and "Controller" is missing from the Input Method list. This tool switches on the game's own controller mode,
with its controller menus and button prompts. It is not keyboard or mouse emulation.

This is a fork of [Hoipang/poe2-mac-controller](https://github.com/Hoipang/poe2-mac-controller), which does all the hard
work and needs the Steam version. This fork reads the controller through Apple's GameController framework instead of
Steam Input, so it works with the client you download from pathofexile2.com.

## If it helped you

Star this repository. That is how other Mac players who search for "PoE2 Mac controller" find it, and it shows
Grinding Gear Games how many of us want official support. If it doesn't work for you, open an issue with the log file
(see Troubleshooting) and your Mac, macOS and controller model.

Made by [northbank-dev](https://github.com/northbank-dev).

## Why this exists

I love Path of Exile 2, and I play it on the couch with a controller. When the Mac version finally came out, I
installed it, connected my Xbox controller, and nothing happened. The option isn't there. Other Mac players report
the same thing in the official bug forum, and at the time of writing there is no answer and no date for a fix.

The frustrating part is that the game's controller mode is already inside the Mac client: the menus, the targeting,
the button prompts. Only the small piece that hands a real controller to that code is missing on Mac. So I filled that
gap for the standalone client, on top of Hoipang's work for the Steam version, in one late-night session.

This project should not need to exist. The day Grinding Gear Games ships official controller support on Mac, use that
instead and delete this.

## Read this first: the risks

- **Unofficial.** Not affiliated with, endorsed by, or supported by Grinding Gear Games.
- **Against the game's rules, in the studio's own words.** Grinding Gear Games' third-party policy
  (https://www.pathofexile.com/developer/docs#policy) puts programs that interact with the game or its files in a
  forbidden category, against sections 7b, 7c and 7i of the Terms of Use. This tool runs code inside the running
  game, so it belongs there. It changes no game file, gives no gameplay advantage, and only switches on a feature
  other platforms already have, but that does not make it allowed.
- **Your account can be terminated.** The same policy says that creating or using such programs "will result in
  immediate account termination". I know of no ban for this tool or the one it is based on, but that is the written
  rule, and nobody can promise you it won't be applied. If you can't accept losing your account, don't use this.
  I decided the risk was worth it for myself. Make that decision for yourself.
- **The studio knows about this project.** I told Grinding Gear Games support about it in December 2026. They
  answered that they cannot give any permission and pointed to the policy above. They did not approve it. If they
  ask for it to be removed, it will be removed.
- **No warranty.** It is a small hobby project. It can crash the game or stop working at any time.
- **Tested on one machine so far:** MacBook Pro M3 Pro, macOS 26.5.1, game 1.0 (build 335043), Xbox Wireless Controller
  over Bluetooth. Other setups should work but are unconfirmed. Reports are welcome.
- **No rumble** in this edition.
- **A game update can break it.** If the game's code no longer matches, the tool installs nothing and the game runs
  normally without controller support until the tool is updated.

## Supported versions

| | Supported | Not supported |
|---|---|---|
| macOS | **26.5.1 and later** (what it is tested on) | Anything older. It is built for macOS 13+, so it may run, but it is untested and I can't help with it. |
| Game | **1.0, build 335043** and later builds the app reports as "supported" | Builds the app reports as "not supported yet". The game then starts normally, without controller support. |
| Mac | Apple Silicon (M1 Pro, M2 or newer, as the game requires) | Intel Macs |
| Client | Standalone, from pathofexile2.com | Steam: use [Hoipang's original](https://github.com/Hoipang/poe2-mac-controller), which is made for it |

## Requirements

- Apple Silicon Mac on a supported macOS version (see above)
- The standalone Path of Exile 2 client
- A controller macOS recognises: Xbox, DualSense, DualShock 4, Switch Pro, or MFi. Pair it in System Settings first.

## Install

1. Download the zip from the [Releases](../../releases) page and unzip it.
2. Move **PoE2 Controller.app** to your Applications folder.
3. Open it. The app is not notarized by Apple, so macOS refuses the first time: go to
   **System Settings > Privacy & Security** and click **Open Anyway**.
4. The window leads you through three steps: find the game (it looks in the usual places and checks that your game
   version is supported), connect your controller (press a button and the window shows it arrived), and play.

From then on, start the game with **PoE2 Controller** instead of the game's own icon. Press a button on the controller
and the game switches to controller mode. You can also pick **Controller** under Options > Input > Input Method.

Starting the game the normal way gives you the unmodified game.

## Uninstall

Delete **PoE2 Controller.app** and the folder `~/Library/Application Support/poe2-mac-controller`. No game file is
changed, so there is nothing else to undo.

## Troubleshooting

The tool writes a log to `~/Library/Logs/poe2-mac-controller.log`.

| Log line | Meaning |
|---|---|
| `installed: controller backend ...` | The tool is active in the game. |
| `controller connected: Xbox (GameController)` | macOS handed the controller to the tool. |
| `input mode: ... -> 2 (controller)` | The game switched to controller mode. |
| `target not found ... not installing` | The game was updated and no longer matches. The game runs unchanged. |
| nothing new in the log | The game was not started through PoE2 Controller. |

To choose a different game location, delete `~/Library/Application Support/poe2-mac-controller/game-path.txt`.

### Not a controller problem, but you may run into it: loot filter does not load

Seen on one Mac with the game data on an external exFAT drive: a filter synced from FilterBlade showed up in the
list but never applied, and the game log said `Failed to save online item filter to files`. What worked:

1. On FilterBlade, download the filter as a file instead of syncing it.
2. Put the `.filter` file into a folder named `ItemFilters` inside the game's data folder
   (`~/Library/Application Support/Path of Exile 2`). Create the folder if it is missing.
3. In the game: Options, Game, Item Filter, press refresh and pick the filter.

This has nothing to do with this tool; it happens without it too.

## What this fork changes

1. `src/gc_input.m` (new): controllers through Apple's GameController framework, with the same interface as upstream's
   `steam_input.c`.
2. `src/main.m`: the standalone client's launcher starts the real game process itself, so the library stays in
   `DYLD_INSERT_LIBRARIES` and loads there too.
3. `standalone/launcher.applescript` (new): the starter app.
4. `Makefile`: a `standalone` target that builds the release zip.

How the game is patched at runtime (hardware breakpoints, no code or file modification) is unchanged from upstream and
described in [docs/how-it-works.md](docs/how-it-works.md). The upstream README is kept as
[docs/UPSTREAM_README.md](docs/UPSTREAM_README.md).

## Build from source

Needs Xcode Command Line Tools.

```sh
make standalone
```

The zip appears in `dist/`. To check whether your game version is supported:

```sh
make build/verify
build/verify "/path/to/Path of Exile 2.app/Contents/MacOS/Path of Exile 2"
```

Upstream's test suite (`make test`) targets the Steam build and has not been adapted to this fork.

## Credits and license

All of the reverse engineering and the runtime patching are by [Hoipang](https://github.com/Hoipang/poe2-mac-controller).
MIT license, see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
