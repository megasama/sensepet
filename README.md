# SensePet — A Digital Pet That Senses the Real World

CPE222 Digital Electronics and Logic Design — Final Project, Group 6
Board: Digilent Nexys A7-100T · Language: Verilog · Display: VGA 640×480 @ 60 Hz

> README นี้เป็นโครงเริ่มต้น ผู้ดูแล: **Warattaya (M5)** เติมส่วนที่มี TODO ก่อนส่งงาน

## Team

| # | Name | Student ID | Part |
|---|------|-----------|------|
| M1 | Karnsinee Nikrotamethanee | 68070503412 | Game FSM, stats, sleep, ICU logic, emotion priority, reset, top-level (lead) |
| M2 | Kanyapetch Suttadumrong | 68070503411 | VGA, sprites, text, UI and ICU screen |
| M3 | Rinrada Dejsuwannachai | 68070503490 | Buttons, 7-segment, PWM audio |
| M4 | Varakron Vimolgarnjana | 68070503452 | Temperature sensor (I2C), RGB LEDs |
| M5 | Warattaya Lekma | 68070503480 | Accelerometer (SPI), ICU random expressions, testbenches, README |

## Features

TODO (M5): สรุปฟีเจอร์จาก proposal + สิ่งที่ทำได้จริง

## Repository layout

```
rtl/
  include/        sensepet_defs.vh (ค่าคงที่กลาง), sensepet_config.vh (เปิด/ปิด stub)
  sensepet_top.v  top-level (ต่อสายอย่างเดียว)
  common/         clock_tick_gen, reset_sync, sensor_mux
  m1_game/        game_core + submodules           (Karnsinee)
  m2_video/       video_top + submodules, mem/     (Kanyapetch)
  m3_io/          input_conditioner, seg7_driver, pwm_audio   (Rinrada)
  m4_temp_led/    temp_sensor, rgb_led_driver      (Varakron)
  m5_accel_rand/  accel_sensor, icu_expr_gen       (Warattaya)
  stubs/          game_core_stub, icu_expr_gen_stub (ใช้ทดสอบ)
sim/              testbench แยกโฟลเดอร์ตามคน + run.sh
constraints/      sensepet.xdc
scripts/          create_project.tcl
bitstreams/       bitstream ที่เทสผ่านบนบอร์ดแล้ว (ตั้งชื่อตามวันที่)
docs/             รูป/บันทึกสำหรับ report
```

## How to build (Vivado)

1. Clone repo
2. Vivado → Tcl Console → `cd <repo>` → `source scripts/create_project.tcl`
3. Generate Bitstream → Open Hardware Manager → Program Device

TODO (M5): ใส่เวอร์ชัน Vivado ที่ใช้จริง และภาพหน้าจอขั้นตอน

## How to run simulation

```bash
./sim/run.sh sim/common/tb_top_smoke.v            # เช็คว่าทั้งโปรเจกต์ compile ผ่าน
./sim/run.sh sim/m2_video/tb_frame_dump.v +state=2   # เซฟภาพหน้าจอเป็น build/frame.ppm
```

ต้องมี Icarus Verilog (`iverilog`) หรือใช้ Vivado Simulator แทนได้

TODO (M5): ตารางรายชื่อ testbench ทั้งหมด + ผลที่ได้

## How to play

TODO (M5): ปุ่ม/สวิตช์ที่ใช้, โหมดเร่งเวลา (กด BTNU ค้าง), โหมด debug (SW[2:0]), โหมด sensor ปลอม (SW15)

## References and third-party code

- Digilent Nexys A7 Reference Manual
- Digilent Nexys-A7-100T-Master.xdc — https://github.com/Digilent/digilent-xdc (ใช้เป็นต้นแบบ constraints/sensepet.xdc)
- Analog Devices ADT7420 datasheet (I2C temperature sensor)
- Analog Devices ADXL362 datasheet (SPI accelerometer)
- https://github.com/agg23/fpga-tamagotchi
- https://github.com/agg23/tamagotchi-disassembled
- https://fabianalvarez.dev/posts/tamagotchi/

TODO (ทุกคน): ถ้าใช้โค้ด/บทความอื่นเพิ่ม ให้ใส่ตรงนี้ พร้อมบอกว่าใช้ส่วนไหน และต่างจากเราอย่างไร
