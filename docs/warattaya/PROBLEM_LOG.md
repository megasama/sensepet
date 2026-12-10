# Problem log — M5 Warattaya

| วันที่ | ปัญหา | สาเหตุ | วิธีแก้ | รูป |
|---|---|---|---|---|
| 2026-12-07 | `tb_spi_accel_ctrl`: ชิปปลอมรับ byte คำสั่งแรกเป็น `xx` ทุกครั้ง (MOSI = x ตลอด byte แรก) | `wire first_byte = tx_byte(0)` เรียก function ที่อ่านตัวแปร `xf_cmd` จากข้างนอก — simulator คำนวณ `assign` ใหม่เฉพาะตอน **argument** เปลี่ยน เลยไม่รู้ว่า `xf_cmd` เปลี่ยนแล้ว | ส่ง `xf_cmd / xf_addr / xf_data` เข้า function เป็น argument ทุกตัว | — |
| 2026-12-07 | `accel_valid` ห่างกันไม่ใช่ 10 ms พอดีใน sim | เดิมเริ่มนับ 10 ms ใหม่หลัง transaction จบ ทำให้คาบ = 10 ms + เวลา transaction (ใน tb ที่เร่งเวลา 100 เท่า transaction กินไป 6.5 "ms") | แยกตัวจับเวลา `poll_cnt` ให้นับ tick ตลอด แล้วตั้งธง `poll_due` ทุก 10 ms → คาบคงที่เสมอ และทิ้งธงที่ค้างตอน init ให้รอบแรกตรงจังหวะ | — |
| 2026-12-07 | ข้อความ FAIL ภาษาไทยใน testbench แสดงเป็นตัวอักษรเพี้ยน | iverilog เก็บ string ลงตัวแปรแบบ bit vector แล้วตัด/สลับ byte ของ UTF-8 | ใช้ข้อความ FAIL เป็นภาษาอังกฤษ (คอมเมนต์ยังเป็นไทยได้) | — |
| 2026-12-07 | `tb_shake_classifier` compile ไม่ผ่าน (syntax error) | ตั้งชื่อตัวแปร `before` ซึ่งเป็นคำสงวนของ SystemVerilog (`-g2012`) | เปลี่ยนชื่อเป็น `ev_before` | — |
