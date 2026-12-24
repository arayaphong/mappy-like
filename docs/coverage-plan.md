# แผนสะสม test case ให้ครอบคลุม (coverage plan)

ข้อมูล [เคสทดสอบ](../tests/cases/README.md) ระบุช่วงเฟรมที่มีหลักฐานจากต้นฉบับ รวมถึงช่วงที่เว้นและเหตุผล เก็บผลเดิมไว้สำหรับตรวจสอบย้อนกลับ การรัน Defold เพิ่มเองไม่ขยายช่วงที่ยืนยันแล้ว

- ใช้ `python3 tests/check_coverage.py` ตรวจรูปแบบข้อมูลและเครื่องมือรายงานโดยไม่ต้องเปิด MAME
- ใช้ `python3 tools/coverage-report.py --help` ดูตัวเลือกสรุปความครอบคลุม
- ใช้ `make test-intent` ตรวจพฤติกรรมของ Defold จากข้อมูลที่ล็อกไว้
- ใช้ `make test-defold` ตรวจการเปลี่ยนสถานะตาม [transition matrix](transition-matrix-plan.md) พร้อมชุดทดสอบเกม
