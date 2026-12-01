# Handoff

บันทึกส่งต่องานระหว่างคนและ AI ที่ทำงานในโปรเจกต์นี้ กติกาอยู่ใน [AGENTS.md](AGENTS.md): อ่านก่อนเริ่มงาน และเพิ่มรายการใหม่ไว้บนสุดของส่วน "บันทึก" พร้อมลายเซ็นก่อนจบงานทุกครั้ง

## แบบฟอร์ม

```
### YYYY-MM-DD: หัวข้อสั้นๆ

**สาขาและ commit ล่าสุด** commit ล่าสุดก่อนลงบันทึกนี้ (บันทึกอ้าง commit ของตัวเองไม่ได้ ดู `git log` สำหรับ commit ที่มีบันทึกนี้)
**ทำอะไรไป** ...
**ตรวจแล้ว** ชุดทดสอบหรือคำสั่งที่รัน พร้อมผล
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ...
**ข้อควรรู้** สิ่งที่คนต่อไปจะเจอและอาจพลาด
**งานถัดไป** ...

— ลายเซ็น: AI ตัวใด, ผ่านเครื่องมืออะไร, วันที่, ลิงก์ session หรือรหัสอ้างอิง (ถ้ามี)
```

## บันทึก

### 2026-12-01: ย้าย handoff ไปที่ root

**สาขาและ commit ล่าสุด** `reimpl` ที่ `4966e90`
**ทำอะไรไป** ย้าย handoff จาก `docs/` ไปที่ root และปรับลิงก์กับคำอ้างอิงตำแหน่งไฟล์ใน README, AGENTS และ CLAUDE โดยรักษาบันทึกเดิม
**ตรวจแล้ว** ตรวจตำแหน่งไฟล์และค้นคำอ้างอิงตำแหน่งเดิมใน repository
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้รันชุดทดสอบโปรแกรม เพราะแก้เฉพาะเอกสาร การ commit ก่อนหน้านี้ไม่ได้รับอนุญาต การแก้ไขจึงยังไม่ถูก commit
**ข้อควรรู้** worktree มีการแก้ไข setup และ Makefile จากงานก่อนหน้าที่ยังไม่ได้ commit
**งานถัดไป** D: คลังความรู้ (ข้อมูล) ตาม roadmap

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือใน VS Code, 2026-12-01

### 2026-12-01: ทำตาม setup บน CachyOS และเพิ่มคำสั่ง Arch Linux

**สาขาและ commit ล่าสุด** `reimpl` ที่ `4966e90`
**ทำอะไรไป** เพิ่มคำสั่งติดตั้งแพ็กเกจสำหรับ Arch Linux และ CachyOS ใน `docs/setup.md` พร้อมระบุว่า CachyOS ใช้ `sdl2-compat` แทนแพ็กเกจ `sdl2` เพิ่ม `unzip` ในชุด dependencies เพราะใช้ตรวจรายการ ROM และแก้ `Makefile` ให้ใช้ `git --git-dir` ตอนสร้าง MAME worktree เพื่อให้ทำงานได้เมื่อ Git ตั้ง `safe.bareRepository=explicit`
**ตรวจแล้ว** บน CachyOS x86-64, Python 3.14: ติดตั้ง `python-pillow`, `python-yaml` และ `sdl2_ttf`; `pkg-config` พบครบ 8 โมดูลและ import Pillow/PyYAML ได้; `make -j4 mame` build revision `f34f02505e32c1993c6a782b6814232cbfc74e36` สำเร็จ และรันซ้ำได้ หลังเจ้าของงานเพิ่ม `mappy.zip` แล้ว `-verifyroms` ผ่าน, smoke test ได้ 7,800 เฟรมตามคู่มือ และ `master-record` ทั้ง `idle` และ `coin-start` ตรงกับ digest ที่บันทึกไว้; `python3 tests/check_scenarios.py`, `python3 tests/check_master_av.py` (19 กรณี), `python3 tests/check_mame_trace.py` และ `python3 tests/check_scenarios.py --with-mame` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ทดสอบบน Arch Linux โดยตรงหรือบนเครื่องเปล่า เพราะ CachyOS เครื่องนี้มีบางแพ็กเกจติดตั้งอยู่แล้ว ก่อนมี ROM ได้ลอง `check_scenarios.py` แล้วไม่ผ่านเพราะยังไม่มีภาพ master แต่รันผ่านหลังสร้าง master แล้ว
**ข้อควรรู้** CachyOS ที่ตรวจนี้มี `sdl2-compat` ซึ่งให้โมดูล pkg-config `sdl2`; ROM, ภาพ master และ MAME binary อยู่ในไฟล์ที่ Git ละเว้นตามที่กำหนด จำนวนภาพ `idle` ไม่ซ้ำจาก digest และการบันทึกครั้งนี้คือ 3,203 ภาพ แต่ `docs/master.md` ระบุ 3,202 ภาพ
**งานถัดไป** D: คลังความรู้ (ข้อมูล) ตาม roadmap

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือใน VS Code, 2026-12-01

### 2026-12-01: เอกสาร setup สำหรับเครื่อง Linux ใหม่

**สาขาและ commit ล่าสุด** `reimpl` ที่ `2e9a010`
**ทำอะไรไป** เพิ่ม `docs/setup.md` ขั้นตอนจากเครื่องเปล่าจนเครื่องมือพร้อมใช้: แพ็กเกจ, clone, วาง `mappy.zip`, `make mame`, `-verifyroms`, smoke test, สร้างภาพของ master, รันชุดทดสอบพร้อมผลที่ต้องได้ และตารางปัญหาที่พบบ่อย เพิ่มลิงก์ใน README และ `AGENTS.md`
**ตรวจแล้ว** บนเครื่องของ session นี้ (Ubuntu 24.04.5): `pkg-config` ได้ครบ 8 รายการ, `-verifyroms` ได้ `1 romsets found, 1 were OK.`, Pillow 13.0 กับ PyYAML 6.0 ใช้ได้, smoke test, `master-record` ทั้งสองฉาก และชุดทดสอบทั้งสี่ชุดผ่านใน session นี้ ตัวเลขเวลาในเอกสารมาจากการรันเหล่านั้น
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ลองทำตามเอกสารบนเครื่องที่เปล่าจริงตั้งแต่ต้น (เครื่องนี้มี MAME และแพ็กเกจอยู่แล้ว) ยังไม่ได้ทดสอบกับ Python 3.10–3.12 เพราะเครื่องนี้มีแค่ 3.13 และยังไม่ได้ลองติดตั้ง `python3-pil` กับ `python3-yaml` จาก apt จริง
**ข้อควรรู้** คนแรกที่ทำตามเอกสารบนเครื่องใหม่จริง ควรจดผลและเวลาลง handoff และแก้เอกสารถ้าไม่ตรง
**งานถัดไป** D: คลังความรู้ (ข้อมูล)

— Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-01, session https://claude.ai/code/session_01LBrBzjkTEuT5etKhweUuFa

### 2026-12-01: แก้เอกสารที่ไม่ตรงกันหลังงาน B

**สาขาและ commit ล่าสุด** `reimpl` ที่ `dc379a8` คือ commit ที่เพิ่ม handoff, `AGENTS.md` และ `CLAUDE.md` ต่อจาก `d762f67` ที่บันทึกก่อนหน้าอ้างถึง
**ทำอะไรไป** เจ้าของงานพบว่าเอกสารไม่ตรงกัน จึงตรวจทั้ง `docs/roadmap.md`, `docs/master.md`, README และ handoff แล้วแก้สามจุด
- `roadmap.md` ตาราง "สิ่งที่มีแล้ว" ยังเขียนว่า `idle` มี 7,800 เฟรม แก้เป็นเฟรม 0–6,311 และเพิ่มฉาก `coin-start` กับสองโหมดของ `master-record`
- `roadmap.md` หัวข้อนิยามรอบ ยังเขียนว่า "ตอนนี้ยังเป็น 7,800 เฟรม" แก้เป็นบันทึกใหม่แล้ว
- `master.md` แถวของ `check_master_av.py` ยังเขียน 7,800 และเฟรม 7,799 แก้เป็น 6,312 และ 6,311 ตามชุดทดสอบจริง
- แบบฟอร์ม handoff: ช่อง commit หมายถึง commit ล่าสุดก่อนลงบันทึก
**ตรวจแล้ว** ค้นคำว่า 7,800, 7800, ยังเป็น และ cacafbe0 ในเอกสารทุกไฟล์ จุดที่เหลือเป็นค่าของการรัน MAME สด 7,800 เฟรม (`check_mame_trace.py` และ smoke test) ซึ่งถูกต้องและเขียนกำกับไว้แล้ว `python3 tests/check_scenarios.py` ผ่าน (ไม่ได้รันส่วนที่ใช้ MAME รอบนี้ เพราะไม่ได้แก้โค้ด)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เหมือนรายการก่อนหน้า
**ข้อควรรู้** ข้อความเก่าที่ตกค้างแบบนี้เกิดเมื่อแก้ข้อมูลในที่หนึ่งแต่ไม่ได้ค้นที่อื่น ก่อนจบงาน ให้ค้นตัวเลขหรือชื่อที่เปลี่ยนในเอกสารทุกไฟล์
**งานถัดไป** D: คลังความรู้ (ข้อมูล) ตามรายการก่อนหน้า

— Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-01, session https://claude.ai/code/session_01LBrBzjkTEuT5etKhweUuFa

### 2026-12-01: เครื่องมือ master พร้อม, งาน B (ฉากและการสั่งเล่น) เสร็จ

**สาขาและ commit ล่าสุด** `reimpl` ที่ `d762f67` (push แล้ว) งานก่อนหน้าทั้งหมดอยู่ในประวัติของสาขานี้ สาขา `native-cpp` (ปลายที่ `63227b4`) เก็บ emulator C++ เดิมไว้เป็นประวัติ tag `native-final` สร้างไว้ในเครื่องเดิมแต่ push ไม่ได้เพราะ proxy ของ git ใน session ตัด จึงไม่มีบน origin

**สถานะของโปรเจกต์โดยย่อ**
- แกนของโปรเจกต์ (ตกลง 2026-12-01): reimplement Mappy (US) ด้วย API ระดับสูง ไม่จำลองฮาร์ดแวร์ ผลงานสามอย่างคือ คลังความรู้, เกมใหม่ใน `reimpl/` (C++ กับ SDL2, SDL_image, SDL_mixer แล้วพอร์ตไป Defold ภายหลัง) และเครื่องมือเปรียบเทียบ รายละเอียดอยู่ใน `docs/roadmap.md`
- master คือ MAME `mame0289` ที่ build ด้วย `make mame` (worktree ใน `third_party/mame` อยู่นอก Git)
- เครื่องมือที่มีแล้ว: `master-record` (สองโหมด: ไม่กดปุ่ม และ `--monkey-play`), `pixel-diff` (เทียบทุกพิกเซล ใช้วินิจฉัย), `master-replay` (ตัวแทนโปรแกรมที่ทดสอบ แทรกความผิดได้), `timeline-sheet` (ตารางและภาพ timeline ของฉาก) ข้อเท็จจริงและวิธีใช้อยู่ใน `docs/master.md`
- ฉากที่บันทึกแล้ว: `idle` (เฟรม 0–6,311 การบูตบวกโหมดสาธิตหนึ่งรอบ) และ `coin-start` (3,000 เฟรม หยอดเหรียญ กด start เดินและเปิดประตู) timeline อยู่ใน `docs/scenarios/`
- ยังไม่มี: `reimpl/`, `state-diff`, `asset-rip`, `sound-cut`, `rom-probe`, เสียงใน master ที่บันทึกไว้ และคลังความรู้

**ทำอะไรไปใน session นี้** (ทั้งหมดใน commit ตั้งแต่ M1 ถึง `d762f67`)
- ตรวจ setup ของ environment และ build MAME, ทำ trace ภาพและเสียงจาก MAME (M1–M3), ตัวเปรียบเทียบ (M5)
- เปลี่ยนแผนตามเจ้าของงาน: เลิกแก้ emulator เดิม แยกสาขา `reimpl` ที่ไม่มีโค้ด Native แล้วเขียน roadmap ใหม่ตามแกนสามข้อ
- master ที่บันทึกไว้ (digest ใน Git ภาพนอก Git), ตั้งชื่อชุดเครื่องมือ, timeline ของฉาก
- งาน B: ไฟล์ฉาก YAML, ตัวตรวจสถานการณ์ `title`/`credit`/`ready`, monkey-play, ช่วงเฟรม `from`/`to`, จุดหยุดตามรอบ, เหตุการณ์ปุ่มที่ตรึงเป็นเฟรม (`NAME.inputs`) และ `pixel-diff --input`

**ตรวจแล้ว** (2026-12-01 บนเครื่อง cloud ของ session)
- `python3 tests/check_scenarios.py --with-mame` ผ่านทั้ง 16 ข้อ
- `python3 tests/check_master_av.py` ผ่าน 19 กรณี
- `python3 tests/check_mame_trace.py` ผ่าน
- `python3 tools/master-record.py idle` และ `--monkey-play coin-start` ได้ผลตรงกับ Git

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เสียงใน master ที่บันทึกไว้ (งาน A) ยังไม่ทำ ตอนนี้เทียบเสียงได้เฉพาะ `pixel-diff --live-mame`
- ตัวตรวจสถานการณ์มีแค่สามตัว ยังไม่มีตัวตรวจ "กำลังเล่น", "ตาย" หรือ "ผ่านด่าน" แบบตรงตัว
- งาน C (`--from/--to/--checkpoint` ของตัวเปรียบเทียบ) ยังไม่ทำ แต่ `pixel-diff` รองรับ master ที่เริ่มกลางทางแล้ว
- คำอธิบายบางช่วงใน timeline ยังเป็นข้อสันนิษฐานและเขียนไว้ว่ายังไม่ยืนยัน เช่น ช่วง `boot-sprite-test`

**ข้อควรรู้**
- **sound hook ของ MAME รั่ว:** ใน `mame0289` การเปิด `sound.hook` ทำให้หน่วยความจำของ Lua โตราว 100 KB ต่อเฟรม แม้ callback ไม่ทำอะไร `master-record` จึงปิดเสียง (`MAPPY_AUDIO=0`) ถ้าทำงาน A ต้องหาทางเลี่ยงก่อน เครื่องเคยหน่วยความจำเต็มเพราะเรื่องนี้
- **จังหวะปุ่ม:** ค่าที่ตั้งด้วย `field:set_value` ใน callback ของ VBlank c จะเข้าพอร์ตที่ VBlank c+1 เหตุการณ์ของเฟรม F จึงตั้งใน callback F−2 ผลบนจอช้าไปอีกหนึ่งเฟรม
- **ภาพ ณ callback จบเฟรมเป็นของเฟรมก่อนหน้า** เพราะ MAME สลับ bitmap ก่อนเรียก Lua
- **PyYAML อ่านคีย์ `on` เป็น `True`** `tools/lib/play.py` แปลงกลับให้แล้ว อย่าเอาออก
- **รอบโหมดสาธิตไม่ซ้ำทุกพิกเซล** รอบเริ่มที่ "NAMCO PRESENTS." (เฟรม 802 และรอบสองที่ 6,312 ห่างกัน 5,510 เฟรม)
- **ช่วงนิ่งตอนถูกแมวจับ** ยาวราว 101–102 เฟรมเท่ากันทั้งโหมดสาธิตและเล่นจริง เป็นพารามิเตอร์ที่ `reimpl/` ต้องทำให้เหมือน
- **ไฟล์ที่ต้องสร้างในเครื่องใหม่:** `mappy.zip` ที่ root (ไม่อยู่ใน Git), `make mame` (ราว 10 นาที) แล้ว `python3 tools/master-record.py idle` และ `python3 tools/master-record.py --monkey-play coin-start` เพื่อสร้างภาพใน `build/master/`
- **dependency:** เครื่องที่ใช้ build MAME มี SDL2 2.30 แล้ว แต่ยังไม่ได้ติดตั้ง SDL_image และ SDL_mixer สำหรับ `reimpl/` ชุดทดสอบใช้ Pillow และ PyYAML

**งานถัดไป** ตามลำดับใน roadmap คือ D: คลังความรู้ (ข้อมูล) เริ่มจากตาราง RAM ต้องคุยกับเจ้าของงานเรื่องโครง ที่เก็บ หมวด และรูปแบบก่อนลงมือ หลังจากนั้นคือ E (`state-diff`) และ F (assets) ซึ่งทำคู่ขนานกันได้

— Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-01, session https://claude.ai/code/session_01LBrBzjkTEuT5etKhweUuFa
