# SensePet — A Digital Pet That Senses the Real World

CPE222 Digital Electronics and Logic Design — Final Project, Group 6
Board: Digilent Nexys A7-100T (`xc7a100tcsg324-1`) · Language: Verilog · Display: VGA 640×480 @ 60 Hz · Tools: Vivado 2024.2, Python 3

SensePet is a Tamagotchi-style virtual pet written entirely in Verilog and shown on a VGA monitor.
Unlike a typical FPGA Tamagotchi, the pet reacts to the real world through the sensors on the board:
shake the board (accelerometer) or warm up the temperature sensor with a finger. When the pet is about
to die, the player must save it by solving Boolean logic puzzles with the 16 slide switches.

## Team

| # | Name | Student ID | Part |
|---|------|-----------|------|
| M1 | Karnsinee Nikrotamethanee | 68070503412 | Game FSM, stats, sleep, ICU logic, emotion priority, reset, top-level (lead) |
| M2 | Kanyapetch Suttadumrong | 68070503411 | VGA, sprites, text, UI and ICU screen, Python asset tools and web preview |
| M3 | Rinrada Dejsuwannachai | 68070503490 | Buttons, 7-segment, PWM audio |
| M4 | Varakron Vimolgarnjana | 68070503452 | Temperature sensor (I2C), RGB LEDs |
| M5 | Warattaya Lekma | 68070503480 | Accelerometer (SPI), ICU random expressions, testbenches, README |

## Features

| Feature | Details | Module | Status |
|---|---|---|---|
| Three stats | Hunger / Happiness / Health (0–100) drop over time; Health drops when the pet is very hungry or unhappy | `game_core` (M1) | ✅ sim · ✅ board |
| Care menu | Feed (+20 Hunger), Play (+15 Happiness), Medicine (+25 Health), Lights Off, Change color — each with an animation and a sound | M1, M2, M3 | ✅ sim · ✅ board |
| Name and color | 6-letter name (A–Z) and one of 4 colors chosen at the start | M1, M2 | ✅ sim · ✅ board |
| Five emotions | Sick > Dizzy > Hungry > Sleepy > Happy (in priority order); changes the sprite and LD16 color | M1, M2, M4 | ✅ sim · ✅ board |
| Three shake levels (SPI) | Below Level 1 is ignored (filters out table knocks) · L1 the pet looks up · L2 jumps, Happiness +5..20 by strength · L3 dizzy, Happiness −10, Health −5 | `accel_sensor` (M5) | ✅ sim · ✅ board |
| Three temperature levels (I2C) | Baseline taken at power-up · Warm ≥ +0.5 °C · Hot ≥ +1.0 °C (pet sweats, Happiness drops), 0.25 °C hysteresis — tuned on the board, see `docs/varakron/M4_temp_led.md` | `temp_sensor` (M4) | ✅ sim · ✅ board |
| Sleep / wake | Falls asleep when Happiness ≤ 25, wakes when shaken back up to ≥ 80 · after Lights Off, wakes on a Level 2+ shake · LD17 is blue while asleep | M1 | ✅ sim · ✅ board |
| Critical countdown | Any stat in 1–19 → 30-second countdown on the 7-segment display + warning sound + LD17 blinking red | M1, M3, M4 | ✅ sim · ✅ board |
| ICU mini-game | LFSR-random puzzles with 1–3 switches using **AND / OR**, 3 rounds · all correct = pet survives (stats below 50 are raised to 50) · one wrong answer = pet dies · heartbeat sound | `icu_expr_gen` (M5), M1 | ✅ sim · ✅ board |
| VGA display | Title, naming, main game, ICU and Dead screens · sprites for 5 emotions × 4 colors · stat bars | `video_top` (M2) | ✅ sim · ✅ board |
| 7-segment / sound | Pet age or countdown seconds · PWM sound effects for game events | `seg7_driver`, `pwm_audio` (M3) | ✅ sim · ✅ board |
| Game reset / system reset | New Game resets only the game (sensors and display keep running) · CPU RESET resets the whole system | M1, `reset_sync` | ✅ sim · ✅ board |
| Fast-forward | Hold BTNU to run game time 20× faster (lets the grader reach the ICU quickly) | `clock_tick_gen` | ✅ sim · ✅ board |

✅ sim = testbench passes · ✅ board = tested on the real board

## Repository layout

```
rtl/
  include/        sensepet_defs.vh (shared constants), sensepet_config.vh (stub on/off)
  sensepet_top.v  top level (wiring only)
  common/         clock_tick_gen, reset_sync, sensor_mux
  m1_game/        game_core, game_fsm, stat_engine, icu_logic, emotion_logic, sfx_ctrl   (Karnsinee)
  m2_video/       video_top, vga_sync, renderer, sprite/font ROM, mem/                  (Kanyapetch)
  m3_io/          input_conditioner, btn_debounce, seg7_driver, bin2bcd, pwm_audio      (Rinrada)
  m4_temp_led/    temp_sensor (= i2c_temp_ctrl + temp_classifier), rgb_led_driver       (Varakron)
  m5_accel_rand/  accel_sensor (= spi_accel_ctrl + shake_classifier),
                  icu_expr_gen + lfsr16                                                 (Warattaya)
  stubs/          game_core_stub, icu_expr_gen_stub (for testing before the real modules were ready)
sim/              testbenches, one folder per member, + run.sh
tests/            Python / JavaScript checks for the M2 preview and video interface
tools/            Python tools: sprite/font ROM generator, scene generator, VGA frame renderer, preview server
preview/          browser preview of the game screens (M2)
constraints/      sensepet.xdc (board pins)
scripts/          create_project.tcl (creates the Vivado project automatically)
bitstreams/       bitstreams that passed on the board (named by date)
docs/             problem logs and test reports for each member
```

## How to build (Vivado)

Requires Vivado 2024.2 (ML Standard, free edition, supports Artix-7).

1. Clone the repo: `git clone https://github.com/megasama/sensepet.git`
2. Open Vivado → **Tcl Console** → `cd <repo folder>` → `source scripts/create_project.tcl`
   (or from a terminal: `vivado -mode batch -source scripts/create_project.tcl`)
3. Before building, check that every stub in `rtl/include/sensepet_config.vh` is turned off (each `` `define STUB_ `` line starts with `//`).
4. **Generate Bitstream** → **Open Hardware Manager** → **Open Target / Auto Connect** → **Program Device**

Never commit the `vivado/` or `build/` folders (`.gitignore` already excludes them); always recreate the project with the script.
If the board or a computer has problems on demo day, program the latest `.bit` file in `bitstreams/` directly.

## How to run simulation

Requires [Icarus Verilog](https://steveicarus.github.io/iverilog/) (`iverilog`, `vvp`), or use the Vivado Simulator instead
(Add Sources → Simulation Sources → Run Behavioral Simulation).

- macOS: `brew install icarus-verilog` · Windows: install Icarus, then run from Git Bash (or use `TEST_RTL.bat`)

Run from the top folder of the repo:

```bash
bash sim/run.sh sim/common/tb_top_smoke.v               # check that the whole project compiles and runs
bash sim/run.sh sim/m5_accel_rand/tb_icu_expr_gen.v      # run a single testbench
bash sim/run.sh sim/m2_video/tb_frame_dump.v +state=2   # save one VGA frame as build/frame.ppm
STUB="STUB_GAME_CORE" bash sim/run.sh sim/common/tb_top_smoke.v   # run with a stub turned on
```

- Every testbench prints `PASS: <name>` when it passes, or `FAIL: ...` with the point that failed.
- Waveform files (`.vcd`) are written to `build/`. Open them with GTKWave: `gtkwave build/<tb name>.vcd`

## Python tools and web preview

Python 3 is used alongside Verilog to:

- **Convert the character art into sprite and font ROMs** — `tools/make_assets.py` draws the 32×32 indexed sprites and 8×8 glyphs and writes the `.mem` files in `rtl/m2_video/mem/` (needs Pillow only when regenerating assets).
- **Generate the screen layout** — `tools/make_scene.py` is the single layout source; it emits synthesizable Verilog and the matching browser canvas code, so both use the same coordinates, palette and ROMs.
- **Preview the game in a browser** — open `preview/standalone.html` (or run `START_PREVIEW.bat`) to click through the screens with a mock game model. `tools/build_preview.py` rebuilds the standalone file.
- **Simulate the VGA output from Verilog** — `tools/run_sim.py frame` runs the real RTL in Icarus Verilog and converts the captured 640×480 frame to PNG. `tools/serve_preview.py` (`START_RTL_PREVIEW.bat`) serves the preview on localhost and can show real RTL frames next to the mock; `tools/render_matrix.py` renders every state × emotion × color combination.
- **Test automatically** — `tests/check_contract.py` checks that the `video_top` ports still match the team interface and that the ROMs are valid; `tests/mock_game.test.js` (Node.js) plays through the mock game; `tests/browser_preview_test.py` (Playwright) opens the preview and captures sample screenshots.

Details: `docs/kanyapetch/TEST_REPORT.md`.

## Testbenches

Results from running every testbench with Icarus Verilog 12 on 8 Dec 2026, with all member branches merged together: **21 / 21 PASS**.

| Testbench | Owner | What it checks | Result |
|---|---|---|---|
| `sim/common/tb_top_smoke.v` | Karnsinee | Top level compiles and runs 2,000 cycles with all real modules | PASS |
| `sim/common/tb_clock_tick_gen.v` | Karnsinee | Timing ticks arrive at the right rate (example of a self-checking testbench) | PASS |
| `sim/m1_game/tb_stat_engine.v` | Karnsinee | Decay rates, limits at 0 and 100, Feed at 95 gives 100, decay and Feed in the same cycle, slower Hunger decay while asleep, hot, shake, revive, age | PASS |
| `sim/m1_game/tb_icu_logic.v` | Karnsinee | Countdown start/stop/zero, entering the ICU when a stat hits 0, 3 ICU rounds, every 1/2/3-variable expression form, switches outside the expression are ignored, timeout if `icu_expr_gen` never sends ready | PASS |
| `sim/m1_game/tb_emotion_logic.v` | Karnsinee | Every combination of conditions (32 combos × 2 modes) gives the highest-priority emotion | PASS |
| `sim/m1_game/tb_game_core.v` | Karnsinee | Full game: TITLE → name/color → Feed/Play/Medicine/color → shake L1/L2/L3 → hot → Lights Off and shake awake → auto-sleep and shake up to 80 → countdown → ICU survive → ICU while asleep → wrong answer → DEAD → New Game | PASS |
| `sim/m2_video/tb_vga_sync.v` | Kanyapetch | 800 pixels per line, 525 lines per frame, 96 / 2 sync pulses, 640×480 active area | PASS |
| `sim/m2_video/tb_frame_dump.v` | Kanyapetch | Saves one frame to `build/frame.ppm` and checks sync and blanking | PASS |
| `sim/m3_io/tb_btn_debounce.v` | Rinrada | 5 bounces within 5 ms give a single `btn_pulse`; holding the button keeps `btn_level` high | PASS |
| `sim/m3_io/tb_input_conditioner.v` | Rinrada | 5 buttons + synchronizers for 16 switches | PASS |
| `sim/m3_io/tb_bin2bcd.v` | Rinrada | Converts every number 0–9999 to BCD | PASS |
| `sim/m3_io/tb_seg7_driver.v` | Rinrada | Scans all 8 digits, digits in the right place, countdown mode, never two digits on at once | PASS |
| `sim/m3_io/tb_pwm_audio.v` | Rinrada | At least 2 tone frequencies, heartbeat/warning on and off, short sounds can interrupt | PASS |
| `sim/m4_temp_led/tb_i2c_temp_ctrl.v` | Varakron | Fake ADT7420 at address 0x4B sends 25.0 °C → `temp_raw` = 400; −1.0 °C → −16; START/STOP and ACK/NACK; a missing chip sets `i2c_error` and the controller recovers when it returns | PASS |
| `sim/m4_temp_led/tb_temp_classifier.v` | Varakron | Baseline from the first 8 readings; every Warm/Hot/hysteresis edge, computed from the thresholds in `sensepet_defs.vh`; `i2c_error` forces Normal; baseline drift; negative temperatures | PASS |
| `sim/m4_temp_led/tb_rgb_led_driver.v` | Varakron | All 16 rows of the LD16/LD17 color table, each channel at its own PWM duty (R 64, G 16, B 24 /256) | PASS |
| `sim/m4_temp_led/tb_temp_sensor.v` | Varakron | Whole temperature chain with the fake chip: finger → Warm → Hot → cooling inside the hysteresis → still Hot → release → Normal; unplugged chip → error, level Normal | PASS |
| `sim/m5_accel_rand/tb_spi_accel_ctrl.v` | Warattaya | Fake ADXL362: init in the right order, DEVID 0xAD → `accel_ok`, X/Y/Z = 100/−50/1000 read correctly (including negatives), read every 10 ms, SCLK 1 MHz, wrong DEVID → stays off and retries | PASS |
| `sim/m5_accel_rand/tb_shake_classifier.v` | Warattaya | Still / light vibration / table knock give no event; light/medium/strong shakes → Level 1/2/3; `shake_amt` 5–20; continuous shaking gives events ≥ 300 ms apart; values above 4095 do not overflow | PASS |
| `sim/m5_accel_rand/tb_lfsr16.v` | Warattaya | LFSR cycles through all 65,535 states and is never 0 | PASS |
| `sim/m5_accel_rand/tb_icu_expr_gen.v` | Warattaya | 1,000 random puzzles: 1–3 different switches, AND/OR only, every puzzle is solvable, outputs hold until a new puzzle is requested | PASS |

## How to play

### Buttons

| Screen | BTNL / BTNR | BTNU / BTND | BTNC |
|---|---|---|---|
| TITLE | — | — | Start |
| Naming | Move to the letter to edit | Change the letter up/down (space, A–Z) | Go to color selection |
| Color | Change color | — | Start the game |
| Awake | Move through the menu | **Hold BTNU = fast-forward** | Do the menu action (Feed / Play / Medicine / Lights Off / Color) |
| Asleep | Move through the menu (Feed and Play are disabled) | Hold BTNU = fast-forward | Medicine still works |
| ICU | — | — | Submit answer |
| DEAD | — | — | New Game |

The red **CPU RESET** button resets the whole system.

### Sensors

- **Shake the board** (hold it firmly and mind the USB/VGA cables): light = the pet looks up · medium = it jumps and Happiness rises · strong = it gets dizzy and Happiness and Health drop · while asleep, a medium or stronger shake wakes it up.
- **Hold a finger on the temperature sensor** (the ADT7420 chip on the board): Warm → Hot, the pet sweats and Happiness drops; let go and it returns to normal. Before testing or a demo, leave the board on for 5–10 minutes and then press CPU RESET, so the board's own warm-up is not read as Warm/Hot.

### ICU

When any stat reaches 0 or the countdown runs out, the screen shows a puzzle such as `SW3 AND SW7 = 1`.
Set the switches so the expression gives the requested value, then press BTNC (only the switches in the puzzle count). Solve 3 puzzles.

> [!TIP]
> **Quick way to solve any ICU puzzle**
>
> Puzzles use only **AND** / **OR**, so:
> - Target **= 1** → turn **ON** every switch in the puzzle
> - Target **= 0** → turn **OFF** every switch in the puzzle

### Board indicators

| Part | Meaning |
|---|---|
| 7-segment | Pet age (days) · during a crisis, the seconds left |
| LD16 | Emotion: green Happy · yellow Hungry · magenta Sick · cyan Dizzy (off while asleep) |
| LD17 | Special state: blinking red = crisis/countdown · blue = asleep · white = ICU |

### Debug mode (outside the ICU)

Outside the ICU the switches do not affect the game, so they are used to show internal values (inside the ICU debug mode turns off and `LED[15:0]` shows which switches are on).

| `SW[2:0]` | Left 4 digits of the 7-segment (hex) |
|---|---|
| 0 | Off |
| 1 | `temp_raw` (÷16 = °C) |
| 2 | `temp_baseline` |
| 3 | `shake_mag` (latest shake strength, for tuning thresholds) |
| 4 | `accel_x` |
| 5 | Hunger and Happiness (2 digits each) |
| 6 | Health and game_state |
| 7 | Status: i2c_error, accel_ok, baseline_ready, fake_en |

| LED | Meaning | LED | Meaning |
|---|---|---|---|
| `LED[1:0]` | temp_level | `LED[7]` | fast_mode |
| `LED[3:2]` | shake_level | `LED[10:8]` | game_state |
| `LED[4]` | baseline_ready | `LED[13:11]` | emotion |
| `LED[5]` | accel_ok | `LED[14]` | critical_active |
| `LED[6]` | i2c_error | `LED[15]` | fake_en |

**Fake sensors (backup plan for demo day):** turn on `SW15` (outside the ICU) → `SW[14:13]` = temperature level (0 Normal, 1 Warm, 2–3 Hot),
`SW[12:11]` = shake level, sent every 0.5 s until switched off.

**Stubs (for developers):** turn on in `rtl/include/sensepet_config.vh` — `STUB_GAME_CORE` (fake game controlled by switches, for testing display/sound/LEDs),
`STUB_ICU_EXPR` (4 fixed ICU puzzles). All stubs must be off before committing to `main`.

## References and third-party code

- Digilent, *Nexys A7 Reference Manual* — https://digilent.com/reference/programmable-logic/nexys-a7/reference-manual (temperature sensor pins and pull-ups, RGB LEDs LD16/LD17)
- Digilent, `Nexys-A7-100T-Master.xdc` — https://github.com/Digilent/digilent-xdc (template for `constraints/sensepet.xdc`)
- Analog Devices, *ADT7420 datasheet* (I2C temperature sensor) — https://www.analog.com/media/en/technical-documentation/data-sheets/ADT7420.pdf — address 0x4B, temperature register 0x00, 13-bit format and the repeated-START read sequence used in `i2c_temp_ctrl`. SensePet only reads the temperature register in the default 13-bit mode and does not configure the chip.
- NXP, *UM10204 I2C-bus specification and user manual* — https://www.nxp.com/docs/en/user-guide/UM10204.pdf — START/STOP conditions, ACK/NACK and standard-mode (100 kHz) timing. SensePet uses its own 4-phase bit FSM with no clock stretching or multi-master support.
- Analog Devices, *ADXL362 datasheet* (SPI accelerometer) — commands 0x0A/0x0B and registers DEVID, FILTER_CTL, POWER_CTL, XDATA used in `spi_accel_ctrl`
- 16-bit Galois LFSR, polynomial x¹⁶ + x¹⁴ + x¹³ + x¹¹ + 1 (taps `0xB400`) — Wikipedia, *Linear-feedback shift register*; used in `lfsr16`
- https://github.com/agg23/fpga-tamagotchi
- https://github.com/agg23/tamagotchi-disassembled
- https://fabianalvarez.dev/posts/tamagotchi/
