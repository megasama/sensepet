# M4 — Temperature sensor (I2C) and RGB LED

Owner: Varakron Vimolgarnjana · Branch: `m4-varakron`

## Modules

| File | What it does |
|---|---|
| `rtl/m4_temp_led/i2c_temp_ctrl.v` | I2C master at 100 kHz. Every 250 ms it reads the ADT7420 temperature register (address 0x4B, register 0x00) and outputs a 13-bit signed `temp_raw` (1 LSB = 1/16 °C). It sets `i2c_error` if the chip does not ACK and retries on the next poll. |
| `rtl/m4_temp_led/temp_classifier.v` | Averages the first 8 readings into `temp_baseline` and then classifies the reading as NORMAL, WARM (+1.5 °C) or HOT (+3.0 °C), with 0.5 °C hysteresis. While the level stays NORMAL, the baseline drifts 1 LSB toward the reading every 10 s. The output is NORMAL until the baseline is ready and whenever `i2c_error` is set. |
| `rtl/m4_temp_led/temp_sensor.v` | Wrapper that connects the two modules above. Ports are unchanged from the starter kit. |
| `rtl/m4_temp_led/rgb_led_driver.v` | Sets LD16 to the emotion colour and LD17 to the special-state colour, dimmed by an 8-bit PWM with a separate duty per channel (R 64/256, G 16/256, B 24/256) so mixed colours look right. Ports are unchanged. |

### I2C transaction (`i2c_temp_ctrl`)

```
START, 0x96 (0x4B+W), ACK, 0x00 (temp reg), ACK,
REPEATED START, 0x97 (0x4B+R), ACK,
MSB, master ACK, LSB, master NACK, STOP
temp_raw = {MSB, LSB} >>> 3
```

Each bit lasts 4 quarters of 250 clock cycles: q0 SCL low (SDA changes here only), q1 and q2 SCL high (SDA is sampled between them), q3 SCL low. The lines are open-drain, so the module only drives `scl_drive_low` and `sda_drive_low` and never drives a 1.

FSM states: `IDLE → START → BIT×9 (addr W) → BIT×9 (reg) → RSTART → BIT×9 (addr R) → BIT×9 (MSB) → BIT×9 (LSB) → STOP → IDLE`. A NACK on any written byte goes straight to `STOP` and sets `i2c_error`.

### Temperature levels (`temp_classifier`)

| From | Goes up when | Goes down when |
|---|---|---|
| NORMAL | delta ≥ 24 → WARM, delta ≥ 48 → HOT | — |
| WARM | delta ≥ 48 → HOT | delta < 16 → NORMAL |
| HOT | — | delta < 40 → WARM (or NORMAL if delta < 16) |

delta = `temp_raw - temp_baseline` in 1/16 °C. All thresholds come from `sensepet_defs.vh`.

### RGB LED colour table (`rgb_led_driver`)

| Situation | LD16 | LD17 |
|---|---|---|
| Awake: Happy / Hungry / Sick / Dizzy | green / yellow / magenta / cyan | off |
| Awake: Sleepy (not in the guide's table) | off | off |
| ST_SLEEP | off | blue |
| critical_active | emotion colour | red while `blink` = 1 |
| ST_ICU | emotion colour | white |
| TITLE / SETUP / DEAD | off | off |

LD17 priority: ICU white > critical blinking red > sleep blue > off. Sleep + critical shows blinking red.

## Testbenches (for the README)

Run each from the repo root:

| Testbench | Command | What it checks | Result |
|---|---|---|---|
| `tb_i2c_temp_ctrl` | `./sim/run.sh sim/m4_temp_led/tb_i2c_temp_ctrl.v` | A fake ADT7420 sends 0x0C 0x80, which must read as `temp_raw` = 400 (25.0 °C). Also checks −1.0 °C → −16, that the register pointer is 0x00, START/RSTART/STOP counts, master ACK/NACK, that a missing chip sets `i2c_error` = 1, and that the controller recovers when the chip returns. | PASS |
| `tb_temp_classifier` | `./sim/run.sh sim/m4_temp_led/tb_temp_classifier.v` | Baseline from the first 8 readings; every threshold edge computed from `sensepet_defs.vh` (W−1 NORMAL, W WARM, H HOT, H−Y still HOT, H−Y−1 WARM, W−Y still WARM, W−Y−1 NORMAL), so it still passes after the thresholds are tuned; `i2c_error` forces NORMAL; drift only while NORMAL; negative temperatures; CPU reset clears the baseline. | PASS |
| `tb_rgb_led_driver` | `./sim/run.sh sim/m4_temp_led/tb_rgb_led_driver.v` | 16 cases covering every row of the colour table, each channel checked for exactly its own PWM duty (`PWM_ON_R/G/B`). | PASS |
| `tb_temp_sensor` | `./sim/run.sh sim/m4_temp_led/tb_temp_sensor.v` | The whole chain with the fake chip: baseline → finger between W and H → WARM → above H → HOT → cooling inside hysteresis → still HOT → release → NORMAL; chip unplugged → error, level NORMAL. Thresholds come from `sensepet_defs.vh`. | PASS |

Simulator: Icarus Verilog 12.0. The temperature testbenches were also run with WARM/HOT/HYST = 8/16/4, 6/12/3 and 10/20/4: all PASS. `tb_top_smoke` also passes with these modules. Yosys `synth_xilinx` reports no errors or warnings (about 150 FFs and 34 CARRY4). This is a quick synthesis check, not a Vivado build.

The testbenches shorten the timing through parameters: `QUARTER` 250 → 5, `POLL_MS` 250 → 20, `DRIFT_MS` 10000 → 50. The top level uses the defaults, which are the real board timing.

## Board results (2026-12-08)

Final thresholds after tuning (M1 updated `sensepet_defs.vh`): `TEMP_WARM_DELTA` = 8 (+0.5 °C), `TEMP_HOT_DELTA` = 16 (+1.0 °C), `TEMP_HYST` = 4.

| Test | Result | Evidence (`docs/varakron/`) |
|---|---|---|
| A1 `i2c_error` = 0 (7-seg status `0110`, LED[6] off) | PASS — the ADT7420 ACKs | `board_A1A2_status_0110.jpg` |
| A2 `baseline_ready` = 1 (LED[4] on) | PASS | `board_A1A2_status_0110.jpg` |
| A3 raw value | PASS — `0216` = 33.4 °C on a warm board, `0193` = 25.2 °C on a cool board | `board_A3_raw_0216.jpg` |
| A4 baseline on 7-seg (`SW[2:0]=2`) | PASS — `01A9` during the finger test, `01BB` a few minutes later: drift followed the board warming up (+18 LSB ≈ 3 min of Normal at 1 LSB / 10 s) | `board_A4_baseline_01BB.jpg` |
| A5 no touch → Normal | PASS | — |
| A6 finger → Warm → Hot | PASS — baseline `01A9`; `01B8` (+15) = Warm, `01BD` (+20) = Hot | `board_A6_warm_01B8.jpg`, `board_A6_hot_01BD.jpg` |
| A7 release → Normal | PASS — `01AA` (+1) = Normal | `board_A7_normal_01AA.jpg` |
| A8 finger → Warm → Hot → release, repeated 3 times | PASS — same result each round (tested by the team) | `board_A6_*.jpg`, `board_A7_normal_01AA.jpg` |
| A9 CPU RESET re-takes the baseline | PASS | — |
| A10 10-minute drift log | DONE — 7 LSB (0.44 °C) range, see below | — |
| A6 with the original thresholds (24/48/8) | FAIL — finger only +11 (`01F2` → `01FD`) and +7 (`0193` → `019A`) | `board_finger_old_threshold_019A.jpg` |

The board warms itself to about 31–34 °C after running for a while, close to skin temperature, so a finger could not add the +1.5 °C (24 LSB) of the original WARM threshold. The thresholds were lowered to 8/16/4; the M4 RTL reads these defines, so no M4 code changed. Before the finger test or the demo, leave the board on for 5–10 minutes and then press CPU RESET. Otherwise the warm-up after power-on can read as a false Warm/Hot, because baseline drift only follows at 1 LSB per 10 s.

### A10 drift log (2026-12-08, board already running)

| Minute | 7-seg | LSB | °C |
|---|---|---|---|
| 1 | `01C5` | 453 | 28.31 |
| 2 | `01C5` | 453 | 28.31 |
| 3 | `01C6` | 454 | 28.38 |
| 4 | `01C7` | 455 | 28.44 |
| 5 | `01C7` | 455 | 28.44 |
| 6 | `01C7` | 455 | 28.44 |
| 7 | `01C7` | 455 | 28.44 |
| 8 | `01C8` | 456 | 28.50 |
| 9 | `01C4` | 452 | 28.25 |
| 10 | `01C1` | 449 | 28.06 |

Range 449–456 LSB = 7 LSB (0.44 °C) over 10 minutes, about 1 LSB per minute at most. Baseline drift tracking moves 1 LSB per 10 s, so it follows changes this slow easily. The 7 LSB spread is just below the WARM threshold (8), which is why drift tracking is needed to avoid a false Warm. This log was taken on a board that had already warmed up; a cold-start log would show the larger warm-up seen earlier (`01F2` → `021E`, +44 LSB).

### RGB LED results (2026-12-09, `STUB_GAME_CORE`, per-channel duty R 64 / G 16 / B 24)

| Test | Expected LD16 / LD17 | Result | Evidence (`docs/varakron/`) |
|---|---|---|---|
| B1 Awake Happy | green / off | PASS | `board_B1_happy_green.jpg` |
| B2 Awake Hungry | yellow / off | PASS | `board_B2_hungry_yellow.jpg` |
| B3 Awake Sick | magenta / off | PASS | `board_B3_sick_magenta.jpg` |
| B4 Awake Dizzy | cyan / off | PASS | `board_B4_dizzy_cyan.jpg` |
| B5 Awake Sleepy | off / off | PASS | `board_B5_sleepy_off.jpg` |
| B6 Sleep | off / blue | PASS | `board_B6_sleep_blue.jpg` |
| B7 Awake Sick + critical | magenta / blinking red | PASS | `board_B7_critical_red.jpg` |
| B8 Sleep + critical | off / blinking red (beats blue) | PASS | `board_B8_sleep_critical_red.jpg` |
| B9 ICU Hungry | yellow / white | PASS | `board_B9_icu_white.jpg` |
| B10 ICU + critical | yellow / white (beats red) | PASS | `board_B10_icu_critical_white.jpg` |
| B11 Title / Setup / Dead | off / off | PASS | `board_B11_title_off.jpg` |

With equal 32/256 duty, white looked light blue (first B9 attempt); after the per-channel duty fix, white and yellow read correctly. White still has a slight purple tint in photos; acceptable for the demo, and adjustable with `PWM_ON_R/G/B` if wanted.

## Board test plan (remaining: integration with the real game_core)

1. Debug display `SW[2:0]=7`: LED[6] `i2c_error` should be off and LED[4] `baseline_ready` on (after about 2 s).
2. `SW[2:0]=1` shows the raw value on the 7-seg. At a room temperature of 25 °C it should read about `0190`. `SW[2:0]=2` shows the baseline.
3. Hold a finger on the ADT7420. LED[1:0] should go Warm then Hot within about 30 s, and back to Normal after letting go. If Warm is never reached, send the readings to Karnsinee so she can tune `TEMP_WARM_DELTA`.
4. Note the raw value every minute for the first 10 minutes after power-on to measure drift (promised in the proposal).
5. Turn on `STUB_GAME_CORE` and step through SW[5:3] (emotion), SW[2:0] (state) and SW11 (critical). Check every colour on LD16/LD17 and that the brightness is comfortable.

## Problem log

| Date | Problem | Cause | Fix | Picture |
|---|---|---|---|---|
| 2026-12-07 | `tb_rgb_led_driver`: the first case gave LD16 = `xxx` | An `always @(*)` block whose input (`emotion`) is constant from time 0 never runs in the simulator | Rewrote the colour logic as a `function` + `assign`, which is evaluated at time 0 | — |
| 2026-12-07 | `tb_i2c_temp_ctrl` counted 2 STOPs in one transaction | The fake chip saw SDA go from X to 1 at reset as a STOP | Count START/STOP only after reset is released | — |
| 2026-12-07 | Fake chip sent the LSB with the wrong first bit (read 384 instead of 400) | The model used a `wire` that had not updated yet within the same time step | Index the chip registers directly in the model | — |
| 2026-12-08 | Finger on the ADT7420 never reached Warm | The board heats itself to 31–34 °C, close to skin temperature; the finger added only +0.7 °C (+11 LSB) vs the +1.5 °C threshold | M1 set thresholds to 8/16/4; temperature testbenches now read the thresholds from `sensepet_defs.vh`; retest PASS (Warm +15, Hot +20) | `board_finger_old_threshold_019A.jpg`, `board_A6_*.jpg` |
| 2026-12-08 | Reading rose from `01F2` to `021E` without a finger | Board still warming up after power-on; baseline drift (1 LSB / 10 s) is slower than the warm-up | Leave the board on 5–10 min, then CPU RESET before testing / demo | — |
| 2026-12-08 | B9/B10: LD17 white looked light blue (and mixed colours were off) | The green and blue dies of the board's RGB LED are much brighter than red; all three channels had the same 32/256 duty | Separate PWM duty per channel: R 64, G 16, B 24 (parameters `PWM_ON_R/G/B`); retest B1–B11 PASS | `board_B9_icu_white.jpg` |

## References (Varakron collects everyone's links here)

| # | Source | What we used | How ours differs |
|---|---|---|---|
| 1 | Analog Devices, *ADT7420 datasheet* — https://www.analog.com/media/en/technical-documentation/data-sheets/ADT7420.pdf | Address 0x4B, temperature register 0x00, 13-bit format, read sequence with repeated START | We only read the temperature register in the default 13-bit mode and do not configure the chip |
| 2 | Digilent, *Nexys A7 Reference Manual* — https://digilent.com/reference/programmable-logic/nexys-a7/reference-manual | Temperature sensor pins (TMP_SCL/TMP_SDA, pull-ups) and the RGB LED (LD16/LD17) | — |
| 3 | NXP, *UM10204 I2C-bus specification* — https://www.nxp.com/docs/en/user-guide/UM10204.pdf | START/STOP conditions, ACK/NACK, timing in standard mode (100 kHz) | Our own 4-quarter bit FSM; no clock stretching or multi-master support |
| … | *(add teammates' links here: link, part used, difference)* | | |
