# defold/: Mappy บน Defold

โปรเจกต์ Defold ที่พอร์ตเกมจาก `reimpl/` ตาม [docs/defold-port-plan.md](../docs/defold-port-plan.md) ติดตั้งเครื่องมือตาม [docs/setup.md](../docs/setup.md) หัวข้อ 8

```bash
tools/defold/build.sh                 # sync assets แล้ว build ทั้งเกมและตัวรันทดสอบ
python3 tests/check_defold_support.py # เทสต์หน่วยของ mappy/support/
python3 tools/defold/still-diff.py --steps 600
```

- `generated/` สร้างโดย `tools/defold/sync-assets.py` และอยู่นอก Git ถ้าเปิดด้วย editor ให้รัน `build.sh` (หรือ `sync-assets.py`) ก่อน
- `main/game.script` คือเกม ตอนนี้มีแค่โหมดภาพนิ่งสำหรับ `still-diff.py` ส่วน `main/headless.script` คือตัวรันทดสอบที่ `tools/defold/mappy-headless` เรียก
- `render/` ตัววาด draw list บน mesh เดียวลง render target 224×288 แล้วขยายแบบ letterbox
- `mappy/support/` ตัวช่วยตัวเลข MT19937 และตัวเขียน JSON ที่ต้องได้ผลตรงกับ C++ ทุกบิต
