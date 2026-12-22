# Defold case: เทสของการเปลี่ยนแปลงที่เจ้าของงานยอมรับแล้ว

หนึ่งไฟล์ `NAME.yaml` ต่อหนึ่งรันของเกม Defold ที่เขียนขึ้นเพื่อแสดงการเปลี่ยนแปลงหนึ่งข้อใน `defold/divergences.yaml`
- ใช้เมื่อเคสเดิมใน `tests/cases/` ไม่ได้เล่นผ่านจุดที่เปลี่ยน หรือแสดงได้ไม่ชัด
- ผลของรันถูกล็อกไว้ที่ `tests/intent-defold/NAME.intent.jsonl.gz` ด้วย `tools/defold/lock.py NAME` หลังเจ้าของงานยอมรับ
- `tests/check_defold_divergences.py` (ใน `make test-defold`) ตรวจทุกสเต็ปจากนั้นเป็นต้นไป ดูขั้นตอนใน [docs/defold-divergences.md](../../docs/defold-divergences.md)

| ช่อง | ความหมาย |
| --- | --- |
| `name` | ชื่อ case ตรงกับชื่อไฟล์ ห้ามซ้ำกับ `tests/cases/` |
| `divergence` | รหัสรายการใน `defold/divergences.yaml` ที่ case นี้ทดสอบ (เช่น `D001`) |
| `purpose` | case นี้พิสูจน์อะไร เช่น "กระแทกแมวด้วยประตูได้ 100 คะแนน (คะแนน 920 ที่สเต็ป 1407)" |
| `steps` | ช่วงสเต็ปที่เทียบ `A-B` เกมรันตั้งแต่สเต็ป 0 ถึง B โดยเริ่มแบบเกมจริง คือสเต็ป 0 อยู่ที่ title ไม่มีหน้าเช็คเครื่อง (`--game-start`) |
| `inputs` | รายการ `"STEP BUTTON press\|release"` นับเป็นสเต็ปของเกม (ปุ่ม: `start1`, `p1_left`, `p1_right`, `p1_button`) ว่างได้ |
| `round`, `scene`, `poke`, `cat_choices` | ตัวเลือกเดียวกับ `--round`, `--scene`, `MAPPY_TEST_POKE` และ `--cat-choices` ของ `tools/defold/mappy-headless` (ไม่บังคับ) |
