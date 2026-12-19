# แผนและสถาปัตยกรรมชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา (Intent-Verification Baseline Plan)

สถานะ: **เสร็จสมบูรณ์ครบทั้ง 4 / 4 เฟส — พร้อมใช้งานชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา (`make test-intent`) สำหรับการพัฒนาต่อยอด** (อัปเดต 2026-12-20 บนสาขา `intent-baseline`)

## เป้าหมายและบทบาทหลังรวมสาขา `refactor`

หลังจากรวมงานจากสาขา `refactor` (`9d84342`, `dac5930`) ตัวเกมใน `reimpl/` ได้ถอดโค้ดจำลองวงจรวิดีโอ VRAM, บัฟเฟอร์สไปรต์ดีเลย์ 1 จังหวะ, อาการวาดฉากแหว่งกลางเฟรม และรีจิสเตอร์ 8 บิตของบอร์ดเดิมออกทั้งหมด และปลดแอกการเทียบ `pixel-diff` รายเฟรมกับ MAME ตามข้อยกเว้นทั้ง 7 หมวดใน [pixel-diff-exceptions.md](pixel-diff-exceptions.md)

ชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาชุดนี้จึงทำหน้าที่เป็น **เกณฑ์กันถดถอยหลักของสถาปัตยกรรมเกมสมัยใหม่** ควบคู่กับ `tests/check_transition_matrix.py` โดยมีเป้าหมายคือ:
- **ไม่พึ่งพา MAME, ไม่ต้องมีไฟล์ ROM, และไม่ผูกกับพิกเซลหรือชุดกราฟิกของ Namco**
- ล็อก **"เจตนาของเกม"** ทั้ง 3 ด้าน (`state` + `draw` ทั้ง 8 เลเยอร์ + `sfx`) จากฐานโค้ด `reimpl/` สมัยใหม่ที่ผ่านการพิสูจน์ Transition Matrix ครบทั้ง 5 ชุด (`81/81`, `30/30`, `63/63`, `0` violations) แล้ว
- ทำให้สามารถ **เปลี่ยนกราฟิก ฟอนต์ สี เสียง หรือพอร์ตไปเอนจินอื่น (เช่น Defold / Lua)** เพื่อพัฒนาต่อยอดเป็นเกมของตัวเองได้อย่างอิสระ โดยมั่นใจ 100% ว่า pacing, ฟิสิกส์, AI, จังหวะแอนิเมชัน, กล้อง และลำดับการวาดทับซ้อนจะไม่ถดถอยแม้แต่ 1 สเต็ป

---

## หลักการออกแบบสำคัญ (สอดคล้องกับสถาปัตยกรรม Double-Buffered หลัง `refactor`)

1. **ดักจับที่เส้นแบ่งเจตนา (Intent Boundary) แบบ Double-Buffered Coherent หลังจบสเต็ป:**
   - บนสถาปัตยกรรมใหม่ไม่มี `take_same_frame_tiles()`, `same_frame`, หรือ `HouseBuild` / `bg_clip_w` อีกต่อไป ลูปเกมเดิน `session.step()` แล้วรวบรวมใบสั่งวาดจากสถานะเดียวกันตรงๆ
   - ในโหมด `--trace-intent` จะเก็บทั้ง `StateSnapshot`, `FrameDrawList` (`collect_draw_commands`) และ `Sound Events` (`drain_sfx`) **หลังจบ `session.step()` พร้อมกันในจังหวะเดียว** เพื่อให้ `state`, `draw` และ `sfx` สอดคล้องกัน 100% (โดยไม่ไปแก้จังหวะของ `--trace-state` เดิมที่จับก่อน `step()` เพื่อรักษาความเข้ากันได้กับ `tools/transition-matrix.py` และ `tests/check_trace_state.py`)
   - โหมด `--trace-intent` จะไม่เรียก `SDL_Init`, ไม่สร้างพื้นผิววาดภาพ (ต่างจาก `--dump-frames` ที่ใช้ซอฟต์แวร์เรนเดอร์เพื่อวินิจฉัยภาพ) และไม่โหลดไฟล์ `.png` / `.ttf` / `.wav` แม้แต่ไฟล์เดียว
2. **เก็บความหมาย ไม่เก็บพิกเซลหรือค่าสี RGB ดิบ:**
   - **วัตถุใช้รูป (`ImageDrawCmd`):** ตรวจรหัสบทบาทภาพ (เช่น `"sprites/mappy"`), เลขท่า `frame_index`, การหัน `flip_h`/`flip_v`, ขอบเขตตัดภาพ `frame_w`/`src_y`/`src_h`, ตำแหน่งบนผืนผ้าใบอ้างอิง `224×288`, และลำดับชั้นการวาด (`bg_images`, `hud_images`, `sprites`, `fg_images`)
   - **วัตถุวาดด้วยโค้ด (`TrampolineDrawCmd`, `DoorDrawCmd`):**
     - แทรมโพลีน: ตำแหน่ง `rel_x`, `rel_y`, `rel_w`, ระยะโค้งยุบตัว `dip`, สถานะขาด `torn`
     - ประตู: ตำแหน่ง `rel_x`, `rel_y`, จังหวะบานเหวี่ยง `progress`, ประเภท `is_power`, ทิศบานพับ `opens_right`, ดัชนีสี `closed_color_idx` และ `leaf_color_idx`
   - **ข้อความและบทบาทสี (`TextDrawCmd` / สีแทรมโพลีน):** แปลงค่า `RgbColor` เป็น **รหัสบทบาทสีเชิงความหมาย (`color_role`)** (เช่น `"tramp_stage_0".."tramp_stage_3"`, `"cream"`, `"yellow"`) เพื่อให้เปลี่ยนเฉดสีของธีมภาพใหม่ในอนาคตได้โดยเทสต์ไม่พัง
   - **ปฏิบัติตามกฎโค้ดสะอาด (`--clean-source-only`):** โค้ด C++ ที่เพิ่มใน `reimpl/src/` ห้ามใช้คำต้องห้ามตามเกณฑ์ใหม่ของ `refactor` (เช่น ห้ามใช้คำว่า `palette`, `tile`, `tiles`, `ram`, `rom`, `arcade`, หรือตั้งชื่อตัวแปร `*_frames` ในชั้นเกม)
   - **พิกัดตัวเลขคงที่ข้ามแพลตฟอร์ม:** เข้ารหัสพิกัดสัมพัทธ์และทศนิยมด้วยความละเอียดคงที่ เพื่อป้องกันปัญหาทศนิยมแกว่งเมื่อพอร์ตข้ามภาษา (C++ ↔ Lua)
3. **ไฟล์ Baseline เล็กใน Git แต่อธิบายจุดพังเป็นภาษามนุษย์ได้ทันที:**
   - บันทึกแบบ **Delta Intent Stream บีบอัด (`.intent.jsonl.gz`)** โดยสเต็ปแรกเก็บสถานะเต็ม และสเต็ปถัดไปเก็บเฉพาะส่วนที่เปลี่ยนจากสเต็ปก่อนหน้า
   - เมื่อเทสต์พัง เครื่องมือคลายข้อมูลในหน่วยความจำแล้วชี้ฟิลด์ที่เพี้ยนได้ทันทีโดยไม่ต้องมี MAME (เช่น `Step 1660: draw.sprites[5].frame_index expected 2, got 1` หรือ `state.mappy.y expected 40.000, got 41.000`)

---

## การแบ่งงานออกเป็น 4 เฟส

แบ่งงานเป็น 4 เฟสเรียงตามลำดับ โดยจบแต่ละเฟสจะมีผลลัพธ์ที่จับต้องและตรวจทานความเข้าใจได้ก่อนก้าวไปเฟสถัดไป:

### เฟส 1: นิยามสัญญาข้อมูลเจตนา และโหมดส่งออกไร้เรนเดอร์ (`--trace-intent`) — เสร็จแล้ว

- **สิ่งที่ทำแล้ว:**
  1. กำหนดสคีมา JSON มาตรฐานของ 1 สเต็ป (`{"step", "state", "draw", "sfx"}`) ใน `reimpl/src/app/headless_runner.cpp`:
     - `state`: สถานะเกมหลังจบ `session.step()` (`StateSnapshot`)
     - `draw`: ใบสั่งวาดครบทั้ง 8 เลเยอร์ (`bg_images`, `bg_doors`, `bg_trampolines`, `bg_texts`, `hud_images`, `sprites`, `fg_images`, `fg_texts`) โดยแปลงพิกัดสัมพัทธ์เป็นพิกัดผืนผ้าใบอ้างอิง `224×288` (`x`, `y`, `w`, `h` ความละเอียดทศนิยม 3 ตำแหน่ง) และแปลง `RgbColor` เป็นรหัสบทบาทสีเชิงความหมาย `color_role` (`green`, `blue`, `yellow`, `red`, `ice_white`, `cream`, `orange`, `pink`, `cyan`, `white`, `custom` สำหรับข้อความ และ `tramp_stage_0..3`, `custom` สำหรับแทรมโพลีน)
     - `sfx`: รายการคำสั่งเสียงที่เกิดขึ้นในสเต็ปนั้น (รองรับการเปิดคู่กับ `--trace-state` พร้อมกันโดยไม่แย่งคิว `drain_sfx`)
  2. เพิ่มตัวเลือก `--trace-intent <path>` ใน `reimpl/mappy --headless` (`cli_options.hpp`, `cli_options.cpp`, `headless_runner.cpp`) โดยไม่เรียก `SDL_Init`, ไม่สร้าง `SdlRenderer` และไม่อ่านไฟล์สื่อ `.png` / `.ttf` / `.wav` แม้แต่ไฟล์เดียว (อ่านเฉพาะตารางสคริปต์ข้อความ `assets/data/*.tsv` ของฉาก attract)
  3. เพิ่มชุดทดสอบอัตโนมัติของเฟส 1 ใน `tests/check_trace_state.py` (`check_reimpl_trace_intent`) ตรวจการรันแบบไร้ไฟล์ `.png`/`.ttf`/`.wav`, ความครบถ้วนของทั้ง 8 เลเยอร์, การปลอดค่า RGB ดิบ, ความสอดคล้องหลังสเต็ป (`intent[t].state == state_trace[t+1]`) และการรักษาคิว `sfx`
- **ผลตรวจจบเฟส 1:** ผ่านครบทุกข้อ (`check_range_and_assets.py --clean-source-only`, `check_trace_state.py`, `check_transition_matrix.py`)

### เฟส 2: เครื่องมือเปรียบเทียบ (`tools/intent-check.py`), Pilot 3 เคส และการทดลองแกล้งทำพัง — เสร็จแล้ว

- **สิ่งที่ทำแล้ว:**
  1. สร้างไลบรารีกลาง `tools/lib/intent_baseline.py` และเครื่องมือ CLI `tools/intent-check.py` รองรับ 2 คำสั่งหลัก (`record` / `verify`) พร้อมการเข้ารหัสแบบ Delta 2 ชั้นบีบอัด gzip ที่ deterministic ระดับบิต (`mtime=0`, ฟอร์แมต `mappy-intent-v1`), การเทียบค่าแบบเข้มงวดแยก `bool` ออกจาก `int` และ tolerating ทศนิยม `1e-6`, และการพิมพ์รายงาน diff รายฟิลด์พร้อมป้ายชื่อวัตถุ (เช่น `draw.sprites[5]("sprites/mappy").frame`)
  2. บันทึก **Pilot 3 เคสตัวแทน** ใน `tests/intent/` (รวม **10,418 สเต็ป, 356.4 KB** และตรวจยืนยันว่า record ซ้ำได้ SHA-256 ตรงกันทุกไบต์):
     - `tests/intent/idle.intent.jsonl.gz` (`5,902` สเต็ป, `253.8 KB`)
     - `tests/intent/replay-pilot-s5-bell.intent.jsonl.gz` (`1,705` สเต็ป, `47.4 KB`)
     - `tests/intent/replay-pilot-s5-bonus-goro.intent.jsonl.gz` (`2,811` สเต็ป, `55.1 KB`)
  3. สร้างชุดทดสอบพิสูจน์เครื่องมือ `tests/check_intent_baseline.py` ครบทั้ง:
     - การทดสอบ codec, `equal_strict`, และความ deterministic ของไฟล์ `.intent.jsonl.gz`
     - **ด้านจับบั๊ก (Negative Tests 8 มิติ + CLI):** แกล้งแก้ `frame`, `flip_h`, สลับลำดับ z-order (`sprites/bell` ↔ `sprites/item_scores`), ระยะยุบแทรมโพลีน `dip`, จังหวะเหวี่ยงประตู `progress`, ตำแหน่งกล้อง `scroll_px`, พิกัดตัวละคร `state.mappy.y`, และเสียง `sfx` ที่สเต็ป `1659` → จับได้และชี้ชื่อฟิลด์ถูกครบทั้ง 8 มิติ (และ CLI `verify` คืน exit `1` พร้อมรายงาน diff)
     - **ด้านอิสระทางกราฟิก (Media-Independence Test):** รัน `intent-check.py verify` ทั้ง 3 เคส Pilot ด้วยโฟลเดอร์ `--assets` ที่มีเฉพาะ `data/*.tsv` และใส่ไฟล์ปลอมที่ไม่ใช่ `.png`/`.ttf`/`.wav` → ผ่าน `3/3` (`10,418` สเต็ป)
- **ผลตรวจจบเฟส 2:** ผ่านครบทุกข้อ (`check_intent_baseline.py`, `intent-check.py verify`, `check_range_and_assets.py --clean-source-only`, `check_trace_state.py`, `check_transition_matrix.py`)

### เฟส 3: ผนึกฐานอ้างอิงครบทั้ง 57 เคส และผูกกับ Transition Matrix 5 ชุด — เสร็จแล้ว

- **สิ่งที่ทำแล้ว:**
  1. เพิ่มการทำงานแบบขนานด้วยหลายโปรเซส (`--jobs` / `-j`, ค่าเริ่มต้น `min(16, os.cpu_count() or 1)`) ใน `tools/intent-check.py` ทั้งโหมด `record` และ `verify` โดยรักษาลำดับผลลัพธ์ตามชื่อเคสให้คงที่ (deterministic output order)
  2. บันทึกไฟล์ `.intent.jsonl.gz` ครบทั้ง **57 เคส** ใน `tests/intent/` (รวม **149,745 สเต็ป** จาก 192,671 สเต็ปที่จำลอง, ขนาดรวม **7,002.8 KB / 6.84 MB**, `7,170,891` ไบต์) จากพฤติกรรมสะอาดของสถาปัตยกรรมหลัง `refactor` พร้อมยืนยัน:
     - `record --all` ใช้เวลา `10.70s` / `11.74s` และได้ค่า **SHA-256 ตรงกันทุกไบต์ครบทั้ง 57 ไฟล์** เมื่อบันทึกซ้ำ
     - ไฟล์ Pilot 3 เคสจากเฟส 2 (`idle`, `replay-pilot-s5-bell`, `replay-pilot-s5-bonus-goro`) ไม่เปลี่ยนแปลงแม้แต่ไบต์เดียว
     - `verify --all` ใช้เวลา **`13.23s`** สำหรับครบทั้ง 57/57 เคส (149,745 สเต็ป)
  3. ขยาย `tests/check_intent_baseline.py` (21 รายการ) ให้ตรวจความครบถ้วนของ 57 เคสแบบไม่มีไฟล์ขาดหรือไฟล์เกิน, ตรวจ header ของทั้ง 57 ไฟล์ให้ตรงกับ YAML (`149,745` สเต็ป), ตรวจความสอดคล้องกับรายการเคสของ `tools/transition-matrix.py` (56 เคส cold-boot + `name-entry-tail`), ตรวจ CLI `verify --all` กับโฟลเดอร์ว่าง (คืน exit `1` และ `0/57`), และตรวจอิสระทางสื่อ `.png`/`.ttf`/`.wav` **ครบทั้ง 57 เคส**
- **ผลตรวจจบเฟส 3 (ไร้ MAME ทั้งหมด):**
  - `python3 tests/check_intent_baseline.py`: ผ่านครบ 21 รายการ (รวม `57/57`, `149,745` สเต็ปด้วยไฟล์สื่อปลอม)
  - `python3 tools/intent-check.py verify --all`: ผ่าน `57/57` (`149,745` สเต็ป, `13.23s`)
  - `python3 tools/transition-matrix.py check --no-cache` และ `python3 tests/check_transition_matrix.py`: ผ่านครบ (`Layer 1A: 81/81`, `Layer 1B: 30/30`, `Layer 2: 63/63`, `0` violations จาก 56 เคส)
  - `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
  - `python3 tests/check_trace_state.py`: ผ่านทั้งหมด

### เฟส 4: ประตูตรวจประจำวันไร้ MAME (`make test-intent`) และคู่มือใช้งานต่อยอด — เสร็จแล้ว

- **สิ่งที่ทำแล้ว:**
  1. เพิ่มเป้าหมาย `test-intent` ใน `Makefile` เพื่อรันชุดตรวจมาตรฐานทั้ง 5 ด่านของสถาปัตยกรรมสมัยใหม่ที่ไม่พึ่ง MAME, ROM หรือไฟล์สื่อ `.png`/`.ttf`/`.wav` ในคำสั่งเดียว:
     - `python3 tests/check_range_and_assets.py --clean-source-only`
     - `python3 tests/check_trace_state.py`
     - `python3 tests/check_transition_matrix.py`
     - `python3 tests/check_intent_baseline.py`
     - `python3 tools/intent-check.py verify --all`
  2. ทดสอบรัน `make test-intent` ทั้งแบบปกติและแบบซ่อนไฟล์จริงพร้อมกันครบทั้ง 10 พาธ (`third_party/mame`, `third_party/mame.git`, `mappy.zip`, `build/master`, `build/transitions/cache`, และไฟล์สื่อทั้งหมด **70 ไฟล์** ใน `assets/{sprites,house,ui,fonts,audio}` — 48 PNG + 1 TTF + 21 WAV โดยเหลือเฉพาะตารางสคริปต์ข้อความ `assets/data/*.tsv` 3 ไฟล์สำหรับฉาก attract) แล้วยืนยันว่าคืนสภาพไฟล์เดิมครบทุกพาธ
  3. เพิ่มคู่มือใช้งานต่อยอดด้านล่างและสรุปวิธีรัน `make test-intent` ใน `reimpl/README.md`
- **ผลตรวจจบเฟส 4:**
  - `make test-intent` (แบบปกติ): **ผ่านครบทั้ง 5 ด่าน (`exit 0`, `32.44s`)** — `57/57` เคส (`149,745` สเต็ป), `81/81`, `30/30`, `63/63`, `0` violations
  - `make test-intent` (ซ่อน MAME, ROM, `build/master`, แคช transition matrix และไฟล์สื่อ 70 ไฟล์): **ผ่านครบทั้ง 5 ด่าน (`exit 0`, `46.92s`)** รวมการสแกน transition matrix แบบไม่ใช้แคชทั้ง 56 เคสและการตรวจเจตนา 57/57 เคส
  - `python3 tools/pixel-diff.py --program reimpl/mappy --master idle --master-start 410 --from 802 --to 820`: ผ่านตามปกติ (`Matched 19 frames`) หลังคืนไฟล์ทั้งหมดแล้ว

---

## คู่มือใช้งานต่อยอดสำหรับการพัฒนาเกมต่อในอนาคต

1. **ตรวจสุขภาพโค้ดและเกมเพลย์ประจำวัน (`make test-intent`)**
   - รัน `make test-intent` ได้ทันทีบนเครื่องที่ไม่มี MAME, ไม่มี `mappy.zip` และไม่มีภาพ master เพื่อตรวจทั้งความสะอาดของซอร์สโค้ด (`--clean-source-only`), สคีมา `--trace-state`/`--trace-intent`, กฎเปลี่ยนสถานะ 2 ชั้น (`81/81`, `30/30`, `63/63`, `0` violations), ความครบถ้วนของชุดทดสอบเจตนา, และผลตรวจ `57/57` เคส (`149,745` สเต็ป)
2. **เมื่อเปลี่ยนชุดกราฟิก ฟอนต์ เฉดสี หรือเสียงใหม่ (Reskin / เปลี่ยนธีมเป็นเกมของตัวเอง)**
   - สามารถแก้ไข เปลี่ยน หรือลบไฟล์สื่อใน `assets/{sprites,house,ui,fonts,audio}` (`.png`, `.ttf`, `.wav`) และปรับค่าสี RGB ในชั้นเรนเดอร์ได้อย่างอิสระ โดยคงเฉพาะตารางสคริปต์คิวการแสดงข้อความ 3 ไฟล์ใน `assets/data/*.tsv` ไว้เท่านั้น (ตัวทดสอบตรวจที่ `color_role`, `image`, `frame`, พิกัด และ `sfx` ไม่ตรวจพิกเซลหรือเสียงจริง)
   - หลังเปลี่ยนสื่อแล้วให้รัน `make test-intent` — **ต้องผ่าน `57/57` โดยห้ามสั่ง `record` ทับฐานอ้างอิง** เพื่อยืนยันว่า pacing, ฟิสิกส์, แอนิเมชัน และลำดับการวาดไม่เพี้ยน
3. **เมื่อตั้งใจแก้กติกาเกมเพลย์ ความเร็ว หรือจังหวะเวลาในอนาคต**
   - รัน `python3 tools/intent-check.py verify` เพื่อดู diff รายสเต็ปและรายฟิลด์ว่าเปลี่ยนเฉพาะพฤติกรรมที่ตั้งใจแก้จริง และรัน `python3 tests/check_transition_matrix.py` ยืนยันว่าไม่มีการเปลี่ยนสถานะผิดกฎ
   - จากนั้นสั่งอัปเดตฐานอ้างอิง**เฉพาะเคสที่เปลี่ยนจริง**ด้วย `python3 tools/intent-check.py record <ชื่อเคส...>` แล้วรัน `make test-intent` ยืนยันให้ผ่านทั้งหมดก่อน commit
4. **เมื่อพอร์ตไปเอนจินอื่น (เช่น Defold / Lua)**
   - ให้ตัวรันโหมด headless ของเอนจินใหม่ส่งออก JSONL ตามสคีมา `{"step", "state", "draw", "sfx"}` บนพิกัดตรรกะ `224×288` แล้วสั่งตรวจเทียบกับฐานอ้างอิงชุดเดิมได้ทันที:
     ```bash
     python3 tools/intent-check.py verify --all --program <ตัวรันเอนจินใหม่>
     ```
   - หากมีเครื่องที่ติดตั้ง MAME และยังต้องการเปิดดูภาพเทียบเชิงวินิจฉัย สามารถใช้ `tools/pixel-diff.py --program reimpl/mappy` ตามเดิมได้เสมอ
