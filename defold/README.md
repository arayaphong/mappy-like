# defold/: Mappy บน Defold

โปรเจกต์ Defold ที่พอร์ตเกมจาก `reimpl/` ตาม [docs/defold-port-plan.md](../docs/defold-port-plan.md) ติดตั้งเครื่องมือด้วย `sudo bash tools/defold/setup-defold.sh` (รายละเอียดใน [docs/setup.md](../docs/setup.md) หัวข้อ 1 และ 8)

```bash
tools/defold/build.sh                 # sync assets แล้ว build ทั้งเกมและตัวรันทดสอบ
python3 tests/check_defold_support.py # เทสต์หน่วยของ mappy/support/
python3 tests/check_defold_schema.py  # รูปแบบ trace เทียบกับ reimpl/mappy
python3 tools/intent-check.py verify --all --program tools/defold/mappy-headless
python3 tools/defold/progress.py      # สเต็ปที่ตรงแล้ว เทียบกับ 149,745
MAPPY_DEFOLD_LUAJIT=1 python3 tools/intent-check.py verify idle --program tools/defold/mappy-headless  # รันใน luajit ไม่ต้อง build
python3 tools/defold/still-diff.py --steps 600
```

- `generated/` สร้างโดย `tools/defold/sync-assets.py` และอยู่นอก Git ถ้าเปิดด้วย editor ให้รัน `build.sh` (หรือ `sync-assets.py`) ก่อน
- `mappy/` ลอจิกของเกมเป็น Lua ล้วน พอร์ตจาก `reimpl/src` แบบไฟล์ต่อไฟล์ (`core/`, `app/`, `scenes/`, `world/`) ห้ามเรียก API ของ Defold ฉากที่ยังไม่พอร์ต (credit, story intro, ใส่ชื่อ, รอบโบนัส) ใช้ตัวแทนใน `mappy/scenes/pending.lua`
- `main/game.script` คือเกม ตอนนี้มีแค่โหมดภาพนิ่งสำหรับ `still-diff.py` ส่วน `main/headless.script` คือตัวรันทดสอบที่ `tools/defold/mappy-headless` เรียก (รัน `mappy/app/headless_runner.lua`)
- `render/` ตัววาด draw list บน mesh เดียวลง render target 224×288 แล้วขยายแบบ letterbox
- `mappy/support/` ตัวช่วยตัวเลข MT19937 และตัวเขียน JSON ที่ต้องได้ผลตรงกับ C++ ทุกบิต
