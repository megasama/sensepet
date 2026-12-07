# M4 — Temperature sensor (I2C) and RGB LED

Owner: Varakron Vimolgarnjana · Branch: `m4-varakron`

## Modules

| File | What it does |
|---|---|
| `rtl/m4_temp_led/i2c_temp_ctrl.v` | I2C master at 100 kHz. Every 250 ms it reads the ADT7420 temperature register (address 0x4B, register 0x00) and outputs a 13-bit signed `temp_raw` (1 LSB = 1/16 °C). It sets `i2c_error` if the chip does not ACK and retries on the next poll. |
| `rtl/m4_temp_led/temp_classifier.v` | Averages the first 8 readings into `temp_baseline` and then classifies the reading as NORMAL, WARM (+1.5 °C) or HOT (+3.0 °C), with 0.5 °C hysteresis. While the level stays NORMAL, the baseline drifts 1 LSB toward the reading every 10 s. The output is NORMAL until the baseline is ready and whenever `i2c_error` is set. |
| `rtl/m4_temp_led/temp_sensor.v` | Wrapper that connects the two modules above. Ports are unchanged from the starter kit. |
| `rtl/m4_temp_led/rgb_led_driver.v` | Sets LD16 to the emotion colour and LD17 to the special-state colour, dimmed by an 8-bit PWM that is on while the counter is below 32 (12.5 % duty). Ports are unchanged. |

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
| `tb_temp_classifier` | `./sim/run.sh sim/m4_temp_led/tb_temp_classifier.v` | Baseline from the first 8 readings; +30 → WARM, +50 → HOT, +45 → still HOT, +35 → WARM; both hysteresis edges; `i2c_error` forces NORMAL; drift only while NORMAL; negative temperatures; CPU reset clears the baseline. | PASS |
| `tb_rgb_led_driver` | `./sim/run.sh sim/m4_temp_led/tb_rgb_led_driver.v` | 16 cases covering every row of the colour table, each checked for exactly 32/256 PWM duty. | PASS |
| `tb_temp_sensor` | `./sim/run.sh sim/m4_temp_led/tb_temp_sensor.v` | The whole chain with the fake chip: baseline → finger at 27 °C → WARM → 28.5 °C → HOT → release → NORMAL; chip unplugged → error, level NORMAL. | PASS |

Simulator: Icarus Verilog 12.0. `tb_top_smoke` also passes with these modules. Yosys `synth_xilinx` reports no errors or warnings (about 150 FFs and 34 CARRY4). This is a quick synthesis check, not a Vivado build.

The testbenches shorten the timing through parameters: `QUARTER` 250 → 5, `POLL_MS` 250 → 20, `DRIFT_MS` 10000 → 50. The top level uses the defaults, which are the real board timing.

## Board test plan (not done yet — needs the Nexys A7)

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

## References (Varakron collects everyone's links here)

| # | Source | What we used | How ours differs |
|---|---|---|---|
| 1 | Analog Devices, *ADT7420 datasheet* — https://www.analog.com/media/en/technical-documentation/data-sheets/ADT7420.pdf | Address 0x4B, temperature register 0x00, 13-bit format, read sequence with repeated START | We only read the temperature register in the default 13-bit mode and do not configure the chip |
| 2 | Digilent, *Nexys A7 Reference Manual* — https://digilent.com/reference/programmable-logic/nexys-a7/reference-manual | Temperature sensor pins (TMP_SCL/TMP_SDA, pull-ups) and the RGB LED (LD16/LD17) | — |
| 3 | NXP, *UM10204 I2C-bus specification* — https://www.nxp.com/docs/en/user-guide/UM10204.pdf | START/STOP conditions, ACK/NACK, timing in standard mode (100 kHz) | Our own 4-quarter bit FSM; no clock stretching or multi-master support |
| … | *(add teammates' links here: link, part used, difference)* | | |
