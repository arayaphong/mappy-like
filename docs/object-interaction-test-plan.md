# แผนทำ Object Interaction Matrix สำหรับ session ใหม่

## เป้าหมาย

สร้างวิธีค้นหาบั๊ก gameplay ให้ครบโดยใช้ **วัตถุเป็นจุดยึด** แทนการคิดเคสจากบั๊กที่เคยเห็น ทุก interaction ต้องระบุผล gameplay และ guard ของอินพุต พร้อม replay หรือ semantic test ที่ตรวจได้

งานนี้เริ่มจาก Mappy, Goro และแทรมโพลีน แล้วขยายไป Meowky, Gosenzo และวัตถุอื่น ไม่ต้องเริ่ม BR และไม่ต้องกลับไปแก้ภาพหนึ่งเฟรมที่เจ้าของงานให้ข้ามแล้ว

## สถานะเมื่อรับงานต่อ

- สาขา `reimpl` ที่ commit `0dc66b4` มีการแก้ Mappy ตกจากแทรมโพลีนขาดไปเด้งกับตัวรองที่ยังไม่ขาดแล้ว พร้อม regression
- `knowledge/logic/object-inventory.md` มีบัญชีวัตถุและ guard ของอินพุต เช่น Mappy ตก/ยุบบนแทรมโพลีนโยกเปลี่ยนทิศไม่ได้
- ยังไม่มีเอกสาร transition matrix จริงและยังไม่ได้เชื่อมทุก interaction กับเคสทดสอบ
- `handoff.md` มีรายละเอียดการตัดสินและผลตรวจล่าสุด ไฟล์เอกสารบางส่วนอาจยังไม่ได้ commit ให้ตรวจ `git status` ก่อน
- MAME คือ master ห้ามแก้ การพิสูจน์ความตรงกับต้นฉบับยังใช้ `pixel-diff`, `poke-master` และ `check_range_and_assets.py`
- สีมุมหลังคาที่ต่างหนึ่งเฟรมได้รับการยอมรับให้เว้นแล้ว ให้โฟกัส gameplay

## เริ่ม environment

```bash
cd /home/arme/Projects/mappy
git switch reimpl
git pull --ff-only
git status --short --branch

export SYSROOT="$PWD/build/mame-local-deps/sysroot"
export PKG_CONFIG_SYSROOT_DIR="$SYSROOT"
export PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/x86_64-linux-gnu/pkgconfig:$SYSROOT/usr/share/pkgconfig"
export LIBRARY_PATH="$SYSROOT/usr/lib/x86_64-linux-gnu"
export CPATH="$SYSROOT/usr/include:$SYSROOT/usr/include/x86_64-linux-gnu"
export LD_LIBRARY_PATH="$SYSROOT/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

make reimpl
make test-attract
python3 tests/check_rom_probe.py
```

หากเครื่องใหม่ไม่มี `build/mame-local-deps/sysroot` ให้อ่าน `docs/setup.md` และ `handoff.md` ก่อน build อย่าสันนิษฐานว่ามี SDL ในระบบ

อ่านต่อ:

- `AGENTS.md`
- `handoff.md` รายการล่าสุด
- `docs/roadmap.md` หัวข้อแกนโปรเจกต์และลำดับงาน
- `knowledge/logic/object-inventory.md`
- `knowledge/maps/states.yaml`
- `tests/check_range_and_assets.py`

## รูปแบบ interaction matrix

มี `knowledge/logic/interaction-matrix.md` ครอบคลุมวัตถุ gameplay หลักแล้ว ให้ใช้ไฟล์นี้เป็นตารางหลักและเติม interactions ต่อ

| ช่อง | ความหมาย |
| --- | --- |
| `source` | วัตถุต้นทางและ state ก่อน |
| `target` | วัตถุปลายทางและ state ก่อน |
| `conditions` | ด่าน บ้าน ชั้น ตำแหน่ง ทิศ ความสึก ชีวิต และเงื่อนไขอื่น |
| `event` | ชน กด เก็บ ตก เด้ง ถูกฟาด ถูกคลื่น ถูกทับ หรือหมดเวลา |
| `guard` | โยก/กดได้หรือไม่ รับค้างหรือพัลส์ และเงื่อนไขปลดล็อก |
| `next` | state ใหม่ ตำแหน่ง ทิศ และเส้นทางถัดไป |
| `effects` | ตาย/รอด ชีวิต คะแนน ของ คลื่น ปล่องไฟ เสียง และภาพ |
| `evidence` | ROM routine, MAME replay, semantic test หรือเหตุผลที่ยังเว้น |
| `coverage` | มีเทสแล้ว ยังไม่มีเทส หรือจงใจเว้น |

ตัวอย่างหนึ่งแถว:

| source | target | conditions | event | guard | next | effects | evidence | coverage |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Mappy `FallThrough` | แทรมโพลีนที่ยังไม่ขาด | ตัวรองอยู่แนวเดียวกันและถึงระดับชน | ตกจากตัวขาด | ตัวรองต้อง `bounces < 4` | `TrampolineDip` | รอดและเด้งต่อ | ROM `$E865–$E8A4` + regression step 301→316 | มีเทสแล้ว |

## ลำดับทำงาน

### 1. เริ่มจาก Mappy + แทรมโพลีน

เติม interaction อย่างน้อย:

- ลงตัวปกติที่ยังไม่แดง: ยุบและเด้ง ไม่ตาย
- ลงตัวแดง: ขาดและเข้า `FallThrough`
- ตกจากตัวขาดไปหาตัวรองไม่ขาด: เด้งและรอด
- ตกจากตัวขาดไปหาตัวรองขาด: ตกจนพลาด
- ตกจากตัวขาดไปหาพื้นบ้าน: พลาด
- ตัวรองอยู่คนละแนว x: ไม่ช่วย
- ตัวซ้อนหลายชั้น: เลือกตัวแรกที่เข้าเงื่อนไข
- ตก/ยุบ: โยกเปลี่ยนทิศไม่ได้ ระบุจังหวะปลดล็อกการเลือกทิศ

เชื่อมกับ `tests/check_range_and_assets.py` กรณีเด้งรอดและตัวรองขาดหมดที่มีอยู่แล้ว

### 2. ทำ Goro interactions

เติมจาก ROM และ state catalog:

- Goro + Mappy: จับตามระยะ/ชั้น/สถานะ
- Goro + ของสะสม: เข้าใกล้ อยู่ตรงของ ออกจากของ
- Goro + Mappy + ของสะสม: Mappy เก็บขณะ Goro ซ่อน ได้ 1,000 และเซอร์ไพรส์
- Goro + ประตู: ชน/ถูกฟาด/เปลี่ยนทิศ/มึน
- Goro + แทรมโพลีน: เด้งโดยไม่ทำให้สึก และตกจากตัวขาด
- Goro + คลื่น: ถูกพัด คะแนน ปล่องไฟ
- Goro + ระฆัง/พื้นกับดัก: คะแนน มึน และลงพื้น

ใช้ `knowledge/logic/cat-ai-and-microwave-score.md`, `state-table-cats.md`, `state-table-doors-microwave-items.md` และ `state-table-hurry-gosenzo-bells-traps.md` เป็นฐาน อย่าคิด interaction จากชื่อเทสเดิมอย่างเดียว

### 3. เชื่อมเคสเดิมกับ matrix

- ใส่ `evidence` และ `coverage` ทุกแถว
- อ้าง replay/semantic test ที่มีอยู่ อย่าสร้างเคสซ้ำเมื่อช่องเดิมครอบแล้ว
- ทำรายการช่องที่ยังไม่มีเทส จัดลำดับจากผลต่อตาย คะแนน การเปลี่ยนชั้น และสิ่งที่ผู้เล่นพบบ่อย
- ช่องที่ยังหาหลักฐานไม่ได้ให้เขียน `unverified_because` ห้ามเติมว่า verified

### 4. สร้างเคสช่องที่ขาด

- ใช้ natural-input replay ก่อนเมื่อทำได้
- ใช้ poke สำหรับรันสั้นหรือสถานะยาก แต่ต้องมีเหตุผลว่าเข้าถึงสถานะนั้นในเกมจริงได้
- ตรวจทั้งผล gameplay และ guard อินพุต ไม่ดูแค่ภาพ
- ถ้าเทียบ MAME ให้ใช้ input และ cat choices เดียวกัน หยุดที่เฟรมแรกที่ต่าง
- เพิ่มเคสใน `tests/cases/` เมื่อเหมาะกับ pixel comparison หรือเพิ่ม semantic test ใน `tests/check_range_and_assets.py` เมื่อเหมาะกับ state/ผล gameplay

## เกณฑ์ตรวจก่อนส่งต่อ

```bash
make reimpl
make test-attract
python3 tests/check_range_and_assets.py
python3 tests/check_trace_state.py
python3 tests/check_state_catalog.py
python3 tests/check_scenarios.py
python3 tests/check_rom_probe.py
git diff --check
```

ถ้าแก้เฉพาะเอกสารให้รัน `check_rom_probe.py` และ `git diff --check` อย่างน้อย อย่าเขียนว่าชุดอื่นผ่านถ้าไม่ได้รัน

## ก่อนจบ session

- อัปเดต `handoff.md` บนสุดของส่วนบันทึกตาม `AGENTS.md`: ทำอะไร ตรวจอะไร อะไรยังไม่เสร็จ ข้อควรรู้ และงานถัดไป พร้อมลายเซ็น
- ใน matrix ให้มีช่องที่ยังไม่มีเทสชัดเจน อย่าปิดงานโดยอ้างว่าเขียน inventory แล้ว
- เก็บภาพ ล็อก raw ROM และผล probe ใน `build/` นอก Git
- อย่าเพิ่ม `mame/`, `run.sh` หรือ `third_party/mc6809/` ใน commit ถ้าไม่ได้ตั้งใจ
- commit เมื่อเจ้าของงานสั่ง อย่า force push และอย่าเขียนทับงาน remote
