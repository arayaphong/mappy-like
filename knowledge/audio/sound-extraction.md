---
id: sound-extraction
title: วิธีตัดและแปลงเสียงจาก MAME master เป็นไฟล์ WAV (sound-cut)
category: audio
confidence: verified
sources:
  - tools/sound-cut.py
  - tools/mame/trace.lua
  - tests/masters/sounds.sha256
  - knowledge/audio/sound-cpu-and-15xx.md
verify_cmd: python3 tools/sound-cut.py
updated: 2026-12-02
---

# วิธีตัดและแปลงเสียงจาก MAME master เป็นไฟล์ WAV (`sound-cut`)

เอกสารนี้อธิบายขั้นตอนการดึงสัญญาณเสียงดิบของชิป **Namco 15XX** ออกจาก MAME master ที่ไม่แก้ไข และแปลงเป็นไฟล์ `.wav` มาตรฐานสำหรับใช้งานจริงใน Defold ผ่านเครื่องมือ [`tools/sound-cut.py`](../../tools/sound-cut.py)

## 1. แหล่งสัญญาณเสียงจาก MAME (`tools/mame/trace.lua`)

- เมื่อรัน MAME ด้วย `-autoboot_script tools/mame/trace.lua` โดยไม่ตั้ง `MAPPY_AUDIO=0`, สคริปต์จะรับเอาต์พุตดิบจากอุปกรณ์ `:namco` (`namco_15xx_device`) ก่อนผ่านการมิกซ์หรือรีแซมเปิลของระบบปฏิบัติการ
- สัญญาณที่ได้มีความถี่ **`192,000 Hz`** โมโน (ตรงกับ `3,168` ตัวอย่างต่อเฟรม VBlank ที่ `16.5 ms` พอดี)
- แต่ละตัวอย่างถูกคูณด้วย `1,024` (`namco.h MIX_RES` สำหรับ 8 ช่องเสียง) เป็นเลขจำนวนเต็มมีเครื่องหมาย 16 บิตในช่วง **`[-1,024 .. +1,024]`** (เก็บในเรคคอร์ด `MPNF` เวอร์ชัน 2 ต่อท้าย raster ของแต่ละเฟรม)
- การจำกัดช่วงเฟรมด้วยตัวแปรแวดล้อม **`MAPPY_FROM`** (เฟรมเริ่ม) และ **`MAPPY_FRAMES`** (จำนวนเฟรมทั้งหมดตั้งแต่บูต = เฟรมสุดท้าย + 1) ช่วยให้ MAME รันข้ามช่วงต้นโดยไม่เขียนดิสก์ และหลีกเลี่ยงปัญหา Lua sound-hook memory leak ในการจับเสียงช่วงสั้นๆ

## 2. การลดอัตราสุ่ม (Decimation) และการสเกลความดัง

`tools/sound-cut.py` แปลงสตรีม `192,000 Hz` เป็นไฟล์ WAV มาตรฐาน **`48,000 Hz`, 16-bit signed PCM (`little-endian`), mono** ด้วยขั้นตอนที่ทำซ้ำได้ตรงกันทุกบิต (deterministic):

1. **Box-average 4:1 (`192,000 / 4 = 48,000 Hz`):**
   - รวมทุก `4` ตัวอย่างติดกันแล้วหาค่าเฉลี่ย (`avg = (s0 + s1 + s2 + s3) / 4`)
   - ได้ **`792` ตัวอย่างต่อ 1 เฟรม VBlank** พอดี ไม่มีเศษทศนิยม (อัตราหารลงตัว `3,168 / 4 = 792`)
2. **สเกลความดัง `×32`:**
   - ช่วงเต็มสเกลของ 15XX คือ `[-1,024 .. +1,024]` เมื่อคูณ `32` จะแมปเข้ากับช่วง 16-bit PCM `[-32,768 .. +32,767]` พอดีโดยไม่เกิด clipping (พร้อม clamp กันขอบบนที่ `32,767`)
   - ตัวอย่าง: เสียงเด้งแทรมโพลีนมี peak ดิบ `192` -> หลังสเกลเป็น `6,144` (ราว `-14.5 dBFS`) คมชัดและยังเหลือ headroom สำหรับมิกซ์หลายเสียงพร้อมกัน
3. **การตรวจสอบความถูกต้อง (Digest):**
   - ไฟล์ `.wav` ที่สร้างใน `assets/` ถูกคำนวณ SHA-256 และบันทึกไว้ใน [`tests/masters/sounds.sha256`](../../tests/masters/sounds.sha256)
   - รัน `python3 tools/sound-cut.py` เพื่อตรวจซ้ำกับ MAME หรือ `python3 tools/sound-cut.py --update` เมื่อเพิ่มคลิปเสียงใหม่ใน `IDLE_CLIPS`

## 3. รายการคลิปเสียงที่ตัดใช้งานจริงแล้ว (`assets/local/game/audio/`)

| ไฟล์ WAV | ช่วงเฟรม master (`idle`) | ความยาว | ขนาดไฟล์ | Peak ดิบ (15XX) | จุดที่ใช้งานใน Defold |
| --- | ---: | ---: | ---: | ---: | --- |
| `assets/local/game/audio/sfx_trampoline.wav` | `2,153–2,167` (`15` เฟรม) | `0.248 s` | `23,804 B` | `192` | `HowtoScene`: เด้งแทรมโพลีนปล่องซ้าย (`2,153`) และปล่องขวา (`3,171`) |
| `assets/local/game/audio/sfx_microwave.wav` | `2,616–2,729` (`114` เฟรม) | `1.881 s` | `180,620 B` | `96` | `HowtoScene`: ยิงคลื่นไมโครเวฟจากประตูพลัง (`2,616`) |
| `assets/local/game/audio/sfx_item.wav` | `2,920–2,936` (`17` เฟรม) | `0.281 s` | `26,972 B` | `96` | `HowtoScene`: เก็บของสะสมทั้ง 10 ชิ้น (`2,920` .. `3,421`) |

## 4. การเล่นเสียงใน Defold

`tools/defold/sync-assets.py` เตรียมทรัพยากรเสียงให้เกม ส่วน `defold/main/audio.lua` รับเหตุการณ์จาก `drain_sfx` แล้วเรียกใช้ sound components ใน `generated/audio.go`

- ชื่อเสียงอย่างเดียวเล่นหนึ่งครั้งและเล่นซ้อนได้
- `loop:NAME` เปิดเสียงวนหากยังไม่เล่นอยู่
- `stop:NAME` หยุดเสียงชื่อนั้นทุกตัว
- `stop_all` หยุดเสียงทั้งหมดและออกจากสถานะพักเสียง
