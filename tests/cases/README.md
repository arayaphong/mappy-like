# Test case ของการเทียบภาพกับ master

หนึ่งไฟล์ `NAME.yaml` ต่อหนึ่ง case คือรันหนึ่งรันบน MAME ที่ `reimpl/` ถูกเทียบภาพแล้วตรงทุกพิกเซล ในเฟรมที่ระบุใน `compared` ดูแผนที่ [docs/coverage-plan.md](../../docs/coverage-plan.md)

| ช่อง | ความหมาย |
| --- | --- |
| `name` | ชื่อ case ตรงกับชื่อไฟล์ |
| `scenario` | ปุ่มที่ MAME ใช้: `tests/masters/SCENARIO.inputs` (เช่น `coin-start`, `states/two-player`) ถ้าไม่มีไฟล์คือไม่กดปุ่ม (`idle`) |
| `mame_poke` | รายการ `FRAME:ADDR=VAL[,ADDR=VAL]` ที่ตั้งค่า RAM บน MAME (รูปแบบเดียวกับ `rom-probe.py --poke`) ว่างได้ |
| `extra_inputs` | ปุ่มที่กดเพิ่มจากไฟล์ของ `scenario` รายการ `"FRAME BUTTON press\|release"` (เช่น ใส่เหรียญระหว่างป้อนชื่อ) ว่างได้ |
| `compared` | ช่วงเฟรมของ MAME `A-B` ที่เทียบภาพแล้วตรง ไม่รวมเฟรมใน `skip` |
| `skip` | เฟรมที่รู้ว่าต่าง พร้อมเหตุผล |
| `reimpl_poke`, `cat_choices`, `digests` | ฝั่ง `reimpl/` ของ poke run (`MAPPY_TEST_POKE`, การเลือกของแมว, sha256 ของ master) |
| `checked_by` | ฟังก์ชันในชุดตรวจที่เทียบภาพ case นี้อยู่ตอนนี้ |

ผลความครอบคลุมของแต่ละ case อยู่ใน `coverage/NAME.cov` สร้างด้วย `python3 tools/coverage-report.py collect NAME` (ต้องมี MAME และ `mappy.zip`) ไฟล์เก็บแค่ที่อยู่ของคำสั่งที่ทำงาน และผลของ branch ไม่มีโค้ดหรือข้อมูลจาก ROM

ตอนนี้ (เฟส 0) ชุดตรวจยังใช้รายการในโค้ด (`check_poke_runs` และ `check_*_pixels` ใน `tests/check_range_and_assets.py`) ถ้าแก้ช่วงเฟรมที่นั่น ให้แก้ไฟล์ที่นี่ด้วย เฟส 1 จะย้ายชุดตรวจมาอ่านไฟล์เหล่านี้แทน
