# SMPC as firmware on SERV (`POCKET_SMPC_SERV`)

`src/fpga/saturn/Saturn/SMPC_SERV.sv` (ports of `SMPC_HLE`) + `firmware/smpc/` (C, RV32I, `make -C firmware/smpc`, image
`smpc_fw.hex`). Hardware: SH-2 register interface, IREG/OREG RAM, output pins (set/clear masks), PDR/DDR/IOSEL/EXLE,
24-bit 4 MHz tick counter, command timestamp, event flags, one deadline compare. Firmware: commands, INTBACK (status,
peripheral, CONTINUE/BREAK, vblank wait), standard digital pad polling, RTC (EXT_RTC load, seconds/calendar, SETTIME), SETSMEM.
It follows `SMPC_HLE.sv`; mouse, 3D pad, analog pads and keyboard are not implemented (as under `POCKET_CUT_SMPC_HLE`).
SERV runs about one instruction per 5 ticks (0.25 us), so the command path is hand-shortened and waits on the hardware
timestamp.

## RTC
The Pocket sends its clock once, with the `0x0090` command during boot (date BCD in host parameter register 0x24, time in
0x28), and `saturn_pocket.sv` flips the `EXT_RTC[64]` toggle at that command. The Saturn is in reset while the slots load,
so the firmware sees the toggle at Reset Exit and only reads `EXT_RTC` (the bridge registers, live) then (`rtc_load`). By
that time the `0x0082` slot write requests have reused 0x24 for their sizes: the time is the Pocket's, the date is a size.
`rtc_load` keeps the date only if it is one (day 01-31, month 1-12, BCD year) and otherwise loads 1 January 2000, with
the Pocket's time. The loaded time is the command's, a few seconds behind; `rtc_tick` then counts seconds.
Games read the date: Waku Waku 7 picks its stage background by month (`month - 1` indexes a 12-entry name table), and
month 0 makes it ask GFS for a file name that does not exist and retry forever (black screen after the loading screens).
The Pocket's date needs 0x24 kept from the RTC command to Reset Exit, in logic: as a 21-bit copy, an M10K word, or a
write gate on 0x24 in `core_bridge_cmd.v`, none gave a fit that meets timing (`fit-status.md` "RTC date copy").

## Button map
Every Saturn button has a source, set from the Pocket's menu (`interact.json`, "Saturn A" to "Saturn R"; Start and some
sources have no menu entry, see the menu limits in [pocket-platform.md](pocket-platform.md) 5.3). The firmware
does the mapping, so it costs ROM space instead of logic: 10 ALUTs and one M10K more than the fixed layout with the L/R
option (same tree, `quartus_map`).

Path: `core_top` passes the raw key words, `saturn_pocket` synchronises them into clk_sys and gives them to the firmware
(`R_KEY`); the firmware writes the mapped buttons (`R_BTN`), which feed `pad_pocket`, so INTBACK polls and the SH-2 direct mode
see the same pad. The d-pad and the "connected" bits do not pass through the firmware.

Settings RAM (`map_m` in `saturn_pocket.sv`, 16 x 4, written by the bridge at 0x8000_0000 + 4 x word, write only): word 3 = L/R
buttons (no menu entry writes it, so it stays 0), words 4-12 = the source of A B C X Y Z L R Start.

| Source | Meaning |
|---|---|
| 0 | the layout's default (word 3): B A R1 Y X L1 Select+L1 Select+R1 Start, or with L/R buttons = 1 Select+R1 for C, Select+L1 for Z, L1 R1 for L R. L and R also follow the Dock's L2 and R2 |
| 1 | none |
| 2, 3 | Select + L1, Select + R1 |
| 4-15 | the APF key bit of that number: A B X Y L1 R1 L2 R2 L3 R3 Select Start |

While a Select + L1 / R1 source is in use, L1 and R1 alone do not count when Select is held. One key can feed several buttons.
Both players share the map. A changed setting applies at the next key change.

Timing: the idle loop compares `R_KEY` with the keys of the last pass and maps one half button per turn, so a command waits for
one step at most (about 45 us with a key changing at that moment). Key change to `R_BTN`: 2.4 ms at most in `make -C sim/smpc map`.

Checks: `make -C sim/smpc map` (default map against the former logic for every key combination and both layouts, then random maps
against a model); `make -C sim smpc HLE=SMPC_SERV` as before, and with `EXTRA_V=-DKEY_STRESS` (keys changing every 0.44 ms: one
SF 13 ticks over the 60-tick tolerance, no data difference); `sim/sys` `+MAPTEST` (menu write to pad word).

## Verification
`make -C sim smpc HLE=SMPC_SERV` (LLE HMCS400 vs SMPC_SERV, same stimulus and tolerances as the HLE run): SR and OREG0-31
identical in every dump; timing violations 0 at the harness tolerances (60 ticks commands, 800 ticks pad polls).
Largest offsets H-L: commands pins +45 / SF +31; INTBACK status MIRQ +23; pad polls +171..+641 (1-pad +641).
`make -C sim smpc` (HLE) still passes. Single stimulus, one frame phase: not a sweep.
`BACK2BACK*`: the host writes the next command 60 to 80 clk (1.1-1.5 us at 53.7 MHz) after it sees SF clear (a polling
host can be that fast); the firmware acknowledges the command event before it clears SF, so that command is taken and SF
clears again.
`INTBACK_BREAK_CONT`, `INTBACK_PERI_CONT4US`, `INTBACK_PERI_C0`, `INTBACK_BREAK100US`: IREG0 written around the status
interrupt. Like the SMPC program the firmware follows the IREG0 level after the status part (a value written before the
interrupt counts, so does one written 4 us after it; CONTINUE is checked before BREAK; a BREAK clears SF about 22 us after it
is seen), so a BREAK left by a late handler ends the INTBACK even if a CONTINUE follows later.

## Measured (standalone `quartus_fit`, area profile, virtual pins; `sizing/smpc-serv/`)
| Variant | ALMs | regs | M10K |
|---|---|---|---|
| LLE SMPC in the full build (main) | 538 | | 2 |
| SERV RF in M10K (s2, before later trims) | 492 (about 416 without the 76 ALMs of virtual-pin effect) | 377 | 3 |
| SERV RF in MLAB (`SMPC_RF_MLAB`, s4) | 669 (about 593) | 347 | 2 |

Breakdown (s2): SERV 194, MLABs 60 (5 byte RAMs of 10 ALMs), shell about 160.

## Result against the target (<= 250 ALMs, M10K net <= 0): not met
- SERV alone is 178-194 ALMs; the SH-2 interface, timer, pins and RAMs add about 220.
- RF in M10K: about 416 ALMs (-120 vs LLE) but 3 M10K (+1). RF in MLAB: 2 M10K but about +55 ALMs vs LLE.
- Firmware is 2,452 bytes; 2 M10K hold 2,048 (512 x 32). 404 bytes to remove (or use the 8 spare bits per ROM row, about
  +30 ALMs of fetch logic) before the image fits; the simulation uses a 1,024-word ROM (`ROM_AW=10`).

## Deviations
Pad polls start 100-250 ticks later than the HLE; calendar ignores leap years (as the HLE); SRES soft reset not handled;
frame length is the NTSC constant (PAL not handled yet); SETTIME applies at once.
INTBACK status bytes: written into OREG0-15 about 85 us before SR changes, not from 40 us after the COMREG write as the SMPC
program (and the HLE) does. Until then OREG keeps the last peripheral data, which a late handler of the previous peripheral
interrupt still reads as pad data while SR says so (seen with Baku Baku, which then left for the BIOS CD player). Check:
`make -C sim/smpc hold HLE=SMPC_SERV B=build-serv` (status bytes from +684 CE, SR +1033; the program: +160, +1055).

## Area round (branch `area-hunt`)

- The firmware is built as RV32I (`-march=rv32i`, 3,084 bytes, fits the 4 KB ROM): SERV without the compressed decoder and the aligner
  (`serv_compdec` 58 + `serv_aligner` 17 ALMs). `sim/smpc HLE=SMPC_SERV` data_diffs=0, timing_violations=0.
- Data RAM (32 x 32), IREG (8 x 8) and OREG (32 x 8) are M10K blocks (3) instead of six MLABs (an MLAB instance takes whole LABs in the
  fit). The data RAM and IREG are read through a register like the ROM (valid in the `dack` cycle). The data RAM is written with
  byte enables as `reg [3:0][7:0]`, the form Quartus infers; a partial-vector write `ram[a][7:0] <= ..` is not inferred and becomes
  1,024 flip-flops. OREG is read by the SH-2 side through the falling-edge address register (`SMPC_SERV_FERAM`; `A` is a register of the
  SH-2 bus controller), which gives the data in the same clock as the MLAB did. `sim/smpc/tb_smpc.sv` therefore drives the bus inputs
  with non-blocking assignments (after the clock edge, like the registered bus outputs).
