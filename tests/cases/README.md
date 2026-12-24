# เคสทดสอบ Defold

แต่ละไฟล์ YAML เก็บอินพุตและช่วงเฟรมอ้างอิงจากต้นฉบับ อ่านผ่าน `tools/lib/cases.py` และทดสอบด้วย `make test-intent` ดู [ความครอบคลุม](../../docs/coverage-plan.md)

| ช่อง | ความหมาย |
| --- | --- |
| `name` | ชื่อ case ตรงกับชื่อไฟล์ |
| `scenario` | ปุ่มที่ MAME ใช้: `tests/masters/SCENARIO.inputs` (เช่น `coin-start`, `states/two-player`) ถ้าไม่มีไฟล์คือไม่กดปุ่ม (`idle`) |
| `mame_poke` | รายการ `FRAME:ADDR=VAL[,ADDR=VAL]` ที่ตั้งค่า RAM บน MAME (รูปแบบเดียวกับ `rom-probe.py --poke`) ว่างได้ |
| `extra_inputs` | ปุ่มที่กดเพิ่มจากไฟล์ของ `scenario` รายการ `"FRAME BUTTON press\|release"` (เช่น ใส่เหรียญระหว่างป้อนชื่อ) ว่างได้ |
| `compare` | วิธีเทียบในบันทึกเดิม `pixel-diff`, `poke-master` หรือ `custom` |
| `compared` | ช่วงเฟรมของ MAME `A-B` ที่เทียบภาพแล้วตรง |
| `skip` | เฟรมที่เว้นไว้ พร้อมเหตุผล ทุกเฟรมที่อยู่ระหว่างช่วงใน `compared` ต้องอยู่ที่นี่ |
| `master_start` | เฟรมของ MAME ที่ตรงกับสเต็ป 0 ของ Defold (ค่าเริ่มต้น 410 คือหลังตู้ตรวจตัวเองตอนเปิดเครื่อง) |
| `defold_poke` | ค่าที่ตั้งผ่าน `MAPPY_TEST_POKE` เพื่อจำลองสถานะของ `mame_poke` |
| `cat_choices` | ทางเลือกของแมวที่บันทึกไว้ |
| `setup` | ใช้ `name-entry` ในเคสที่ต้องเตรียมสถานะป้อนชื่อเป็นพิเศษ |
