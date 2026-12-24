# แผนสำรวจสถานะของเกม (state catalog)

[states.yaml](../knowledge/maps/states.yaml) เชื่อมข้อมูลสถานะของต้นฉบับกับโมดูล Lua ใน `defold/mappy/` และแยกกฎการวาดจากสถานะเกม

1. เมื่อเพิ่มสถานะ ให้ระบุแหล่งข้อมูลและโมดูลที่อ่านหรือเขียนสถานะนั้น
2. รัน `python3 tests/check_state_catalog.py` เพื่อตรวจรายการและพาธที่อ้างถึง
3. หากเปลี่ยนการเปลี่ยนสถานะ ให้ตรวจ [transitions.yaml](../knowledge/maps/transitions.yaml) และรัน `python3 tests/check_transition_matrix.py` ตามด้วย `make test-defold` เพื่อทดสอบกับเกมจริง
