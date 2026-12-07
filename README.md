# SensePet — A Digital Pet That Senses the Real World

CPE222 Digital Electronics and Logic Design — Final Project, Group 6
Board: Digilent Nexys A7-100T (`xc7a100tcsg324-1`) · Language: Verilog · Display: VGA 640×480 @ 60 Hz

SensePet เป็นเกมเลี้ยงสัตว์แบบ Tamagotchi ที่เขียนด้วย Verilog ทั้งหมด แสดงผลบนจอ VGA
จุดต่างจากโปรเจกต์ Tamagotchi ทั่วไปคือ สัตว์เลี้ยงรับรู้โลกจริงผ่านเซนเซอร์บนบอร์ด
(เขย่าบอร์ดด้วย accelerometer, จับเซนเซอร์อุณหภูมิให้ร้อน) และเมื่อใกล้ตาย ผู้เล่นต้องช่วยชีวิต
ด้วยการแก้โจทย์ตรรกะ Boolean ด้วยสวิตช์ 16 ตัว

> ⏳ = ส่วนที่รอผลจริงจากสมาชิก (ระบุชื่อคนที่ต้องส่งไว้แล้ว) — ต้องเติมให้ครบก่อนส่งงาน

## Team

| # | Name | Student ID | Part |
|---|------|-----------|------|
| M1 | Karnsinee Nikrotamethanee | 68070503412 | Game FSM, stats, sleep, ICU logic, emotion priority, reset, top-level (lead) |
| M2 | Kanyapetch Suttadumrong | 68070503411 | VGA, sprites, text, UI and ICU screen |
| M3 | Rinrada Dejsuwannachai | 68070503490 | Buttons, 7-segment, PWM audio |
| M4 | Varakron Vimolgarnjana | 68070503452 | Temperature sensor (I2C), RGB LEDs |
| M5 | Warattaya Lekma | 68070503480 | Accelerometer (SPI), ICU random expressions, testbenches, README |

## Features

| Feature | รายละเอียด | โมดูล | สถานะ |
|---|---|---|---|
| ค่าพลัง 3 ตัว | Hunger / Happiness / Health (0–100) ลดตามเวลา, Health ลดเมื่อหิวหรือไม่มีความสุขมาก | `game_core` (M1) | ⏳ M1 |
| เมนูดูแล | Feed (+20 Hunger), Play (+15 Happiness), Medicine (+25 Health), Lights Off, เปลี่ยนสี — มี animation + เสียง | M1, M2, M3 | ⏳ M1 |
| ตั้งชื่อและเลือกสี | ตั้งชื่อ 6 ตัวอักษร (A–Z) และเลือกสี 4 แบบตอนเริ่มเกม | M1, M2 | ⏳ M1 |
| อารมณ์ 5 แบบ | Sick > Dizzy > Hungry > Sleepy > Happy (เรียงตามความสำคัญ) เปลี่ยน sprite และสี LD16 | M1, M2, M4 | ⏳ M1, M4 |
| เขย่า 3 ระดับ (SPI) | ต่ำกว่า Level 1 ไม่นับ (กันโต๊ะสั่น) · L1 สัตว์หันมามอง · L2 กระโดด Happiness +5..20 ตามแรง · L3 มึน Happiness −10, Health −5 | `accel_sensor` (M5) | ✅ sim · ⏳ บอร์ด |
| อุณหภูมิ 3 ระดับ (I2C) | เก็บค่า baseline ตอนเปิดเครื่อง · Warm ≥ +1.5 °C · Hot ≥ +3 °C (เหงื่อออก Happiness ลด) | `temp_sensor` (M4) | ⏳ M4 |
| หลับ / ตื่น | หลับเองเมื่อ Happiness ≤ 25 ตื่นเมื่อเขย่าจน ≥ 80 · Lights Off ตื่นเมื่อเขย่า Level 2+ · ระหว่างหลับ LD17 สีน้ำเงิน | M1 | ⏳ M1 |
| นับถอยหลังวิกฤต | ค่าใดเข้า 1–19 → นับถอยหลัง 30 วินาทีบน 7-seg + เสียงเตือน + LD17 กะพริบแดง | M1, M3, M4 | ⏳ M1 |
| ICU mini-game | โจทย์สุ่มด้วย LFSR 1–3 สวิตช์ ใช้ **AND / OR** 3 ข้อ · ถูกหมดรอด (ค่าที่ต่ำกว่า 50 ดันเป็น 50) · ผิดข้อเดียวตาย · มีเสียงหัวใจ | `icu_expr_gen` (M5), M1 | ✅ sim (ตัวสุ่ม) · ⏳ M1 |
| จอ VGA | หน้า Title, ตั้งชื่อ, เกมหลัก, ICU, Dead · sprite 5 อารมณ์ × 4 สี · แถบพลัง | `video_top` (M2) | ✅ sim |
| 7-segment / เสียง | อายุสัตว์เลี้ยง หรือเวลานับถอยหลัง · เสียง PWM ตามเหตุการณ์ | `seg7_driver`, `pwm_audio` (M3) | ✅ sim |
| Game Reset / System Reset | New Game รีเซ็ตเฉพาะเกม (เซนเซอร์และจอทำงานต่อ) · ปุ่ม CPU RESET รีเซ็ตทั้งระบบ | M1, `reset_sync` | ⏳ M1 |
| เร่งเวลา | กด BTNU ค้าง เวลาในเกมเดินเร็วขึ้น 20 เท่า (ไว้ให้ผู้ตรวจไปถึง ICU ได้เร็ว) | `clock_tick_gen` | ✅ sim |

✅ sim = testbench ผ่านแล้ว · ✅ บอร์ด = ทดสอบบนบอร์ดจริงผ่านแล้ว

## Repository layout

```
rtl/
  include/        sensepet_defs.vh (ค่าคงที่กลาง), sensepet_config.vh (เปิด/ปิด stub)
  sensepet_top.v  top-level (ต่อสายอย่างเดียว)
  common/         clock_tick_gen, reset_sync, sensor_mux
  m1_game/        game_core + submodules                       (Karnsinee)
  m2_video/       video_top, vga_sync, renderer, sprite/font ROM, mem/   (Kanyapetch)
  m3_io/          input_conditioner, btn_debounce, seg7_driver, bin2bcd, pwm_audio   (Rinrada)
  m4_temp_led/    temp_sensor, rgb_led_driver                  (Varakron)
  m5_accel_rand/  accel_sensor (= spi_accel_ctrl + shake_classifier),
                  icu_expr_gen + lfsr16                        (Warattaya)
  stubs/          game_core_stub, icu_expr_gen_stub (ใช้ทดสอบก่อนของจริงเสร็จ)
sim/              testbench แยกโฟลเดอร์ตามคน + run.sh
constraints/      sensepet.xdc (ขาของบอร์ด)
scripts/          create_project.tcl (สร้างโปรเจกต์ Vivado อัตโนมัติ)
bitstreams/       bitstream ที่เทสผ่านบนบอร์ดแล้ว (ตั้งชื่อตามวันที่)
docs/             รูป, problem log และรายงานทดสอบของแต่ละคน
preview/          ตัวอย่างหน้าจอแบบเปิดใน browser (M2)
```

## How to build (Vivado)

ต้องมี: Vivado ⏳ (เวอร์ชันที่ใช้จริง — รอ Karnsinee) รุ่น ML Standard (ฟรี) ที่รองรับ Artix-7

1. Clone repo: `git clone https://github.com/megasama/sensepet.git`
2. เปิด Vivado → **Tcl Console** → `cd <โฟลเดอร์ repo>` → `source scripts/create_project.tcl`
   (หรือใน Terminal: `vivado -mode batch -source scripts/create_project.tcl`)
3. ก่อน build ตรวจว่า `rtl/include/sensepet_config.vh` ปิด stub ทุกตัว (มี `//` หน้า `` `define STUB_ ``)
4. **Generate Bitstream** → **Open Hardware Manager** → **Open Target / Auto Connect** → **Program Device**

ห้าม commit โฟลเดอร์ `vivado/` และ `build/` (มี `.gitignore` กันไว้แล้ว) — สร้างโปรเจกต์ใหม่ด้วยสคริปต์เสมอ
ถ้าบอร์ดหรือเครื่องมีปัญหาวัน demo ใช้ไฟล์ `.bit` ล่าสุดใน `bitstreams/` program ได้ทันที

## How to run simulation

ต้องมี [Icarus Verilog](https://steveicarus.github.io/iverilog/) (`iverilog`, `vvp`) หรือใช้ Vivado Simulator แทน
(Add Sources → Simulation Sources → Run Behavioral Simulation)

- macOS: `brew install icarus-verilog` · Windows: ติดตั้ง Icarus แล้วรันผ่าน Git Bash

รันจากโฟลเดอร์บนสุดของ repo:

```bash
bash sim/run.sh sim/common/tb_top_smoke.v               # เช็คว่าทั้งโปรเจกต์ compile และรันได้
bash sim/run.sh sim/m5_accel_rand/tb_icu_expr_gen.v      # รัน testbench ตัวเดียว
bash sim/run.sh sim/m2_video/tb_frame_dump.v +state=2   # เซฟภาพหน้าจอเป็น build/frame.ppm
STUB="STUB_GAME_CORE" bash sim/run.sh sim/common/tb_top_smoke.v   # รันโดยเปิด stub
```

- testbench ทุกตัวพิมพ์ `PASS: <ชื่อ>` เมื่อผ่าน หรือ `FAIL: ...` บอกจุดที่ผิด
- ไฟล์คลื่นสัญญาณ (`.vcd`) อยู่ใน `build/` เปิดดูด้วย GTKWave: `gtkwave build/<ชื่อ tb>.vcd`

## Testbenches

ผลจากการรันด้วย Icarus Verilog 12/13 วันที่ 7 ธ.ค. 2026 (⏳ = ยังไม่มีไฟล์ testbench ใน repo)

| Testbench | เจ้าของ | ทดสอบอะไร | ผล |
|---|---|---|---|
| `sim/common/tb_top_smoke.v` | Karnsinee | top-level compile และรันได้ 2000 cycle กับโมดูลทั้งหมด | PASS |
| `sim/common/tb_clock_tick_gen.v` | Karnsinee | tick ต่างๆ ออกถูกจังหวะ (ตัวอย่าง testbench แบบตรวจเอง) | PASS |
| `sim/m1_game/tb_stat_engine.v` | Karnsinee | ค่าลดตามเวลา, ไม่ต่ำกว่า 0 ไม่เกิน 100, Feed ตอน 95 ได้ 100, ตอนหลับ Hunger ลดช้าลง, revive | ⏳ |
| `sim/m1_game/tb_icu_logic.v` | Karnsinee | countdown เริ่ม/หยุด, เข้า ICU ตอน 0, ถูก 3 ข้อรอด, ผิดข้อเดียวตาย, ตรวจโจทย์ 1/2/3 ตัวแปร | ⏳ |
| `sim/m1_game/tb_emotion_logic.v` | Karnsinee | หลายอารมณ์พร้อมกันได้ตัวที่สำคัญกว่า | ⏳ |
| `sim/m1_game/tb_game_core.v` | Karnsinee | เล่นทั้งเกม TITLE → DEAD → New Game, Lights Off แล้วเขย่าตื่น, หลับเองแล้วเขย่าจน 80 ตื่น, หลับอยู่แล้วเข้า ICU ตรง | ⏳ |
| `sim/m2_video/tb_vga_sync.v` | Kanyapetch | 1 บรรทัด 800 pixel, 1 frame 525 บรรทัด, sync 96 / 2, พื้นที่ภาพ 640×480 | PASS |
| `sim/m2_video/tb_frame_dump.v` | Kanyapetch | เซฟภาพ 1 frame เป็น `build/frame.ppm` เช็ค sync และ blanking | PASS |
| `sim/m3_io/tb_btn_debounce.v` | Rinrada | ปุ่มเด้ง 5 ครั้งใน 5 ms ได้ `btn_pulse` ครั้งเดียว, กดค้าง `btn_level` ค้าง | PASS |
| `sim/m3_io/tb_input_conditioner.v` | Rinrada | ปุ่ม 5 ตัว + synchronizer สวิตช์ 16 ตัว | PASS |
| `sim/m3_io/tb_bin2bcd.v` | Rinrada | แปลงเลข 0–9999 เป็น BCD (ไล่ครบทุกค่า) | PASS |
| `sim/m3_io/tb_seg7_driver.v` | Rinrada | สแกนครบ 8 หลัก, เลขถูกหลัก, โหมดนับถอยหลัง, ไม่มี 2 หลักติดพร้อมกัน | PASS |
| `sim/m3_io/tb_pwm_audio.v` | Rinrada | ความถี่เสียงอย่างน้อย 2 แบบ, heartbeat/warn เปิดปิดได้, เสียงสั้นแทรกได้ | PASS |
| `sim/m4_temp_led/tb_i2c_temp_ctrl.v` | Varakron | ชิป ADT7420 ปลอมตอบ address 0x4B ส่ง 25.0 °C → `temp_raw` = 400, กรณีชิปไม่ตอบ | ⏳ |
| `sim/m4_temp_led/tb_temp_classifier.v` | Varakron | baseline จาก 8 ค่าแรก, +30 → Warm, +50 → Hot, ลดเหลือ +45 ยัง Hot (hysteresis), +35 → Warm | ⏳ |
| `sim/m4_temp_led/tb_rgb_led_driver.v` | Varakron | สี LD16/LD17 ครบทุกแถวของตารางสี | ⏳ |
| `sim/m5_accel_rand/tb_spi_accel_ctrl.v` | Warattaya | ชิป ADXL362 ปลอม: init ถูกลำดับ, DEVID 0xAD → `accel_ok`, X/Y/Z = 100/−50/1000 ถูก (รวมค่าติดลบ), อ่านทุก 10 ms, SCLK 1 MHz, DEVID ผิด → ไม่ทำงานและลองใหม่ | PASS |
| `sim/m5_accel_rand/tb_shake_classifier.v` | Warattaya | นิ่ง/สั่นเบา/เคาะโต๊ะไม่มี event, เขย่าเบา/กลาง/แรง → Level 1/2/3, `shake_amt` 5–20, เขย่าต่อเนื่อง event ห่าง ≥ 300 ms, ค่าเกิน 4095 ไม่ล้น | PASS |
| `sim/m5_accel_rand/tb_lfsr16.v` | Warattaya | LFSR วนครบ 65,535 ค่าและไม่เคยเป็น 0 | PASS |
| `sim/m5_accel_rand/tb_icu_expr_gen.v` | Warattaya | สุ่ม 1,000 โจทย์: 1–3 สวิตช์ไม่ซ้ำกัน, AND/OR เท่านั้น, ทุกโจทย์มีคำตอบ, ค่าค้างจนขอโจทย์ใหม่ | PASS |

นอกจาก testbench ยังมีการทดสอบส่วน preview ของ M2 (`tests/check_contract.py`, `tests/mock_game.test.js`) — รายละเอียดใน `docs/kanyapetch/TEST_REPORT.md`

## How to play

### ปุ่ม

| หน้า | BTNL / BTNR | BTNU / BTND | BTNC |
|---|---|---|---|
| TITLE | — | — | เริ่มเกม |
| ตั้งชื่อ | เลื่อนตัวอักษรที่จะแก้ | เปลี่ยนตัวอักษรขึ้น/ลง (เว้นวรรค, A–Z) | ไปหน้าเลือกสี |
| เลือกสี | เปลี่ยนสี | — | เริ่มเกม |
| เล่นปกติ (AWAKE) | เลื่อนเมนู | **BTNU ค้าง = เร่งเวลา** | ทำตามเมนู (Feed / Play / Medicine / Lights Off / Color) |
| หลับ (SLEEP) | เลื่อนเมนู (Feed, Play ใช้ไม่ได้) | BTNU ค้าง = เร่งเวลา | Medicine ได้ |
| ICU | — | — | ส่งคำตอบ |
| DEAD | — | — | New Game |

ปุ่ม **CPU RESET** (สีแดง) = รีเซ็ตทั้งระบบ

### เซนเซอร์

- **เขย่าบอร์ด** (จับบอร์ดให้แน่น ระวังสาย USB/VGA): เบา = สัตว์หันมามอง · กลาง = กระโดด Happiness เพิ่ม · แรง = มึน Happiness และ Health ลด · ตอนหลับ เขย่าระดับกลางขึ้นไปเพื่อปลุก
- **จับเซนเซอร์อุณหภูมิ** ค้างไว้ (ชิป ADT7420 บนบอร์ด): Warm → Hot สัตว์เหงื่อออก Happiness ลด ปล่อยแล้วกลับปกติ

### ICU

เมื่อค่าใดถึง 0 หรือนับถอยหลังหมดเวลา จอจะขึ้นโจทย์ เช่น `SW3 AND SW7 = 1`
ตั้งสวิตช์ให้โจทย์ได้ค่าตามที่ขอ แล้วกด BTNC (ดูเฉพาะสวิตช์ในโจทย์) ทำ 3 ข้อ

> เคล็ดลับ: โจทย์มีแค่ AND/OR — ถ้าต้องได้ 1 ให้เปิดทุกสวิตช์ในโจทย์ ถ้าต้องได้ 0 ให้ปิดทุกสวิตช์ในโจทย์

### สถานะบนบอร์ด

| ส่วน | ความหมาย |
|---|---|
| 7-segment | อายุสัตว์เลี้ยง (วัน) · ช่วงวิกฤตแสดงวินาทีที่เหลือ |
| LD16 | อารมณ์: เขียว Happy · เหลือง Hungry · ม่วงแดง Sick · ฟ้า Dizzy (ดับตอนหลับ) |
| LD17 | สถานะพิเศษ: แดงกะพริบ วิกฤต/นับถอยหลัง · น้ำเงิน หลับ · ขาว ICU |

### โหมด debug (นอกหน้า ICU)

นอก ICU สวิตช์ไม่มีผลกับเกม จึงใช้ดูค่าภายในได้ (ใน ICU ปิดเองทั้งหมด และ `LED[15:0]` แสดงสวิตช์ที่เปิด)

| `SW[2:0]` | 7-segment 4 หลักซ้าย (ฐาน 16) |
|---|---|
| 0 | ดับ |
| 1 | `temp_raw` (หาร 16 = °C) |
| 2 | `temp_baseline` |
| 3 | `shake_mag` (แรงเขย่าล่าสุด ไว้จูน threshold) |
| 4 | `accel_x` |
| 5 | Hunger และ Happiness (2 หลักต่อค่า) |
| 6 | Health และ game_state |
| 7 | สถานะ: i2c_error, accel_ok, baseline_ready, fake_en |

| LED | ความหมาย | LED | ความหมาย |
|---|---|---|---|
| `LED[1:0]` | temp_level | `LED[7]` | fast_mode |
| `LED[3:2]` | shake_level | `LED[10:8]` | game_state |
| `LED[4]` | baseline_ready | `LED[13:11]` | emotion |
| `LED[5]` | accel_ok | `LED[14]` | critical_active |
| `LED[6]` | i2c_error | `LED[15]` | fake_en |

**Sensor ปลอม (แผนสำรองวัน demo):** เปิด `SW15` (นอก ICU) → `SW[14:13]` = ระดับอุณหภูมิ (0 Normal, 1 Warm, 2–3 Hot),
`SW[12:11]` = ระดับเขย่า ส่งการเขย่าทุก 0.5 วินาทีจนกว่าจะปิด

**Stub (สำหรับนักพัฒนา):** เปิดใน `rtl/include/sensepet_config.vh` — `STUB_GAME_CORE` (เกมปลอมคุมด้วยสวิตช์ ไว้ทดสอบจอ/เสียง/LED),
`STUB_ICU_EXPR` (โจทย์ ICU 4 ข้อตายตัว) — ต้องปิดทุกตัวก่อน commit เข้า main

## References and third-party code

- Digilent, *Nexys A7 Reference Manual*
- Digilent, `Nexys-A7-100T-Master.xdc` — https://github.com/Digilent/digilent-xdc (ต้นแบบของ `constraints/sensepet.xdc`)
- Analog Devices, *ADT7420 datasheet* (I2C temperature sensor) — ใช้ใน `temp_sensor`
- Analog Devices, *ADXL362 datasheet* (SPI accelerometer) — คำสั่ง 0x0A/0x0B, register DEVID, FILTER_CTL, POWER_CTL, XDATA ใช้ใน `spi_accel_ctrl`
- Galois LFSR 16 บิต พหุนาม x¹⁶ + x¹⁴ + x¹³ + x¹¹ + 1 (taps `0xB400`) — Wikipedia, *Linear-feedback shift register* ใช้ใน `lfsr16`
- https://github.com/agg23/fpga-tamagotchi
- https://github.com/agg23/tamagotchi-disassembled
- https://fabianalvarez.dev/posts/tamagotchi/

⏳ Varakron: รวมลิงก์ที่ทุกคนเปิดดูหรือใช้เพิ่ม พร้อมบอกว่าใช้ส่วนไหน และ SensePet ต่างจาก reference อย่างไร
