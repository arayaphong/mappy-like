# Test case ของการเทียบภาพกับ master

หนึ่งไฟล์ `NAME.yaml` ต่อหนึ่ง case คือรันหนึ่งรันบน MAME ที่ `reimpl/` ถูกเทียบภาพแล้วตรงทุกพิกเซล ในเฟรมที่ระบุใน `compared` ดูแผนที่ [docs/coverage-plan.md](../../docs/coverage-plan.md) โค้ดที่อ่านไฟล์เหล่านี้อยู่ใน `tools/lib/cases.py`

| ช่อง | ความหมาย |
| --- | --- |
| `name` | ชื่อ case ตรงกับชื่อไฟล์ |
| `scenario` | ปุ่มที่ MAME ใช้: `tests/masters/SCENARIO.inputs` (เช่น `coin-start`, `states/two-player`) ถ้าไม่มีไฟล์คือไม่กดปุ่ม (`idle`) |
| `mame_poke` | รายการ `FRAME:ADDR=VAL[,ADDR=VAL]` ที่ตั้งค่า RAM บน MAME (รูปแบบเดียวกับ `rom-probe.py --poke`) ว่างได้ |
| `extra_inputs` | ปุ่มที่กดเพิ่มจากไฟล์ของ `scenario` รายการ `"FRAME BUTTON press\|release"` (เช่น ใส่เหรียญระหว่างป้อนชื่อ) ว่างได้ |
| `compare` | วิธีเทียบ: `pixel-diff`, `poke-master` หรือ `custom` (ดูด้านล่าง) |
| `compared` | ช่วงเฟรมของ MAME `A-B` ที่เทียบภาพแล้วตรง |
| `skip` | เฟรมที่เว้นไว้ พร้อมเหตุผล ทุกเฟรมที่อยู่ระหว่างช่วงใน `compared` ต้องอยู่ที่นี่ |
| `master_start` | เฟรมของ MAME ที่ตรงกับสเต็ป 0 ของ `reimpl/` (ค่าเริ่มต้น 410 คือหลังตู้ตรวจตัวเองตอนเปิดเครื่อง) |
| `reimpl_poke` | การตั้งสถานะฝั่ง `reimpl/` (`MAPPY_TEST_POKE` ดู `reimpl/src/app/headless_runner.cpp`) ที่ตรงกับ `mame_poke` |
| `cat_choices` | การเลือกทางของแมวที่บันทึกจาก MAME (`tools/cat-choices.py`) |
| `checked_by` | ชื่อฟังก์ชันใน `tests/check_range_and_assets.py` ที่เทียบ case แบบ `custom` |

## วิธีเทียบ

- **`pixel-diff`**: เทียบกับ master ที่บันทึกไว้ `tests/masters/SCENARIO.sha256` (`tools/pixel-diff.py`) ทีละช่วงใน `compared` ใช้กับรันที่ไม่มี poke และไม่มีปุ่มเพิ่ม
- **`poke-master`**: เทียบกับ `tests/masters/pokes/NAME.sha256` (`tools/poke-master.py compare`) ด้วย `reimpl_poke` และ `cat_choices` ส่วนเฟรมระหว่างช่วงถูกข้าม หัวไฟล์ `.sha256` (scenario, poke, from, to) ต้องตรงกับ case
- **`custom`**: รันที่ต้องตั้งค่ามากกว่าสองแบบบน เช่น `reimpl/` เริ่มจากด่าน 2 ที่ตั้งคะแนนไว้ (`name-entry-tail`) หรือตรวจเสียงด้วย (`*-credit`) มีฟังก์ชันของตัวเองตาม `checked_by`

`check_cases` ใน `tests/check_range_and_assets.py` รันทุก case แบบ `pixel-diff` และ `poke-master` ส่วน `tests/check_coverage.py` ตรวจว่าไฟล์ถูกต้อง (เหตุผลของทุกเฟรมที่ข้าม, หัวไฟล์ของ poke run, ฟังก์ชันของ case แบบ `custom`)

## เพิ่ม case ใหม่

1. อัด master: รันที่ไม่มี poke ใช้ `tools/master-record.py` ส่วน poke run ใช้ `tools/poke-master.py record NAME --scenario ... --poke ... --from A --to B`
2. เก็บการเลือกของแมว: `tools/cat-choices.py SCENARIO --poke ... --out tests/masters/NAME.cat-choices`
3. เขียน `tests/cases/NAME.yaml`
   - รันที่ poke เลขด่านบน MAME (`$2031` = ด่าน - 1, `$2032` = 1 ถือว่าผ่านด่าน) ใช้ `reimpl_poke` เป็น `1040:clear=ด่าน,0,0`
   - สเต็ปของ `reimpl/` ที่ตรงกับเฟรม poke ขึ้นกับว่าเกมอ่านค่านั้นเมื่อไร เช่น `1040:clear=` แต่ `1039:hurry=` ต้องลองแล้วเทียบภาพ
   - รันกลุ่ม C (ย้ายตัวละครกลางการเล่น, ตัวอย่าง `r12-cat-catch.yaml`):
     - Mappy: `wx = x - 1`, `uy = y + 16` (x คือ `$2001-$2002`, y คือ `$2004`) poke ที่เฟรม F ใช้สเต็ป F - 410 และ dir ตามทางที่เขาหันอยู่ก่อน poke
     - แมว: `wx = x + 1` บวกเศษพิกเซลเดิมของแมว (poke x ไม่ได้เปลี่ยนไบต์เศษ อ่านจาก `rom-probe.py ram`) `uy = y + 16` และใช้สเต็ป F - 411 เพราะแมวของ `reimpl/` เดินนำหนึ่งสเต็ป
     - ย้าย Mappy ไปไกลต้อง poke ค่าเลื่อนจอ (`$1389`/`$138A`, ซ้ายสุด `FF 00`) ด้วย ไม่อย่างนั้นเกมวาด Mappy ด้วยค่าเลื่อนจอเก่า (พิกัด 8 บิตวนรอบ) ซึ่งการเล่นจริงไม่เกิด
     - อย่าใช้คันโยกจำลอง (`$1440`/`$1405`): เกมเดิน Mappy ด้วยท่าของเดโม ซึ่งคันโยกจริงใน `reimpl/` ทำซ้ำไม่ได้
     - เฟรมที่ poke และเฟรมถัดไปมักต่าง (สไปรต์ขึ้นจอช้ากว่าพื้นหลังหนึ่งเฟรม) ข้ามได้โดยเขียนเหตุผล
4. `python3 tests/check_coverage.py` แล้วรัน `check_range_and_assets` (หรือ `tools/poke-master.py compare` สำหรับ case เดียว)
5. `python3 tools/coverage-report.py collect NAME` แล้ว `report --update-baseline` (ต้องมี MAME)

## case จากการเล่น (`replay-*`)

1. เล่น `reimpl/mappy --record-input FILE` (ดู `reimpl/README.md`)
2. `python3 tools/replay-check.py FILE` (ต้องมี MAME):
   - เก็บปุ่มเป็น scenario `replays/NAME` (`tests/masters/replays/NAME.inputs`)
   - อัดการเลือกของแมวจาก MAME (`cat-choices.py --chaser`) แล้วรัน MAME กับ `reimpl/` คู่กันทีละเฟรม
   - เฟรมที่ต่างเขียนใน `build/replay-check/NAME/report.md` พร้อมภาพ MAME | `reimpl/` (กรอบเหลืองล้อมพิกเซลที่ต่าง)
   - trace MAME ในช่วงที่ตรง แล้วบอกว่าตัวนับ 5 และ 6 เพิ่มเท่าไร (`--no-coverage` ข้าม ใช้ราว 10 นาทีต่อ 3000 เฟรม)
3. บล็อกมุมหลังคาผิดสีเพียงเฟรมเดียวแบบบั๊ก E ใช้ `--skip-bug-e` เพื่อตรวจ raster และข้ามอัตโนมัติพร้อมเขียนเหตุผลใน case (`coverage-batch` ใช้ตัวเลือกนี้อยู่แล้ว) ช่วงสั้นอื่นที่ต่าง 1-2 เฟรมแล้วกลับมาตรงต้องดูภาพก่อน ถ้าเป็นความต่างที่รู้อยู่แล้วจึงใช้ `--skip-short 2` เพื่อเทียบต่อ
4. ถ้าตัวนับเพิ่ม: รันซ้ำด้วย `--accept` ได้ `tests/cases/replay-NAME.yaml` พร้อม master hash, cat-choices และ `.cov` เขียนเหตุผลของเฟรมที่ข้ามแทน `TODO` (ยกเว้นเหตุผลบั๊ก E ที่ตรวจอัตโนมัติ) แล้ว `coverage-report.py report --update-baseline`
5. ถ้าภาพต่างจริง: เป็นบั๊กของ `reimpl/` แก้แล้วรัน `replay-check` ซ้ำ หรือทำ poke run สั้นที่เริ่มใกล้จุดนั้นเป็น case แทน (เฟส 4 ข้อ 4)

## ความครอบคลุม

ผลความครอบคลุมของแต่ละ case อยู่ใน `coverage/NAME.cov` สร้างด้วย `python3 tools/coverage-report.py collect NAME` (ต้องมี MAME และ `mappy.zip`)
- ไฟล์เก็บแค่ที่อยู่ของคำสั่งที่ทำงาน และผลของ branch ไม่มีโค้ดหรือข้อมูลจาก ROM
- หัวไฟล์มี hash ของสิ่งที่กำหนดรัน (scenario, poke, ปุ่มเพิ่ม, ช่วงเฟรม) ถ้าแก้แค่เหตุผลหรือวิธีเทียบ ไม่ต้อง collect ใหม่
