# บันทึกการทดสอบเครื่องมือของ emulator

เอกสารนี้รวมวิธีใช้และผลทดสอบของเครื่องมือที่สร้างไว้กับ emulator ของโปรเจกต์ ก่อนเปลี่ยนมาใช้ MAME เป็น master ใช้เพื่อทำความเข้าใจว่าเครื่องมือแต่ละตัวทำอะไรและรันซ้ำอย่างไร แผนงานอยู่ใน [roadmap](roadmap.md) และ [แผน MAME master](mame-master-plan.md)

## คำที่ใช้

| คำ | ความหมาย |
| --- | --- |
| **emulator ของโปรเจกต์** | โค้ด C++ ที่จำลองบอร์ดและรันโปรแกรม MC6809 ของเกม เป็น **Native** ตาม roadmap โค้ดอยู่ใน `src/legacy/` จนกว่าจะย้ายไป `src/native/` ในงาน M4 |
| **ฝั่ง MC6809 / ฝั่ง C++** | สองฝั่งในโปรแกรมวินิจฉัย ฝั่ง MC6809 รันโปรแกรมทดสอบที่เขียนเองบนแกน CPU ที่จำลอง ฝั่ง C++ ทำงานเดียวกันด้วยโค้ด C++ บนบอร์ดจำลองอีกชุด |
| **Hybrid** | รันโปรแกรมผ่าน MC6809 แต่ให้ C++ ทำแทนบางช่วงแล้วคืนสถานะ CPU กลับไป |
| **Master** | MAME ผลทั้งหมดในเอกสารนี้**ยังไม่ได้เทียบกับ MAME** |

ผลในเอกสารนี้เทียบ emulator กับตัวเอง (สองโปรเซส) หรือเทียบฝั่ง MC6809 กับฝั่ง C++ ในโปรแกรมวินิจฉัย ค่า SHA-256 ทุกค่าจึงเป็นค่าตรวจถดถอยของ Native ไม่ใช่ค่าอ้างอิงของเกม ค่าอ้างอิงของเกมจะวัดจาก MAME ในงาน M2–M3

## สรุปเครื่องมือ

| เครื่องมือ | ใช้ทำอะไร | ตรวจซ้ำ 2026-11-30 |
| --- | --- | --- |
| `mappy --headless N --trace-vblank-ram` + `tools/hash_vblank_ram.py` | อ่าน Video RAM และ Work RAM ที่ต้น VBlank ทุกเฟรม | ผ่าน |
| `tools/compare_vblank_ram.py` | เทียบ RAM ของ emulator สองโปรเซสทีละ VBlank และชี้จุดต่างแรก | ผ่าน |
| `mappy --replay FILE` | เล่นลำดับกดและปล่อยปุ่มรายเฟรม | ผ่าน |
| `mappy --replay-ticks FILE`, `--trace-io` + `tests/check_io_replay.py` | กำหนดอินพุตราย tick และดูค่าที่ 58XX อ่านได้จริง | ผ่าน |
| `mappy --trace-frame-state` + `tests/check_frame_state.py` | เทียบ shared RAM, ภาพ และ PCM รายเฟรมกับค่าตรวจถดถอย | ผ่าน |
| `build/board-diagnostic` | ตรวจบัสและจังหวะเวลา, เทียบฝั่ง MC6809 กับฝั่ง C++, ทดลอง Hybrid | ผ่าน |
| `build/native-board-diagnostic` + `tests/check_native_diagnostic.py` | ตัววินิจฉัยที่ไม่ใช้แกน MC6809 แบบ headless และแบบโต้ตอบ | ผ่าน (แบบ headless) |

ตรวจซ้ำบน Linux x86-64 ที่ commit `4894d1d` ด้วย `mappy.zip` ชุด Mappy (US) ทุกคำสั่งได้ผลตรงกับที่บันทึกด้านล่าง ตัวเปรียบเทียบภาพและเสียงที่สร้างภายหลัง (`tools/compare_av.py` และชุดทดสอบที่เกี่ยวข้อง) บันทึกไว้ใน [แผนทดสอบ Native](native-cpp-idle-av-plan.md)

ทุกการวัดนับเวลาเป็น tick จาก cold boot (1,536,000 tick/วินาที, เฟรมละ 25,344 tick) และนับเฟรมจาก 0

## 1. อ่าน RAM ที่ต้น VBlank

`--trace-vblank-ram` เขียน record ต่อเฟรมลง stdout ประกอบด้วย tick แบบ little-endian 8 ไบต์ ตามด้วย Video RAM 4,096 ไบต์และ Work RAM 6,144 ไบต์ อ่าน ณ ต้น VBlank ก่อนวาดภาพ ที่ tick `25,344 × frame + 21,504` ส่วน `hash_vblank_ram.py` แปลง record เป็นบรรทัด `frame tick size sha256`

```bash
set -o pipefail
make &&
    ./build/mappy --headless 1200 --trace-vblank-ram |
        python3 tools/hash_vblank_ram.py > build/vblank-ram.sha256 &&
    wc -l < build/vblank-ram.sha256 &&
    sha256sum build/vblank-ram.sha256
```

**ผลที่บันทึก** ได้ 1,200 บรรทัด SHA-256 ของทั้งไฟล์เป็น `1175926ffc2d8a9d1fe5456d714a33bddbdf11537172802dd4fc513926941278` ทุกเฟรมมี 10,240 ไบต์และ tick ตรงตามสูตร ค่านี้ตรงกับ build ของ emulator ที่ `5a305cc` และโค้ดที่ต่อจาก `3600586` ภาพสุดท้ายเท่ากันทั้งเมื่อเปิดและปิดการบันทึก RAM

## 2. เทียบ RAM ของ emulator สองโปรเซส

`compare_vblank_ram.py` เปิด emulator สองโปรเซสจาก cold boot อ่าน RAM ผ่าน pipe แล้วเทียบทีละ VBlank `--flip-byte FRAME ADDRESS` สลับบิตล่างสุดของไบต์นั้นในสำเนาฝั่งขวาเพื่อทดสอบตัวเปรียบเทียบ

```bash
python3 tools/compare_vblank_ram.py --frames 1200
python3 tools/compare_vblank_ram.py --frames 1200 --flip-byte 600 0x1780
```

| สถานะออก | ความหมาย |
| --- | --- |
| 0 | ตรงกันครบทุกเฟรม |
| 1 | พบจุดต่าง รายงานเฟรม, tick, ช่วง RAM, ที่อยู่บนบัส CPU หลัก และค่าทั้งสองฝั่ง |
| 2 | อ่านบันทึกไม่ครบ ผิดรูปแบบ หรือเปิดตัวรันไม่ได้ |

**ผลที่บันทึก** คำสั่งแรกตรงกันครบ 1,200 เฟรม คำสั่งที่สองรายงาน `Frame 600 tick 15227904 Work RAM at 0x1780: left=0x00, right=0x01`

## 3. เล่นอินพุตซ้ำรายเฟรม

`mappy --headless FRAMES --replay FILE` อ่านบรรทัดรูปแบบ `FRAME BUTTON press|release` นับเฟรมจาก 0 เรียงตามเลขเฟรม ข้อความหลัง `#` เป็นคอมเมนต์ ทุกปุ่มเริ่มจากสถานะปล่อย เหตุการณ์ของเฟรมมีผลก่อนเริ่มเดินเฟรมนั้น และค้างไว้จนถึงเหตุการณ์ถัดไป ชื่อปุ่มคือ `left`, `right`, `action`, `start1`, `start2`, `coin1`, `coin2`, `service`, `service_mode`, `p2_left`, `p2_right` และ `p2_action` ตัวอย่างอยู่ใน [coin1.frames](../tests/replays/coin1.frames) ซึ่งกดเหรียญเฟรม 920–924 แล้วปล่อยที่เฟรม 925

```bash
python3 tools/compare_vblank_ram.py --frames 1200 --right-replay tests/replays/coin1.frames
python3 tools/compare_vblank_ram.py --frames 1200 \
    --left-replay tests/replays/coin1.frames --right-replay tests/replays/coin1.frames
```

**ผลที่บันทึก** เทียบกับรอบไม่กดปุ่ม RAM ยังตรงกันที่ต้น VBlank เฟรม 920 และพบจุดต่างแรกที่ `Frame 921 tick 23363328 Work RAM at 0x1370: left=0x00, right=0x01` (สถานะ 1) เมื่อใช้ชุดเหรียญทั้งสองฝั่ง RAM ตรงกันครบ 1,200 เฟรม (สถานะ 0) ผล 1,000 เฟรมแรกตรงกับบันทึก GDB ที่ใช้ตั้งค่ากรณีเหรียญ

## 4. อินพุตราย tick และการอ่านปุ่มของ 58XX

`--replay-ticks FILE` ใช้รูปแบบ `TICK BUTTON press|release` นับ tick จาก cold boot เหตุการณ์ที่ tick เดียวกันมีผลตามลำดับบรรทัด และมีผลก่อนเหตุการณ์ของบอร์ดที่ tick นั้น `--trace-io` เขียน `58XX TICK MODE PORT0 PORT1 PORT2 PORT3` ลง stderr ทุกครั้งที่ชิปฝั่งปุ่มพ้น reset และอ่านพอร์ตจริง

```bash
make && python3 tests/check_io_replay.py
```

ชุดทดสอบเลือกการอ่านโหมด 3 ที่ VBlank เฟรม 920 + 77 tick แล้วดูบิต 0 ของพอร์ต 0 ซึ่งคือ `coin1`

| tick ที่เริ่มกด | บิตที่อ่านได้ที่ tick 23,338,061 |
| --- | --- |
| 23,338,060 | 1 |
| 23,338,061 | 1 |
| 23,338,062 | 0 |

**ผลที่บันทึก** ผ่านทั้งสามกรณี การกดที่ตรง tick ของการอ่านมีผลทันที ทุกกรณีอ่านได้ 1 ที่ tick 23,363,405 ขณะกดค้าง และกลับเป็น 0 ที่จุดอ่านถัดไปหลังปล่อย

## 5. shared RAM, ภาพ และ PCM รายเฟรม

`--trace-frame-state` เขียนต่อเฟรม shared RAM 1,024 ไบต์ (อ่านที่ต้น VBlank) ตามด้วยภาพ 288 × 224 หลังวาด และ PCM 792 ตัวอย่างของเฟรมนั้น ภาพและ PCM เขียนตามลำดับไบต์ของเครื่อง `check_frame_state.py` เปิดสองโปรเซสด้วยชุดหยอดเหรียญ 1,200 เฟรมแล้วเทียบค่า SHA-256 แยกแต่ละส่วน ใช้ `--reference EXE` เทียบกับ executable ที่เก็บไว้จาก build ก่อนหน้าได้

```bash
python3 tests/check_frame_state.py
```

**ผลที่บันทึก** ตรงกันครบ 1,200 เฟรม มี 25 เฟรมที่ PCM ไม่เป็นศูนย์ ค่า SHA-256 ในชุดทดสอบมาจาก build ก่อนแยกโค้ดบอร์ดบนเครื่อง little-endian และผลก่อนกับหลังแยกตรงกันทุกเฟรม

## 6. โปรแกรมวินิจฉัยบอร์ด

```bash
make -j4 all build/board-diagnostic && ./build/board-diagnostic
```

`board-diagnostic` รันชุดตรวจต่อกันและพิมพ์ผลหนึ่งบรรทัดต่อชุด

| ชุดตรวจ | สิ่งที่ตรวจ | ผลที่บันทึก |
| --- | --- | --- |
| บัสและเวลา | `Board` ถือ RAM, วงจรภาพ, 58XX, 15XX, latch และ watchdog ของแต่ละอินสแตนซ์ `Machine` ส่ง reset, IRQ และ tick ให้ CPU ผ่าน `Processor` ตรวจการอ่านเขียน shared RAM จากทั้งสองบัส ลำดับ VBlank → 58XX → PCM → CPU เมื่อ tick ตรงกัน การปล่อย CPU เสียง และ watchdog reset | ตรงกันทั้งหมด รวมถึง watchdog reset ของชุดวินิจฉัยที่ tick 249,600 นอกจากนี้ได้ตรวจด้วย GDB โดยตั้งตัวนับ watchdog เป็น 7 ที่ VBlank เฟรม 4 ทั้ง build ก่อนและหลังแยกโค้ดบอร์ดรีเซ็ตที่ tick 122,880 และภาพสุดท้ายตรงกัน |
| จาก RAM ถึงภาพ | ฝั่ง MC6809 และฝั่ง C++ เขียนลายที่กำหนดลง RAM และตั้ง scroll กับ flip แล้ววาดด้วย renderer ของ emulator | ที่ tick 21,504 RAM ตรงกัน 10,240 ไบต์ scroll เป็น 17 และเปิด flip ภาพตรงกัน 64,512 พิกเซลและต่างจากภาพเริ่มต้น |
| คำนวณบนสำเนาสถานะ | คัดลอกสถานะ CPU และบอร์ด ณ ทางเข้าคำสั่งเขียน watchdog ให้ C++ คำนวณ เทียบกับ MC6809 ทดสอบ 5 กรณีที่ B เป็นศูนย์ บวก และลบ และตั้ง N, Z, V ไว้ก่อน | ทั้งสองฝั่งเขียน B ไปที่ `0x8000` หนึ่งครั้งที่ tick 64 ใช้เวลา 5 tick PC, รีจิสเตอร์ และ CC ตรงกันที่ทางออก N/Z ตามค่า B, V ถูกล้าง RAM ไม่เปลี่ยน watchdog ครบกำหนดที่ VBlank ที่แปดหลังเขียน |
| Hybrid | MC6809 รันโปรแกรมทดสอบจนถึงคำสั่งเขียน watchdog แล้ว C++ ทำแทนและคืน PC กับ CC | เขียน `0x80` ไปที่ `0x8000` ที่ tick 32,803 และทำคำสั่งถัดไปที่ 32,808 C++ ถูกเรียกหนึ่งครั้งและไม่มีการอ่าน opcode ตรงจุดนั้น คำสั่งถัดไปใช้ flag ที่คืนมาและเขียน `0x80` ไปที่ Work RAM `0x1400` watchdog reset ที่ tick 224,256 RAM, ภาพ และ PCM ตรงกันตลอด 9 VBlank |
| ปุ่มของตัววินิจฉัย | ลายไทล์ที่เลือกด้วยปุ่ม และโทนของ 15XX ขณะกดค้าง | ลายต่างกันตามปุ่ม และมีเสียงเฉพาะตอนกดค้าง |

## 7. ทดลองวิธีเลือกรูทีนจากการรันเกม

การทดลองนี้ใช้ทดสอบวิธีที่จะใช้ในระยะ 3 ของ roadmap ยังไม่ได้แทนโค้ดของเกม เลือก**คำสั่งเขียน watchdog ระหว่างบูต** ของ CPU หลัก เพราะตรวจผลที่บัสได้โดยตรงและไม่ปนกับอุปกรณ์อื่นในช่วงที่วัด

| สิ่งที่วัด | ผลจาก emulator |
| --- | --- |
| จุดเข้าและออก | เข้า `0xF52F` ครั้งแรกที่ tick 64 ออกที่ `0xF532` หลัง 5 tick คำสั่งถัดไปเริ่มที่ tick 69 |
| บัส | อ่านโปรแกรม 3 ไบต์ เขียนค่า B หนึ่งครั้งไปที่ `0x8000` ซึ่งล้างตัวนับ watchdog ตาม [ผังบัส](../src/legacy/board.cpp) |
| สถานะ CPU | A, B, X, Y, U, S, DP และ CC ที่ทางเข้าและออกตรงกันทุกครั้งที่วัด |
| จังหวะร่วม | ตัวอย่าง PCM ที่ tick 64 เกิดก่อน CPU หลัก ไม่มี IRQ ขณะเข้าคำสั่ง และ CPU เสียงไม่ทำงานแทรกในช่วง tick 64–69 |

รัน headless 1,000 เฟรมด้วยชุดเหรียญจาก cold boot สองรอบ เก็บ trace ช่วง tick 0–3,999 พบการเขียนจากจุดนี้ 110 ครั้งต่อรอบ ลำดับและค่าตรงกันทุกไบต์ SHA-256 ของ trace คือ `10fc80853bf68f5ac25be1a0019101c713f93d7e8fc0d0662aa54a7561d0d863` และ RAM ที่ต้น VBlank ตรงกับ build ปกติทั้ง 1,000 เฟรม REA/GDB ยืนยันเส้นทางจากตัวขับ CPU ถึงจุดเขียนด้วยหลักฐาน `ev_e6774250a2af8195b3670101713556fbffa1fd5ec5aaa3e4eb55571c7ec4e839` ไฟล์หลักฐานและ trace เก็บไว้ใน `build/phase3-trace/` ของเครื่องที่ทดสอบ ไม่อยู่ใน Git

## 8. ตัววินิจฉัยที่ไม่ใช้แกน MC6809

`native-board-diagnostic` ใช้บอร์ดจำลอง renderer และ 15XX ของ emulator แต่ไม่ลิงก์แกน MC6809 และไม่ใช้โปรแกรมของเกม ข้อมูลภาพและรูปคลื่นมาจาก `diagnostic.assets` ที่สร้างขึ้นเอง

```bash
make native-diagnostic
./build/native-board-diagnostic build/diagnostic.assets build/diagnostic.ppm build/diagnostic.wav
make native-diagnostic build/board-diagnostic && python3 tests/check_native_diagnostic.py
```

**ผลที่บันทึก** build จากโฟลเดอร์ใหม่โดยปิดเครือข่ายด้วย `unshare -Urn -- make native-diagnostic` ลิงก์ object 6 ไฟล์ ได้แก่ `machine`, `board`, `video`, `peripherals`, `diagnostic_media` และ `native_board_diagnostic` คัดลอก executable กับ `diagnostic.assets` ไปโฟลเดอร์ใหม่แล้วรันโดยปิดเครือข่ายได้ ภาพตรงกับโปรแกรมวินิจฉัยฝั่ง MC6809 ครบ 64,512 พิกเซล และเสียง 48 kHz mono 16 บิตตรงกันครบ 4,752 ตัวอย่าง

โหมดโต้ตอบใช้ X11 และ PulseAudio (หรือ PipeWire ที่รองรับ PulseAudio)

```bash
./build/native-board-diagnostic --interactive build/diagnostic.assets [--mute]
```

ลูกศรซ้ายเลือกลายแถบ ลูกศรขวาเลือกลายกรอบ ลายล่าสุดคงอยู่หลังปล่อยปุ่ม กด Space ค้างเพื่อเล่นโทน Esc เพื่อปิด **ผลที่บันทึก** ใน Xvfb จากโฟลเดอร์ที่มีเพียง executable กับ `diagnostic.assets` ภาพเปลี่ยนตามลายที่เลือกและคงอยู่หลังปล่อยปุ่ม เอาต์พุต PipeWire ที่สร้างไว้ทดสอบมีเสียงขณะกด Space ค้าง และเงียบก่อนกดกับหลังปล่อย การตรวจซ้ำ 2026-11-30 ไม่ได้รันโหมดนี้
