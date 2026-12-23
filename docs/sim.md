# Full-system simulation (`sim/sys`)

`tb_sys` runs `core_top`, the real Pocket top, in the `ap_core.qsf` build configuration, with the Pocket memory
models of `sim/mem` and a model of the host bridge. The plusargs are listed in the header of `sim/sys/tb_sys.sv`, the
make variables in `sim/sys/Makefile`. A run advances about 2.4 s of Saturn time per hour (Verilator 5, 2 threads).

## Checkpoints

A run to a late bug costs its full length every time a new probe is needed: 37 s of Panzer Dragoon is 15 hours.
Verilator cannot save a model built with `--timing` (`--savable` is refused), and the bench needs `--timing`. So
the checkpoint is the process itself. `sim_main.cpp` replaces Verilator's `--main` loop and, at the time `+CKPT_US`
gives, forks a frozen copy of the run: the checkpoint server. The server waits on `ckpt.fifo` in the run directory
and forks one replay per request. A replay starts from that exact state, so it reaches the bug in minutes.

```sh
cd <run dir>
<build>/obj/Vtb_sys +BIOS=... +DISC0=... +TOC=... +KEYSCHED=... +CKPT_US=35000000 +CKPT_STOP
sim/sys/replay.sh <run dir> <out dir> +WWLO=a0000 +WWHI=a1000 +RINGPC=06032430 +MAXUS=38000000
sim/sys/replay.sh <run dir> quit
```

* Without `+CKPT_STOP` the run that made the checkpoint goes on as a normal run.
* A replay runs in `<out dir>`. Every file the run had open for writing (`trace.log`, the audio dumps) is created
  again there under the same name, and its stdout goes to `sim.log`. Files open for reading (disc image, key
  schedule) are reopened at the same offset, so replays and the original run don't share file offsets.
* A replay's plusargs go ahead of the run's own; `$value$plusargs` takes the first match. The settings read once at
  start are read again in the replay (block `reargs` in `tb_sys.sv`): `RAMHCHK`, `HITCHK`, `WWLO`/`WWHI`, `RINGPC`,
  `TRACE`, `FRAMES`, `CYCLES`, `MAXUS`, `BUSLOG`. A switch the original run had on can't be turned off. Add a new
  setting to `reargs` when a replay must be able to change it.
* A checker that shadows memory from the start (`HITCHK`, `RAMHCHK`) only knows the words written after the replay
  starts when the original run had it off. It compares those words and skips the rest.
* The server lives in memory only, and it is tied to its binary. A new probe in `tb_sys.sv` means a new build and a
  new run to the checkpoint. A probe that a plusarg in `reargs` controls works from any checkpoint of its build, so
  keep new probes behind plusargs.
* Replays are processes like any run: each one costs the same CPU (`THREADS`).

## Disc read latency

`tb_sys` answers each data slot read (`serve_dataslot`) after a host delay before the data, like the Pocket's SD card.
The Pocket's round trip is unmeasured and not constant (docs/pocket-platform.md: a firmware event can stall the
bridge for hundreds of ms), so the delay can be made random:

| Plusarg | Delay added to every read |
|---|---|
| `+DSLAT_US=<us>` | fixed |
| `+DSJIT_US=<us>` | uniform 0 to `<us>` |
| `+DSSTALL_EVERY=<n>` `+DSSTALL_US=<us>` | on one read in `<n>` on average, a stall of `<us>/2` to `<us>` (each one logged as `DISC stall` in `trace.log`) |
| `+DSSEED=<n>` | seed of the generator (xorshift32, default 1); the same seed gives the same delays |

All of them are read again in a replay (`reargs`), so one checkpoint gives runs with different delays: give each
replay its own `+DSSEED`. The summary prints the stall count.

## CD block command log

`+CDBLOG=<file>` writes one line per command the SH-2 gives the CD block, at its CR4 write:
`<seconds> CMD <CR1> <CR2> <CR3> <CR4> HIRQ=<hirq>`. A game's command sequence from an emulator that logs the same
fields can then be compared with the core's line by line, and a sequence can be turned into a `sim/cdb` script
(`docs/cdb-hle.md` section 8) to replay it on the CD block bench in minutes.

## Frame bench (`sim/fbperf`)

`tb_fbperf` draws VDP1 command lists from a VRAM image through VDP1P, `vdp1_fb_pocket` (SRAM model and M10K) and
`ddram_pocket` with the PSRAM model, under 352x224 NTSC display timing. It writes the registers the way Sega Rally
does: PTMR 2, then FBCR 3 (frame change) and 2 in turn at each VBlank-OUT, so each list gets two frames (33.4 ms).
A list takes about 12 s, so a change to the framebuffer engine is measured in a minute instead of a full-system run.

```sh
<tb_sys run> +DUMPAT=<frame>                                  # writes vdp1vram.bin in the run directory
make -C sim/fbperf run VRAM=<run dir>/vdp1vram.bin LISTS=4    # B=<dir> keeps a second build apart
```

Per list it prints:

* `done` with the draw time, or `CUT` with the time the next frame start stopped it.
* The commands and pixels drawn, and where VDP1P's clk_sys cycles went (`fbwait`, `rmw`, `vram`, `pat`).
* The engine's clk_ram cycles: FIFO at STALL, writes held by the display, SRAM busy, and the cycles per engine state.
* A hash of the display output over the list and of the SRAM FB0 words at its end, to check that a change leaves the
  picture identical.

`tb_sys +V1PERF` writes the same counts per pocket frame to `trace.log` in a full-system run.
