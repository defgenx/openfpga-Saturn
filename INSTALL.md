# Installing the Sega Saturn core on the Analogue Pocket

> Work in progress: this build does not run Saturn software yet.

## 1. Copy the core to the microSD card

**The easy way:** put the microSD card in your computer and run the installer, from a clone of the repo
or on its own after downloading it from the release page:

| System        | Run                                                                 |
|---------------|---------------------------------------------------------------------|
| Windows       | double-click **`install.bat`** (or `.\install.ps1` in PowerShell)  |
| macOS / Linux | `./install.sh`                                                      |

It finds the Pocket SD card, asks you to confirm, copies the core and this guide, prepares the discs
already on the card (section 3), and offers to eject the card. Options: `--dry-run` / `-DryRun` shows
what would be copied and changes nothing; `--sd /Volumes/POCKET` / `-SD E:\` names the card yourself.

**It never replaces a file without asking.** Files already on the card that are identical are skipped.
For each one that differs it asks `Replace it? [y]es / [N]o / [a]ll / [s]kip all`; pressing Enter keeps
the card's file. Run without a console (or with the dry-run option), it never replaces anything and lists
what differs. The exception is the disc files it generates (section 3), which it rewrites when they
change. Without a built core next to it, the installer downloads the newest release from GitHub.

**By hand:** copy the contents of `defgenx.Saturn.zip` (or the `release/` folder made by `./build.sh`) to
the **root** of the card, merging with the folders already there. The disc tool is a separate download of the
same release (section 3); put it at the root of the card too:

```
SD card root
├── Assets/
│   └── saturn/
│       ├── common/              <- discs: merged .img and .toc (from the .cue and .bin tracks)
│       └── defgenx.Saturn/      <- the BIOS image(s), any name, and each game's .json
├── Saturn-prepare-card          <- prepares the discs (separate download): macOS, or the .exe on Windows
├── Cores/
│   └── defgenx.Saturn/
│       ├── saturn.rbf_r         <- the core bitstream
│       ├── core.json  data.json  input.json  interact.json  video.json ...
└── Platforms/
    ├── saturn.json
    └── _images/saturn.bin       <- the platform picture (by dyreschlock)
```

Don't replace the existing `Assets`, `Cores` or `Platforms` folders; merge into them. Eject the card
cleanly afterwards.

## 2. BIOS

The Saturn BIOS is not included. Put one or more 512 KB BIOS images (`.bin` or `.rom`, any name, e.g.
`sega_101.bin` or `mpr-17933.bin`) in `Assets/saturn/defgenx.Saturn/`. Each time the core starts, the Pocket
asks which one to use; the choice is not saved. To switch BIOS while the core runs, use the core's menu (**Core
Settings** / **BIOS**): the core restarts with the new one.

## 3. Add discs

Copy each game's `.cue` and `.bin` files into `Assets/saturn/common/<game>/` (or at the root of the card: they
are moved there), then double-click **`Saturn-prepare-card`** (macOS) or **`Saturn-prepare-card.exe`**
(Windows x64) at the root of the card, or run the installer again, which downloads it and runs it too. No Python
is needed. The tool is not in the core zip: each build is a separate asset of the release,
`Saturn-prepare-card-macos.zip` (unzip it; the zip keeps it executable) and `Saturn-prepare-card.exe` for the
usual systems, and `Saturn-prepare-card-arm64.exe` and `Saturn-prepare-card-x86.exe` for Windows on ARM and 32-bit Windows, `Saturn-prepare-card-linux-x64.zip`, `-linux-arm64.zip`, `-linux-armv7.zip`, `-linux-x86.zip` for Linux (unzip, put the program at the card root and run it from a terminal).

- macOS, first run: the tool is not notarized; right-click it, choose **Open**, then **Open** again.
- Windows: if SmartScreen says "Windows protected your PC", click **More info**, then **Run anyway**.

It first checks the card: the BIOS (`[!!] NO BIOS` when `Assets/saturn/defgenx.Saturn/` has no 512 KB image, a
file there of the wrong size, a BIOS left in another folder), each game's folders, a `.cue` whose tracks are
missing or named differently, `.bin`/`.img` files no `.cue` lists, and whether it sits at the root of a Pocket
card; it ends with "Card ready" or the list of problems and how to fix each. Then it lists the games and asks
which to prepare (Enter: the new and out-of-date ones; `a`: all; numbers: those; `q`: quit). The core does not
read `.cue` sheets itself; for every game prepared the tool writes

- `Game (USA).img` (the disc's TOC in a first sector, then all the tracks, in one file) and `Game (USA).toc` next
  to the tracks;
- `Game (USA).json` in `Assets/saturn/defgenx.Saturn/`, where the core lists the games: on the Pocket, pick it as
  the game. Its `data_path` names the game's folder under `common/`.

It waits for Enter before closing. The `.json` binds the `.toc` and the track files, separate tracks included. A
disc can also be loaded as the `.img` alone: pick `Game (USA).img` in the **Disc (.img)** slot (core menu); the
core reads the TOC from the image's first sector. An `.img` written by an older tool has no TOC sector: run the
tool again (it asks before rewriting the `.img`; a kept old `.img` still loads from its `.json`). `--merge never`
makes the `.json` list the track files instead (no `.img`). A run asks before it overwrites a game's `.img`,
`.toc` or `.json` that would change (`--yes` overwrites all; from a script without a terminal they are kept). A
WWF / Road Rash flag or RAM cart recorded in an existing `.toc` is kept. The v0.2.19 tool wrote the `.json` next
to the tracks, where the core does not look, and renamed the ones in `Assets/saturn/defgenx.Saturn/` to
`.json.old`. The tool writes every `.json` there again; the `.json.old` files, and the `.json` files left next to
the tracks, can be deleted.

From a terminal: `./Saturn-prepare-card --card /Volumes/POCKET` prepares every disc without asking which
(`--dry-run` only shows what it would change, `--check` only checks the card), or for one disc
`./Saturn-prepare-card "Game (USA).cue" -o "Game (USA)/"` with `-o` the folder of the `.cue` and its tracks, so the
`.toc` and `.json` land next to them (then move the `.json` into `Assets/saturn/defgenx.Saturn/` and set its
`data_path` to the game's folder under `common/`, ending in `/`). In this repository the tool is
`tools/prepare-card/` (Go; `go run . --help` there). CHD is not supported.

## Saves

The Saturn's internal backup RAM is saved when the core is closed, the Pocket sleeps or is turned off, in
`Saves/saturn/common/`, one file per game named after its `.json` (`Game (USA).sav`). A new file starts formatted and
empty. The file is MiSTer's 64 KB layout, so a MiSTer `.sav` (of a game run without a backup cartridge) can be copied
over it. With Cartridge set to Backup, the cartridge is saved next to it as a 1 MB `.cart` file. Not yet checked on
a Pocket.

**Multi-disc games.** Each disc has its own `.json`, so its own save file: a save made on disc 1 is not on disc 2 by
itself. When the game asks for the next disc:

1. Save in the game, then quit the core (*Quit Core* in the Pocket menu, not the power button).
2. With the SD card in your computer, open `Saves/saturn/common/`, copy the disc 1 save and give the copy the disc 2
   name (replace the old one if there is one), for example `Grandia (Japan) (Disc 1) (4M).sav` to
   `Grandia (Japan) (Disc 2) (4M).sav`.
3. Start disc 2 from its `.json` and load your save.

Going back to an earlier disc works the same way, copying the other direction.

Up to v0.1.7 the files were `saturn_bram.sav` and `saturn_cart.cart` for all games, and saving could go wrong on
quit: the Pocket stayed on a black screen, and the card then held a huge `saturn_bram.sav` (hundreds of GB) and a
64 KB `saturn_cart.cart`, and the core no longer started ("file id 3 too large"). Delete both files, repair the card
(Disk Utility First Aid, or `chkdsk /f` on Windows) and update the core. A good `saturn_bram.sav` can be renamed after
a game's `.json` to keep its saves.

**ROM cartridge** (King of Fighters '95, Ultraman: Hikari no Kyojin Densetsu): set *Core Settings -> Cartridge* to
*ROM 2 MB*, then load your dump of the cartridge (`.bin` or `.rom`, up to 2 MB) with *Core Settings -> Cartridge ROM*,
as MiSTer's "Load cartridge". The core restarts with it. Auto never picks the ROM cartridge, as on MiSTer.

**RAM cartridge** (Waku Waku 7, Metal Slug, The King of Fighters '96 and '97, X-Men vs. Street Fighter, Vampire
Savior and the other games of MiSTer's list): the tool records in each game's `.toc` the RAM cartridge MiSTer gives
that disc, and *Cartridge: Auto* plugs it in. A game that needs one goes black after its first screens without it.
Games prepared with a tool older than v0.1.12 carry no such record: run the tool again (it asks before rewriting the
`.toc`), or set *Core Settings -> Cartridge* to *RAM 4 MB* (*RAM 1 MB* for The King of Fighters '96, Real Bout Garou
Densetsu and Samurai Spirits Amakusa Kourin, which show broken pictures with 4 MB) and back to *Auto* for other games.

## 4. Start it

On the Pocket: *openFPGA -> Sega Saturn*.

| Setting  | What it does                                           |
|----------|--------------------------------------------------------|
| Region   | Auto (from the disc), Japan, USA or Europe             |
| CD Speed | 1x or 2x                                               |
| Saturn A ... Saturn R | Which button gives that Saturn button; see Controls |
| Reset    | Restarts the Saturn                                    |

## Controls

| Pocket          | Saturn           |
|-----------------|------------------|
| D-pad           | D-pad            |
| B / A           | A / B            |
| R1              | C                |
| Y / X           | X / Y            |
| L1              | Z                |
| Select + L1/R1  | L / R            |
| Dock L2 / R2    | L / R            |
| Start           | Start            |

To choose the buttons yourself, use *Saturn A* to *Saturn R* in Core Settings. *Default* follows the table above. Saturn A, B, X
and Y can be on A, B, X or Y; Saturn C, Z, L and R on L1, R1, the Dock's L2 or R2, *Select + L1*, *Select + R1*, or *None*. The
settings are kept and apply to both players; installing a new version sets them back to the defaults. If you put a button on a
second place, change its first one too, or it does both.

Examples:
- 8BitDo M30 on the Dock: *Saturn L* on L1, *Saturn R* on R1, *Saturn Z* on L2, *Saturn C* on R2, the others on *Default*.
- Dock controller with L1, R1, L2 and R2: *Saturn Z* / *C* on L1 / R1 and *Saturn L* / *R* on L2 / R2, or the other way round.
  No button then needs Select.
- L / R on the Pocket's own L1 / R1: *Saturn L* on L1, *Saturn R* on R1, *Saturn Z* on Select + L1, *Saturn C* on Select + R1.

Players 1 and 2 are Pocket / Dock controllers 1 and 2.
