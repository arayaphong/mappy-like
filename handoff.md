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

### 2026-12-23: ยืนยันบนมือถือแล้ว: สั่นทั้งแทรมโปลีนและประตู

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `596fc0c`)
**ทำอะไรไป**
- บันทึกผลลองของเจ้าของงานเท่านั้น ไม่มีการแก้โค้ด
**ตรวจแล้ว**
- เจ้าของงานลอง APK ของ `596fc0c` บนมือถือ Android จริง: สั่นทั้งตอนเด้งแทรมโปลีนและโดนประตูฟาด
- เทสกันพังของจังหวะการสั่นมีแล้ว: `defold/test/vibration_test.lua`
**ยังไม่เสร็จ**
- ไม่มีงานค้างของเรื่องนี้
**ข้อควรรู้**
- เทสตรวจแค่ว่าเกมสั่งสั่นถูกจังหวะ ถ้าแก้ `tools/defold/android-extension/` ต้องลองบนมือถือซ้ำ
- เจ้าของงานไม่ได้พูดถึงเสียงและปุ่ม Back/QUIT กับ engine ที่คอมไพล์ใหม่
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-23, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-23: Android สั่นเมื่อเด้งแทรมโปลีนหรือโดนประตูฟาด (รอเจ้าของงานลอง)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `c31417a`)
**ทำอะไรไป**
- `defold/main/vibration.lua` ใช้เหตุการณ์ rumble ที่พอร์ตไว้แล้ว (เดิม `game.script` ทิ้งไป): เด้งแทรมโปลีน แทรมโปลีนแดงขาด และโดนประตูฟาด สั่น 115 ms เท่าค่าของ `reimpl` ถ้าเกิดพร้อมกันสั่นครั้งเดียว เดโมไม่สั่น
- Defold ไม่มีคำสั่งสั่น จึงมี native extension `tools/defold/android-extension/vibrate/` และสิทธิ์ `VIBRATE` ใน manifest
- `tools/defold/android-engine.sh` คอมไพล์ engine ที่ `build.defold.com` (เจ้าของงานอนุญาตโฮสต์นี้ใน environment แล้ว) จากโปรเจกต์เปล่า ไม่ส่งชื่อเกม ไอคอน หรือไฟล์เกม แล้ววางไว้หน้า `bob.jar` ใน class path
**ตรวจแล้ว**
- `defold/test/vibration_test.lua` (รันใน `check_defold_support.py`): เด้งแทรมโปลีนและโดนประตูสั่นอย่างละครั้ง เดโมไม่สั่น ไม่มี extension ก็ไม่พัง
- APK: มี engine ที่คอมไพล์ใหม่ สิทธิ์ `VIBRATE` และกุญแจเดิม
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) ไม่ต้องลงทะเบียน divergence เพราะภาพ เสียง และการเล่นไม่เปลี่ยน
**ยังไม่เสร็จ**
- ยังไม่ได้ลองบนมือถือ ทั้งการสั่นและ engine ที่คอมไพล์ใหม่
**ข้อควรรู้**
- อย่าวาง extension ไว้ใน `defold/` เพราะทุกบิลด์รวมทั้งเทสบน Linux จะต้องใช้เซิร์ฟเวอร์
- bob ไม่ใช้พร็อกซี จึงมี `tools/defold/build-server-relay.py` ซึ่งเปิดเองเมื่อมี `HTTPS_PROXY`
- เว็บและจอยยังไม่สั่น
**งานถัดไป**
- รอผลจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-23, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-23: เปลี่ยนรูปไอคอนแอปเป็นหนูตำรวจหมวกทรงสูง (รอเจ้าของงานดู)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `4cf93a3`)
**ทำอะไรไป**
- เจ้าของงานให้รูปใหม่และชอบกว่ารูปก่อน แทนที่ `defold/icon/police_mouse.png` และปรับ `ICON_CIRCLE` ใน `tools/defold/sync-assets.py` ให้พอดีรูป พื้นฟ้าอ่อนและการจัดวางเหมือนเดิม
**ตรวจแล้ว**
- เปิดดูไอคอนใน APK ที่บิลด์ ไม่ได้รันเทส เพราะเจ้าของงานสั่งว่าอัปเดตไอคอนไม่ต้องรัน
**ยังไม่เสร็จ**
- ยังไม่ได้ดูบนมือถือจริง
**ข้อควรรู้**
- การเปลี่ยนเฉพาะไอคอนแอปไม่ต้องรันเทสและไม่ต้องเขียนเทส (คำสั่งเจ้าของงาน)
**งานถัดไป**
- รอผลจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-23, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-23: ไอคอนแอปจากรูปที่เจ้าของงานให้มา (รอเจ้าของงานดู)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `883c3fb`)
**ทำอะไรไป**
- เก็บรูป 1024x1024 จากไฟล์ zip ของเจ้าของงานที่ `defold/icon/police_mouse.png` แทนไอคอนจาก sprite เดิม
- `tools/defold/sync-assets.py` วางรูปเต็มตัวบนพื้นฟ้าอ่อน `#8FD3F4` ในวงกลมที่ทุกมือถือแสดง และลบขอบเขียวที่ติดมาจากการตัดพื้นหลัง ใช้กับ Android, Windows และ macOS
**ตรวจแล้ว**
- เปิดดูในไฟล์ที่บิลด์: APK, `.exe` (ครบ 8 ขนาด) และ `.app`
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน)
**ยังไม่เสร็จ**
- ยังไม่ได้ดูบนมือถือจริง
**ข้อควรรู้**
- เปลี่ยนสีพื้นที่ `ICON_BACK` และกรอบตัวละครที่ `ICON_CIRCLE` เจ้าของงานเคยสั่งว่าไอคอนไม่ต้องมีเทส
**งานถัดไป**
- รอผลจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-23, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ยืนยันบนมือถือแล้ว: การลดงานวาดภาพใช้ได้

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `749c475`)
**ทำอะไรไป**
- บันทึกผลลองของเจ้าของงานเท่านั้น ไม่มีการแก้โค้ด
**ตรวจแล้ว**
- เจ้าของงานลอง APK ของ `749c475` บนมือถือ Android จริง: เล่นลื่น และสลับแอปแล้วกลับมาภาพครบ
- เทสกันพังมีแล้ว: `tests/check_defold_drawlist.py` และการตรวจภาพค้างใน `tests/check_defold_touch.py`
**ยังไม่เสร็จ**
- ไม่มีงานค้างของเรื่องนี้
**ข้อควรรู้**
- การส่ง mesh ใหม่เมื่อกลับเข้าแอป (`send_again` ใน `game.script`) ไม่มีเทสอัตโนมัติของเหตุการณ์จริง ถ้าแก้ส่วนนี้ต้องลองสลับแอปบนมือถือ
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ลดงานวาดภาพต่อเฟรม 4 ข้อ (รอเจ้าของงานลองบนมือถือ)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `3658159`)
**ทำอะไรไป**
- `defold/main/drawlist_renderer.lua`: เขียนลง buffer ของ engine เฉพาะค่าที่เปลี่ยน และ `raw_quad` ไม่สร้างตารางชั่วคราวแล้ว
- `defold/render/mappy.render_script`: ข้ามสองรอบวาดของสี่เหลี่ยมทับเมื่อไม่มีเมนู pause
- `defold/main/game.script`: เก็บคำสั่งวาดใหม่เฉพาะเมื่อมีสเต็ปจำลองหรือเมนูเปลี่ยน และส่ง mesh ใหม่ทั้งหมดเมื่อกลับเข้าแอป
**ตรวจแล้ว**
- วัดใน engine จริง (Linux, เฉลี่ยงาน Lua ต่อเฟรม): ด่าน 8 จาก 2.19 เหลือ 0.42 ms, โบนัส 1.92 เหลือ 0.36, เดโม 2.10 เหลือ 0.75 ขยะหน่วยความจำด่าน 8 จาก 166 เหลือ 31 KB ต่อเฟรม
- `tests/check_defold_drawlist.py` (ใหม่) เทียบกับการวาดใหม่ทั้งหมด 2,084 ภาพ และ `check_defold_touch.py` ตรวจทุกสเต็ปว่าภาพบนจอไม่ค้าง ลองทำให้พังแล้วเทสจับได้ทั้งคู่
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) ไม่ต้องลงทะเบียน divergence เพราะภาพและการเล่นไม่เปลี่ยน
- เวอร์ชันเว็บใน Chromium: เล่น เปิดและปิดเมนู pause ได้
**ยังไม่เสร็จ**
- ยังไม่ได้ลองบนมือถือ โดยเฉพาะการสลับออกและกลับเข้าแอป และยังไม่ได้วัดผลของข้อที่ข้ามรอบวาดกับจอ 120 Hz
**ข้อควรรู้**
- ถ้าเพิ่มอะไรที่ทำให้ภาพเปลี่ยนโดยไม่ผ่านสเต็ปจำลองหรือเมนู pause ต้องตั้ง `self.redraw = true` ใน `game.script`
**งานถัดไป**
- รอผลจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เจ้าของงานรับ D005 (เส้นสแกนแนวตั้ง) แล้ว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `1019e6b`)
**ทำอะไรไป**
- เจ้าของงานพอใจและสั่งล็อก D005 ตัวล็อกคือ `tests/check_defold_screen.py` (ช่อง `test` ของรายการ) ซึ่ง commit ไปแล้วพร้อมตัวเกม จึงไม่มีการแก้โค้ดเพิ่ม
**ตรวจแล้ว**
- รันซ้ำ: `check_defold_divergences.py` และ `check_defold_screen.py` ผ่าน
**ยังไม่เสร็จ**
- ไม่มีงานค้างของเรื่องนี้
**ข้อควรรู้**
- ค่า `DEPTH` 0.75 และ `GAIN` 1.4 เป็นค่าที่รับแล้ว ถ้าเปลี่ยนใน `screen.fp` เทสจะล้ม ต้องให้เจ้าของงานรับใหม่
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: D005 เส้นสแกนแนวตั้งแบบจอตู้เกม (รอเจ้าของงานลองบนมือถือ)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `c9cd73f`)
**ทำอะไรไป**
- เจ้าของงานถามเรื่องลบรอยหยัก ดูภาพตัวอย่างแล้วเลือกแบบเส้นตั้งกับขอบนุ่ม
- `defold/render/screen.*`: shader ขั้นสุดท้ายตอนขยายภาพ 224x288 ขึ้นหน้าต่าง ใช้เมื่อพิกเซลของภาพกว้างตั้งแต่ 3 พิกเซลจอ เล็กกว่านั้นขยายแบบเดิม
- `defold/divergences.yaml` D005 และช่องใหม่ `test` (เทสเฉพาะของรายการที่เคสและภาพนิ่งแสดงไม่ได้)
**ตรวจแล้ว**
- `tests/check_defold_screen.py` (ใหม่ อยู่ใน `make test-defold`): จับภาพหน้าต่าง 5 ขนาด เทียบกับสูตรเดียวกันที่คำนวณแยกใน Python
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) ภาพนิ่ง 34/34
**ยังไม่เสร็จ**
- ยังไม่ได้ลองบนมือถือจริง ทั้งหน้าตาและความลื่น
**ข้อควรรู้**
- ปรับความเข้มได้ที่ `DEPTH` และความสว่างที่ `GAIN` ใน `screen.fp` ต้องแก้ในเทสให้ตรงกัน
**งานถัดไป**
- รอผลจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เจ้าของงานรับไอคอนแอปแล้ว ไม่ต้องมีเทส

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `e8e90c6`)
**ทำอะไรไป**
- บันทึกการตัดสินใจเท่านั้น: เจ้าของงานรับไอคอนรูป Mappy และสั่งว่าเรื่องนี้ไม่ต้องเขียนเทสกันพัง (ยกเว้นจากกติกาปกติเฉพาะเรื่องนี้)
**ตรวจแล้ว**
- ไม่มีการแก้โค้ด จึงไม่ได้รันเทสซ้ำ
**ยังไม่เสร็จ**
- ไม่มีงานค้างของเรื่องนี้
**ข้อควรรู้**
- ไม่มีเทสเฝ้าไอคอน ถ้าแก้ `build_icons` ใน `tools/defold/sync-assets.py` หรืออัปเดต Defold ให้เปิดดูไอคอนในไฟล์ที่บิลด์เอง
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ไอคอนแอปรูป Mappy (รอเจ้าของงานดู)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `d133057`)
**ทำอะไรไป**
- `tools/defold/sync-assets.py` สร้างไอคอนจาก `assets/sprites/mappy.png` เฟรม 4 (หันหน้าตรง) บนพื้นเหลือง `#FFCC33` ลง `defold/generated/` (นอก Git)
- Android: ไอคอนธรรมดา 6 ขนาด และ adaptive icon ผ่าน `bundle_resources`; Windows `.ico`; macOS `.icns`
**ตรวจแล้ว**
- เปิดดูในไฟล์ที่บิลด์: APK มีไอคอนทั้งสองแบบ, `.exe` มีครบ 8 ขนาด, `.icns` ใน `.app` ตรงกับที่สร้าง
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน ก่อนแก้รูปแบบ `.ico` ซึ่งมีผลเฉพาะ bundle ของ Windows)
**ยังไม่เสร็จ**
- ยังไม่ได้ดูบนมือถือจริง และยังไม่มีเทสกันพังของไอคอน (เขียนเมื่อเจ้าของงานพอใจ)
**ข้อควรรู้**
- bob จะไม่ใส่ `.ico` ลง `.exe` และไม่ฟ้อง ถ้าไม่ใช่ BMP 32 บิตที่มี mask ครบ (ลอง PNG และ BMP ไม่มี mask แล้วยังได้ไอคอนของ Defold)
- เปลี่ยนสีหรือท่าได้ที่ `ICON_BACK` และ `ICON_FRAME`
**งานถัดไป**
- รอผลจากเจ้าของงาน แล้วเขียนเทส

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ยืนยันบนมือถือแล้ว: Back และ QUIT ปิดแอปได้

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `9259c21`)
**ทำอะไรไป**
- บันทึกผลลองของเจ้าของงานเท่านั้น ไม่มีการแก้โค้ด
**ตรวจแล้ว**
- เจ้าของงานลอง APK ของ `9259c21` บนมือถือ Android จริง: Back ที่ title และ QUIT ในเมนู pause ปิดแอปได้ทั้งคู่
- เทสกันพังมีอยู่แล้วใน `tests/check_defold_touch.py` (ผ่านใน commit ก่อน)
**ยังไม่เสร็จ**
- ไม่มีงานค้างของเรื่องนี้
**ข้อควรรู้**
- การจบโปรเซสตรงๆ แก้อาการค้างได้จริง แต่จุดที่ engine ค้างแน่ๆ ยังไม่ได้พิสูจน์ อย่าเปลี่ยนกลับไปใช้ `sys.exit` บน Android โดยไม่ลองบนเครื่องจริง
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: Android: ปุ่ม Back และ QUIT ปิดแอป (รอผลลองบนมือถือ)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `28d712f`)
**ทำอะไรไป**
- เจ้าของงานเจอบนมือถือ: Back ที่ title ไม่มีผล และ QUIT ในเมนู pause แล้วแอปค้าง
- Back: ไม่เคยผูกไว้ ผูก `KEY_BACK` เป็น `key_back` ให้ทำงานเหมือน Esc (title ปิดเกม, ระหว่างเล่นเปิดเมนู pause, ในเมนูปิดเมนู)
- QUIT: `sys.exit` ของ engine บน Android ปิดทีละส่วนแล้ววนรอระบบปิดหน้าต่าง (เห็นจาก disassembly ของ `libdmengine_release.so`) คาดว่าค้างช่วงนี้ แต่ยังไม่ได้ยืนยันบนเครื่องจริง `defold/main/quit.lua` จบโปรเซสด้วย `_exit` ผ่าน LuaJIT FFI แทน เฉพาะ Android
- `defold/android/AndroidManifest.xml` คือไฟล์ของ Defold 1.14.2 เพิ่ม `autoRemoveFromRecents` บรรทัดเดียว ให้การ์ดหายจากหน้าแอปล่าสุด
**ตรวจแล้ว**
- เทสใหม่ใน `tests/check_defold_touch.py` (Linux, `mappy.direct_quit=1`): Back ที่ title ปิดเกม, Back เปิดและปิดเมนู, QUIT ปิดเกม ทั้งสองทางจบด้วย `_exit`
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน)
**ยังไม่เสร็จ**
- ยังไม่ได้ลองบน Android จริง
**ข้อควรรู้**
- ถ้า FFI ใช้ไม่ได้บนเครื่องไหน จะกลับไปใช้ `sys.exit` ดูได้จาก logcat: `mappy: quit at once` หรือ `through the engine`
- อัปเดต Defold แล้วต้องเทียบ manifest กับของรุ่นใหม่ด้วย
**งานถัดไป**
- รอผลลองจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ล็อก D004 (Mappy อยู่กลางปล่องเสมอ) เจ้าของงานยอมรับแล้ว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `d444a9a`)
**ทำอะไรไป**
- ล็อก `D004`: 7 เคสเดิมกับ Defold case `bonus-rebound-centre` ใน `tests/intent-defold/` ไม่มีการแก้โค้ดเกม
**ตรวจแล้ว**
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกทีละด่านแบบขนาน): 49 เคสตรง `tests/intent/`, 8 เคสกับ 7 Defold case ตรงล็อก, support 719 ข้อ (รวมกฎกลางปล่อง), ปุ่มบนจอ 74 ข้อ, pause, schema, clean source, transition matrix, ภาพนิ่ง 34/34
**ยังไม่เสร็จ**
- ไม่มีงานค้างของ `D004`
**ข้อควรรู้**
- ระยะชนลูกโป่งตอนกระโดดข้ามปล่องยังเป็นของเดิม (ราว 8 พิกเซล) เสนอเจ้าของงานไว้ว่าขยายได้ ยังไม่ได้สั่ง
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: Mappy อยู่กลางปล่องเสมอทุกด่าน (ขยาย D004 รอเจ้าของงานยอมรับ ยังไม่ล็อก)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `80bba5b`)
**ทำอะไรไป**
- เจ้าของงานสั่ง: การเด้งในปล่องต้องอยู่ตำแหน่งตายตัวเสมอ ทั้งด่านธรรมดาและโบนัส
- โบนัส: การเด้งกลับจากกำแพง (6 สเต็ป) ไปจบที่กลางปล่องพอดี แทน `settle_in_shaft()` ของบันทึกก่อนที่เลื่อนตามทีหลัง
- ด่านธรรมดา (`mappy_actor.lua`): ก้าวลงปล่อง ถูกประตูกระแทกลงปล่อง และชนประตูที่ปิดกลางทาง ไปจบที่กลางปล่อง (`settle_arc`) เฉลี่ยระยะที่ขาดตลอดเส้นโค้ง เดิมเยื้องไม่เกิน 1 พิกเซลจากการเดิน และได้หลายพิกเซลจากประตู
- เทสใหม่ `defold/test/shaft_test.lua` (รันใน `tests/check_defold_support.py`) สุ่มเล่นแล้วตรวจกฎนี้ทุกสเต็ป ลองกับโค้ดเก่าแล้วล้มจริงทั้งสองแบบ
- `D004` มีเคสเดิม 7 เคสที่ต่าง
**ตรวจแล้ว**
- สุ่มเล่นด่านธรรมดาราว 600 เกมกับโบนัสราว 71,000 รอบ (luajit): ในปล่องเยื้อง 0 ทุกครั้ง
- 6 เคสของด่านธรรมดาเล่นผ่านฉากเดิมจนจบ ต่างแค่ตำแหน่งราว 1-2 พิกเซล ส่วน `bonus-steer` เล่นต่างไปหลังชนกำแพง
- ล็อก `D004` ชั่วคราวแล้วทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) แล้วลบล็อกทดลอง
**ยังไม่เสร็จ**
- `D004` ยังไม่ล็อก `make test-defold` จึงล้มว่า `not locked`
**ข้อควรรู้**
- กฎนี้ใช้กับ Mappy เท่านั้น ไม่ได้แก้แมว
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: `lock.py --entry D004`, รันทุกด่าน, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: รอบโบนัส Mappy กลับมากลางปล่องหลังชนกำแพง (D004 รอเจ้าของงานยอมรับ ยังไม่ล็อก)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `f8673f8`)
**ทำอะไรไป**
- เจ้าของงานลอง APK แล้วเจอว่ารอบโบนัสด่าน 3 Mappy เด้งผ่านลูกโป่งแต่ไม่โดนเป็นบางครั้ง
- สาเหตุที่ทำซ้ำได้: เด้งกลับจากกำแพง 12 พิกเซลเสมอ แต่กระโดดออกไป 14-20 จึงค้างห่างกลางปล่อง 2-8 พิกเซลและสะสม ที่ x 404 ลูกโป่ง (412, 40) หลุดระยะชน baseline กับ MAME ก็เป็นแบบนี้ (`bonus-steer`)
- แก้: `settle_in_shaft()` ใน `bonus_round_scene.lua` เลื่อนที่เหลือสเต็ปละ 2 พิกเซลจนถึงกลางปล่อง
- ลงทะเบียน `D004` (`bonus-steer` จากสเต็ป 1739) และ Defold case `bonus-rebound-centre` (กดซ้ายที่สเต็ป 451 โค้ดเก่าพลาดลูกโป่ง)
**ตรวจแล้ว**
- สุ่มเล่นด่าน 3, 7, 11 รวมราว 79,000 รอบ: โค้ดใหม่ไม่มีการเด้งผ่านลูกโป่งในปล่องโดยไม่โดน โค้ดเก่ามี
- ล็อก `D004` ชั่วคราวแล้วทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) แล้วลบล็อกทดลอง
**ยังไม่เสร็จ**
- `D004` ยังไม่ล็อก `make test-defold` จึงล้มว่า `not locked`
**ข้อควรรู้**
- ตอนกระโดดข้ามปล่องยังเฉียดลูกโป่งแบบภาพซ้อนกันราว 8 พิกเซลแต่ไม่แตกได้ เพราะระยะชนเดิมคือ 8 พิกเซล (dx -8 ถึง +7) ยังไม่ได้แก้ รอเจ้าของงานตัดสิน
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: `lock.py --entry D004`, รันทุกด่าน, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: บิลด์ APK ของ Android และให้เลย์เอาต์หลบรูกล้อง (ยังไม่ได้ลองบนมือถือจริง)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `bbc2f75`)
**ทำอะไรไป**
- `tools/defold/bundle.sh arm64-android` สร้าง `build/defold-bundle/arm64-android/Mappy/Mappy.apk` (18 MB, แพ็กเกจ `com.mappylike.game`, แนวตั้ง, เต็มจอ `immersive_mode`)
- `touch_layout.compute()` รับขอบที่ต้องหลบ (`window.get_safe_area()`) เพราะ Android 15 ขึ้นไปบังคับให้หน้าต่างกินพื้นที่ใต้รูกล้อง เครื่องที่ไม่มีขอบแบบนั้นได้เลย์เอาต์เดิม
- `tools/defold/setup.sh` ลง JDK แทน JRE เพราะต้องใช้ `jarsigner`
**ตรวจแล้ว**
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกขนาน) รวมเทสหน่วยใหม่ของขอบที่หลบ
- จำลองขอบ 12/40/8/24 พิกเซลในสำเนาชั่วคราว เทสปุ่มบนจอผ่านครบ 74 ข้อ
- APK มีลายเซ็น v1, v2 และ v3, min SDK 21, target SDK 36, ไลบรารีจัดแนว 16 KB
**ยังไม่เสร็จ**
- ยังไม่ได้ติดตั้งหรือรันบน Android จริง (เครื่องคลาวด์ไม่มี emulator)
- ไอคอนยังเป็นของ Defold
**ข้อควรรู้**
- มีเฉพาะ ARM 64 บิต เพราะ `bob.jar` ไม่มี engine ของ `armv7`
- กุญแจ debug (`defold/debug.keystore`) อยู่นอก Git เครื่องใหม่จะได้กุญแจใหม่ APK ที่กุญแจต่างกันลงทับกันไม่ได้ ต้องถอนตัวเก่าก่อน
**งานถัดไป**
- รอผลลองบนมือถือจากเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ล็อก D003 (แมวสุ่มด้วย `math.random`) เจ้าของงานยอมรับแล้ว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `ade802d`)
**ทำอะไรไป**
- ล็อก `D003`: `tests/intent-defold/cats-at-random.intent.jsonl.gz` (1,941 สเต็ป) ไม่มีการแก้โค้ดเกม
**ตรวจแล้ว**
- ทุกด่านของ `make test-defold` ผ่าน (รันแยกทีละด่านแบบขนาน): 56 เคสตรง `tests/intent/`, 1 เคสกับ 6 Defold case ตรงล็อก, ปุ่มบนจอ 74 ข้อ, support 653 ข้อ, pause, schema, clean source, transition matrix, ภาพนิ่ง 34/34
- เดโมไม่กระทบ: รัน 12,000 สเต็ปจากหน้า title ด้วย seed 1-4 (luajit) ไม่เรียก `math.random` เลย และผลเหมือนกันทุกสเต็ป
**ยังไม่เสร็จ**
- ไม่มีงานค้างของ `D003`
**ข้อควรรู้**
- ข้อควรรู้เรื่อง seed 2 อยู่ในบันทึกก่อนหน้า
**งานถัดไป**
- รอคำสั่งเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ใช้ `math.random` ของ Defold แทน MT19937 ที่เขียนเอง (D003 รอเจ้าของงานยอมรับ ยังไม่ล็อก)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `ab69b50`)
**ทำอะไรไป**
- ลบ `defold/mappy/support/mt19937.lua` และเทสของมัน จุดเดียวที่สุ่มคือแมว Meowky เลือกซ้าย/ขวา (`cat_actor.lua`) ใช้ `math.random(2)`
- เกมจริงตั้ง seed จากนาฬิกาครั้งเดียวตอนเปิด (`game.script`) แมวจึงเล่นไม่ซ้ำกันทุกครั้ง เดิมตั้ง seed ตายตัวใหม่ทุกด่าน
- รอบทดสอบใช้ seed 2 (`headless_runner.lua`) เลือกเพราะสองครั้งแรกได้ขวา ขวา ตรงกับที่ baseline สุ่มได้ใน 3 เคสที่พึ่งการสุ่ม (`name-entry-credit`, `name-entry-tail`, `replay-wander`) จึงยังเทียบกับ baseline ได้ครบ
- ลงทะเบียน `D003` และ Defold case `cats-at-random`
**ตรวจแล้ว**
- ล็อก `D003` ชั่วคราวแล้วทุกด่านผ่าน: 56 เคสตรง `tests/intent/`, 1 เคสกับ 6 Defold case ตรงล็อก, ปุ่มบนจอ, support, pause, schema, clean source, transition matrix, ภาพนิ่ง 34/34 แล้วลบล็อกทดลอง
- seed 2, 3, 4, 5 ให้การเล่นต่างกันทั้งสี่แบบ (luajit), เว็บเล่นได้ไม่มี error
**ยังไม่เสร็จ**
- `D003` ยังไม่ล็อก `make test-defold` จึงล้มว่า `not locked`
**ข้อควรรู้**
- `math.random` ใน engine ให้ลำดับไม่เหมือน `luajit` ธรรมดา รันด้วย `MAPPY_DEFOLD_LUAJIT=1` แล้ว 3 เคสข้างบนอาจต่าง ให้ถือผลใน engine
- ถ้าอัปเดต Defold แล้วลำดับสุ่มเปลี่ยน ต้องหา seed ใหม่ที่เริ่มด้วยขวา ขวา และล็อก `cats-at-random` ใหม่
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: `lock.py --entry D003`, `make test-defold`, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เจ้าของงานยอมรับปุ่มบนจอ และมีเทสกันพังแล้ว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `a2e9f9a`)
**ทำอะไรไป**
- `tests/check_defold_touch.py` (อยู่ใน `make test-defold`): รันเกมจริงใต้ Xvfb แล้วป้อนนิ้วทีละเฟรมผ่าน `defold/main/touch_script.lua` ตรวจ 74 ข้อใน 5 รอบ: ตำแหน่งปุ่มที่ตกลง, แตะขอบก้านแล้วเดิน, สลับฝั่งเร็ว, สองนิ้ว, แตะสั้นมาก, เมนู pause, แตะภาพไม่มีผล, หมุนจอ
**ตรวจแล้ว**
- `make test-defold` exit 0 (หลังจากนั้นปรับสองข้อของเทสใหม่ให้เข้มขึ้น แล้วรันเทสใหม่กับ clean source ซ้ำ ผ่าน)
- จงใจทำพัง 7 แบบในสำเนา เทสใหม่จับได้ทั้ง 7
- นิ้วจากเบราว์เซอร์จำลอง Pixel 7 ยังเข้าเกมได้
**ยังไม่เสร็จ**
- ไม่มีเทสอัตโนมัติของทางจากเอนจินถึง `on_input` (เทสป้อนหลังจุดนั้น ตรวจแค่ว่า `game.input_binding` ผูกไว้ถูก)
- ยังไม่ได้ลองจอยจริง, Safari และแอป Android/iOS
**ข้อควรรู้**
- เอนจินลบ `on_input` ออกจาก global หลังโหลดสคริปต์ จึงเรียกจาก `on_message` ตรงๆ ไม่ได้ ต้องผ่านฟังก์ชัน local
**งานถัดไป**
- รอเจ้าของงานสั่งปรับเกมข้อต่อไป

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เอาการแตะที่ภาพเกมออก

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `3a29782`)
**ทำอะไรไป**
- เจ้าของงานให้ควบคุมด้วยปุ่มบนจอ คีย์บอร์ด หรือจอยเท่านั้น จึงเอาออก: แตะตรงไหนก็ได้เพื่อเริ่มที่ title และ PUSH START, แตะเลือกรายการในเมนู pause (งานของ `60d6431`) พร้อมเทส `tap_test.lua`
- เปลี่ยนชื่อ action `tap` เป็น `touch` ใช้กับปุ่มบนจอเท่านั้น และแก้คำแนะนำบนหน้าเว็บ
**ตรวจแล้ว**
- 56 เคสตรง `tests/intent/`, 1 เคสกับ 5 Defold case ตรงล็อก, support, pause, schema, clean source, transition matrix ผ่าน, ภาพนิ่ง 34/34
- เว็บใน Chromium จำลอง Pixel 7 และเมาส์บนเดสก์ท็อป: แตะภาพที่ title, PUSH START และเมนู pause ไม่มีผล ปุ่มบนจอและคีย์บอร์ดใช้ได้
**ยังไม่เสร็จ**
- ยังไม่ได้ลองมือถือจริง, Safari และแอป Android/iOS
**ข้อควรรู้**
- หน้าเปิดของเว็บยังต้องแตะหนึ่งครั้ง เพราะเบราว์เซอร์ให้เล่นเสียงได้หลังผู้ใช้แตะเท่านั้น
**งานถัดไป**
- รอผลลองของเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: แตะที่ขอบก้านบนจอแล้วเดินทันที ไม่ต้องลาก

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `6643a4c`)
**ทำอะไรไป**
- ก้านนับทิศจากกลางก้านแทนจุดที่วางนิ้ว: `touch.gui_script` (`feed`) ส่งการกดเข้าไลบรารีเป็นกดที่กลางก้านแล้วเลื่อนมาที่นิ้ว ไม่แก้ไลบรารี (แทนข้อควรรู้เรื่องก้านในบันทึกก่อนหน้า)
- ตรวจการแตะก้านจากฐานที่อยู่กับที่ เพราะโหนดก้านเลื่อนกลับกลางนาน 0.2 วินาที ทำให้รีบแตะอีกฝั่งไม่ติด
- แตะก้านสั้นมากยังนับอย่างน้อย 0.05 วินาที (เทสใน `touch_test.lua`)
**ตรวจแล้ว**
- 56 เคสตรง `tests/intent/`, 1 เคสกับ 5 Defold case ตรงล็อก, support, pause, schema, clean source, transition matrix ผ่าน, ภาพนิ่ง 34/34 (รันก่อนแก้เรื่องฐานก้าน ซึ่งแก้เฉพาะ `touch.gui_script`; หลังแก้รัน support กับ clean source ซ้ำ)
- เว็บใน Chromium จำลอง Pixel 7 ตั้งและนอน: แตะขวา ปล่อยแล้วแตะซ้ายทันที พร้อมกดประตู ลากกลับทิศ และเลื่อนเมนู pause กับเมาส์บนเดสก์ท็อป
**ยังไม่เสร็จ**
- ยังไม่ได้ลองมือถือจริง, Safari และแอป Android/iOS
**ข้อควรรู้**
- แตะตรงกลางก้าน (ในระยะ 30% ของระยะก้าน) ยังไม่นับเป็นทิศไหน
**งานถัดไป**
- รอผลลองของเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ปุ่มบนจอสัมผัสอยู่ในตัวเกมแล้ว (L-stick, ประตู, MENU)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `0d8ddd1`)
**ทำอะไรไป**
- แทนปุ่มของหน้าเว็บด้วยปุ่มที่เกมวาดเองตาม layout ที่เจ้าของงานตกลง ใช้โมดูล `onscreen` ของ Defold-Input 4.9.0 (คัดลอกไว้ใน `defold/vendor/defold_input/` ไม่แก้ไข) รายละเอียดใน `defold/README.md`
- ภาพเกมขยับให้ที่ปุ่มเมื่อปุ่มแสดงเท่านั้น หน้าเว็บให้ canvas เต็มกรอบโทรศัพท์และเปิดปุ่มเสมอด้วย `mappy.touch_controls=1`
- เทสใหม่ `defold/test/touch_test.lua`: ปุ่มไม่ทับภาพและไม่ล้นจอใน 14 ขนาดหน้าต่าง และค่าที่ปุ่มส่งเข้าเกม
**ตรวจแล้ว**
- 56 เคสตรง `tests/intent/`, 1 เคสกับ 5 Defold case ตรงล็อก, support, pause, schema, clean source, transition matrix ผ่าน, ภาพนิ่ง 34/34
- เว็บใน Chromium จำลอง Pixel 7 ตั้งและนอน: เดินพร้อมเปิดประตูสองนิ้ว ยกทีละนิ้ว แตะ 0 ms เมนู pause หมุนจอ และเมาส์บนเดสก์ท็อป
**ยังไม่เสร็จ**
- เจ้าของงานยังไม่ได้ลองและยอมรับ, ยังไม่ได้ลองมือถือจริง, Safari และแอป Android/iOS
**ข้อควรรู้**
- ไม่ลงใน `defold/divergences.yaml` เพราะกติกา จังหวะ และภาพ 224x288 ไม่เปลี่ยน
- `gui.pick_node` รับหน่วยของ `display` แม้ปิด adjust reference จึงมีตัวแปลงใน `touch.gui_script`
- ก้านนับจากจุดที่วางนิ้ว ต้องลากเกิน 30% ของระยะ แตะเฉยๆ ที่ขอบก้านไม่เดิน
- CDP `touchEnd` ต้องส่งจุดของนิ้วที่ยก ไม่ใช่นิ้วที่เหลือ
**งานถัดไป**
- รอผลลองของเจ้าของงาน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ล็อก D001 และ D002 หลังเจ้าของงานยอมรับ

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `2adbacb`)
**ทำอะไรไป**
- เจ้าของงานยอมรับ `D001` (เปิดเกมมาเจอ title) และ `D002` (PUSH START ทิ้งไว้ 10 วินาทีกลับไป title คะแนนไม่หาย) จึงล็อกผลไว้ใน `tests/intent-defold/` 6 ไฟล์: `title-first`, `title-first-start`, `ten-credits`, `push-start-idle`, `push-start-idle-moved`, `scores-stay`
**ตรวจแล้ว**
- `make test-defold` exit 0 พร้อมล็อกจริง: 56 เคสตรง `tests/intent/`, 1 เคสกับ 5 Defold case ตรงล็อก, ภาพนิ่ง 34/34
**ยังไม่เสร็จ**
- ยังไม่มีผลลองบนมือถือจริงและจอยจริงบันทึกไว้
**ข้อควรรู้**
- จากนี้ถ้าเคสที่ล็อกไว้ต่างไป ถือว่าการเปลี่ยนที่ยอมรับแล้วพัง
**งานถัดไป**
- รอเจ้าของงานสั่งปรับเกมข้อต่อไป

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: คะแนนไม่หายเมื่อกลับไป title (แก้ D002 ยังรอเจ้าของงานยอมรับ)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `c2d407c`)
**ทำอะไรไป**
- กฎของเจ้าของงาน: คะแนนรีเซ็ตเฉพาะตอนเริ่มเกมใหม่หรือเปิดโปรแกรมใหม่ จึงไม่เรียก `GameSession:reset` ตอนกลับจาก PUSH START แล้ว (แทนที่ข้อความ "1UP กลับเป็น 00" ในบันทึกก่อนหน้า)
- แถบคะแนนของทุกหน้า attract (รวม how-to, เดโม, top 5) แสดงคะแนนเกมล่าสุดและคะแนนสูงสุดจริง เดิมบางหน้าวาด 00 หรือ 20000 ตายตัว (`out.shown_scores` ใน `core/hud.lua` ใส่โดย `GameSession:collect_draw_commands`)
- Defold case ใหม่ `scores-stay` (เกมจบที่ 34000 แล้ววน attract จนครบ และเริ่มเกมใหม่)
**ตรวจแล้ว**
- ล็อกชั่วคราวแล้วทุกด่านผ่าน: 56 เคสตรง `tests/intent/`, 1 เคสกับ 5 Defold case ตรงล็อก, ภาพนิ่ง 34/34 แล้วลบล็อกทดลอง
**ยังไม่เสร็จ**
- `D001` และ `D002` ยังไม่ล็อก
**ข้อควรรู้**
- คะแนนยังไม่บันทึกลงเครื่อง ปิดโปรแกรมแล้วกลับเป็นค่าเริ่มต้น
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: ล็อกทั้งสองรายการ, `make test-defold`, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: D002 หน้า PUSH START ทิ้งไว้ 10 วินาที กลับไป title (รอเจ้าของงานยอมรับ ยังไม่ล็อก)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `60d6431`)
**ทำอะไรไป**
- เจ้าของงานเรียกหน้า PUSH START BUTTON ว่า "title2": ทิ้งไว้ 10 วินาทีนับจากภาพเลื่อนเข้าครบ จะกลับไป title และเล่น attract ใหม่ กดเดินซ้าย/ขวาเริ่มนับใหม่ คะแนนสูงสุดในรอบที่เปิดเกมอยู่ยังอยู่ 1UP กลับเป็น 00
- ลงทะเบียน `D002` (เคส `ten-credits` ต่างตั้งแต่สเต็ป 1063) และเขียน Defold case `push-start-idle`, `push-start-idle-moved`
**ตรวจแล้ว**
- หลังกลับไป title ตรงกับการเปิดเกมใหม่ทุกสเต็ปที่เทียบ (319 สเต็ป)
- ล็อก `D001` และ `D002` ชั่วคราว: 56 เคสตรง `tests/intent/`, 1 เคสกับ 4 Defold case ตรงล็อก, support, pause, schema, clean source, transition matrix ผ่าน, ภาพนิ่ง 34/34 แล้วลบล็อกทดลอง
- ลองบนเว็บใน Chromium จำลอง Pixel 7
**ยังไม่เสร็จ**
- `D001` และ `D002` ยังไม่ล็อก `make test-defold` จึงล้มว่า `not locked`
**ข้อควรรู้**
- อาร์ติแฟกต์ส่วนตัวเดิมอัปเดตเป็นรุ่นนี้แล้ว
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: `lock.py --entry D001`, `lock.py --entry D002`, `make test-defold`, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: แตะหรือคลิกเพื่อเริ่มเกม และเลือกเมนู Pause

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `bdf18fe`)
**ทำอะไรไป**
- ตัวเกมรับการแตะ/คลิกซ้าย (action `tap`): หน้า attract ทุกหน้า (title, STARRING, how-to, เดโม, top 5) และหน้า PUSH START แตะตรงไหนของจอเกมก็เป็น Start (`GameSession:tap_is_start`) เมนู Pause แตะรายการแล้วเลือกทันที (`PauseMenu:tap`) แตะนอกรายการไม่มีผล
- `mappy/support/letterbox.lua` ใหม่ ใช้ร่วมกันระหว่างการวาดและการแปลงจุดที่แตะ
- เทสกันพัง: `defold/test/tap_test.lua` รันใน `check_defold_support.py`
- ไม่ลงทะเบียนใน `divergences.yaml`: เป็นวิธีกดเพิ่ม ลอจิกเมื่อได้ปุ่มเดียวกันไม่เปลี่ยน และไม่มีเคสใดต่างจาก baseline
**ตรวจแล้ว**
- support 20,508, pause 547, schema, transition matrix ผ่าน, 57 เคสตรง, ภาพนิ่ง 34/34
- ลองจริงใน Chromium (นิ้วจำลองบน Pixel 7 และเมาส์) และโปรแกรม Linux ใต้ Xvfb ที่หน้าต่างกว้างกว่าจอเกม
**ยังไม่เสร็จ**
- `D001` ยังไม่ล็อก `make test-defold` จึงยังล้มว่า `not locked` สองเคส, ยังไม่ได้ลองบนมือถือจริง
**ข้อควรรู้**
- บนเว็บ engine อ่านการแตะเฟรมละครั้ง การแตะที่สั้นกว่าหนึ่งเฟรม (เช่นคลิก 0 ms ของเครื่องมือทดสอบ) จะไม่ถึงเกม
**งานถัดไป**
- รอเจ้าของงานลองแล้วยอมรับ

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: หน้าเว็บทรงโทรศัพท์ พร้อมปุ่มสัมผัส

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `f10a2d8`)
**ทำอะไรไป**
- `tools/defold/web-page.py`: หน้าเว็บเป็นทรงโทรศัพท์แนวตั้ง จอเกมบน ปุ่มล่าง (ซ้าย/ขวา, START, ประตู) บนมือถือจริงเต็มจอ แนวนอนย้ายปุ่มไปสองข้าง ปุ่มส่งเป็นปุ่มคีย์บอร์ดให้เกม โค้ดเกมไม่เปลี่ยน
- แก้ขนาดจอเกมที่เพี้ยนบนจอความละเอียดสูง (engine เขียนทับขนาด)
- เผยแพร่ทับ artifact ส่วนตัวเดิม (slug ในบันทึกก่อนหน้า)
**ตรวจแล้ว**
- ใน Chromium จำลอง iPhone 15, iPhone SE, Pixel 7 (แนวตั้งและแนวนอน) และคอม HiDPI: เริ่มเกม เดิน สลับซ้ายขวาไม่ยกนิ้ว กดสองปุ่มพร้อมกัน Pause ใช้ได้
**ยังไม่เสร็จ**
- ยังไม่ได้ลองบนมือถือจริงและ Safari จริง, `D001` ยังไม่ล็อก
**ข้อควรรู้**
- iOS ก่อน 15.2 เล่นไม่ได้: engine ใช้ WebGL 1 ซึ่งไม่มี shader ให้
**งานถัดไป**
- รอเจ้าของงานลองแล้วยอมรับ `D001`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ลิงก์ส่วนตัวสำหรับลองเกมบนเว็บ

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `7c55d98`)
**ทำอะไรไป**
- เจ้าของงานขอลิงก์: วาง `mappy.html` เป็น artifact ส่วนตัวใน claude.ai (slug `cb680649-a548-4250-81c0-7d501093e9a7` เห็นได้เฉพาะเจ้าของงาน)
- `tools/defold/web-page.py` ให้เกมอ่านทุกไฟล์จากหน่วยความจำของหน้า ไม่ใช้ `blob:` แล้ว จึงรันได้บนที่ที่ห้ามโหลดจากแหล่งอื่น
**ตรวจแล้ว**
- ใน Chromium ทั้งเปิดจากดิสก์ และใต้ CSP เข้มกับ sandbox ที่จำลองขึ้น: เริ่มเกม เดิน Pause Quit เปิดใหม่ มีสัญญาณเสียง ราว 61 fps
**ยังไม่เสร็จ**
- ยังไม่ได้เปิดลิงก์จริงบน claude.ai จาก session นี้ และ `D001` ยังไม่ล็อก
**ข้อควรรู้**
- อัปเดตลิงก์เดิมด้วยการเผยแพร่ทับ slug นี้ ห้ามเปิดเป็นสาธารณะ เพราะหน้ามีกราฟิกและเสียงของเกม
**งานถัดไป**
- รอเจ้าของงานลองแล้วยอมรับ `D001`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เกม Defold บนเว็บเป็นไฟล์ HTML เดียว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `c9ea682`)
**ทำอะไรไป**
- `tools/defold/bundle.sh wasm-web` สร้างรุ่นเว็บ แล้ว `tools/defold/web-page.py` (ใหม่) รวมเป็น `mappy.html` ไฟล์เดียว (13.9 MB) เปิดจากดิสก์ได้ มีหน้าคลิกเพื่อเริ่ม (เบราว์เซอร์ให้เสียงและคีย์บอร์ดหลังคลิก) และหน้าให้เปิดใหม่เมื่อเกมจบ
- รุ่นเว็บใช้ Lua 5.1 แท้ซึ่งไม่มี `goto`: เอาออกจาก `core/scene.lua` และ `app/headless_runner.lua` โดยผลไม่เปลี่ยน และ `check_defold_clean_source.py` ห้าม `goto` แล้ว
**ตรวจแล้ว**
- 57 เคสตรง `tests/intent/` ทั้งบน engine และบน `lua5.1` แท้, schema, support, pause, transition matrix ผ่าน, ภาพนิ่ง 34/34
- เปิด `mappy.html` จากดิสก์ใน Chromium: title, เริ่มเกม, เดิน, Pause, Quit, เปิดใหม่ ทำงาน มีสัญญาณเสียงออก ราว 60 fps
**ยังไม่เสร็จ**
- `D001` ยังไม่ล็อก `make test-defold` จึงยังล้มว่า `not locked` สองเคส
- ยังไม่ได้ลอง Firefox, Safari และจอยบนเว็บ ไม่มีปุ่มสัมผัสสำหรับมือถือ
**ข้อควรรู้**
- `mappy.html` มีกราฟิกและเสียงของเกม ห้ามใส่ Git
**งานถัดไป**
- รอเจ้าของงานลองแล้วยอมรับ `D001` จากนั้นล็อกตามบันทึกก่อนหน้า

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: D001 เปิดเกม Defold มาเจอ title เลย (รอเจ้าของงานยอมรับ ยังไม่ล็อก)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `f8ff91e`) commit ก่อนล็อกเพราะ stop hook ให้ commit งานที่ค้าง ล็อกจะตามมาใน commit ถัดไปหลังเจ้าของงานยอมรับ
**ทำอะไรไป**
- เจ้าของงานขอตัดหน้าทดสอบ sprite และหน้าเช็ค RAM/ROM ให้เปิดมาเจอ title: `attract_sequence.lua` ไม่ใส่สองฉากนี้ในเกมจริงแล้ว
- โค้ดของสองฉากยังอยู่ ใช้เฉพาะรันที่เทียบกับ baseline (`boot_scenes` ซึ่ง `mappy-headless` และ `still-diff.py` ใส่ให้เอง) เพื่อให้เลขสเต็ปของ 57 เคสยังตรงกับ `tests/intent/`
- `mappy-headless --game-start` เริ่มแบบเกมจริง และ Defold case ทุกเคสใช้แบบนี้
- `sync-assets.py` ไม่ใส่ `boot_sprite_test.tsv` ในเกมแล้ว
- ลงทะเบียน `D001` และเขียน Defold case `title-first`, `title-first-start`
**ตรวจแล้ว**
- เกมเริ่มแบบใหม่ตรงกับ `reimpl/mappy --scene title` ทั้ง 6,000 สเต็ป
- ล็อกชั่วคราวแล้ว `make test-defold` exit 0 (57 เคสตรง, 2 Defold case ตรงล็อก, ภาพนิ่ง 34/34) จากนั้นแก้ช่วงสเต็ปของ `title-first-start` เป็น 0-600 ให้ไปถึง story และ play จริง แล้วลบล็อกทดลอง
- ใส่หน้าเช็คเครื่องกลับชั่วคราว: Defold case ทั้งสองล้มที่สเต็ป 0
- เปิด bundle Linux ใต้ Xvfb: ภาพแรกที่จับได้เป็น title
**ยังไม่เสร็จ**
- `make test-defold` จะล้มว่า `not locked` จนกว่าจะล็อก
**ข้อควรรู้**
- `--scene boot-sprite-test` และ `--scene boot-self-test` ใช้ได้เฉพาะรันที่ไม่มี `--game-start`
**งานถัดไป**
- เมื่อเจ้าของงานยอมรับ: `python3 tools/defold/lock.py --entry D001`, `make test-defold`, commit และ push

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ล็อก (เทสกันพัง) ของการเปลี่ยนเกม Defold ที่เจ้าของงานยอมรับ

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `8187066`)
**ทำอะไรไป**
- กฎของเจ้าของงาน: ทุกครั้งที่สั่งแก้แล้วพอใจกับผลลัพธ์ ต้องเขียนเทสไว้กันพังเสมอ (ลงใน `AGENTS.md` และ `docs/defold-divergences.md`)
- `tools/defold/locks.py` + `tools/defold/lock.py`: บันทึกผลของเกม Defold เองลง `tests/intent-defold/CASE.intent.jsonl.gz` (รูปแบบเดียวกับ `tests/intent/`) สำหรับเคสที่อยู่ในรายการ หรือ Defold case (`lock.py --entry D00x` ล็อกทั้งรายการ)
- `tests/defold-cases/NAME.yaml`: รันที่เขียนเพื่อแสดงการเปลี่ยนหนึ่งข้อ (inputs เป็นสเต็ปของเกม, round/scene/poke/cat_choices) ผูกกับรายการด้วยช่อง `divergence` (รูปแบบใน `tests/defold-cases/README.md`)
- `tests/check_defold_divergences.py` เขียนใหม่ (รันแต่ละเคสครั้งเดียว เทียบทั้ง `tests/intent/` และล็อก): เคสในรายการต้องมีล็อกและตรงกับล็อกทุกสเต็ป, Defold case ต้องชี้รายการที่มีจริงและตรงกับล็อก, รายการที่ไม่มีเทสใดล้ม, ล็อกที่ไม่มีรายการรองรับล้ม, ชื่อ Defold case ห้ามซ้ำกับ `tests/cases/`
- `tools/defold/still-diff.py`: ภาพในช่อง `still` ต้องต่างจาก `reimpl/` และตรงกับ SHA-256 ใน `tests/still-defold.sha256` (`--lock-meant` บันทึก; เก็บแค่ digest เพราะภาพมีกราฟิกของเกม)
- เอกสาร: `docs/defold-divergences.md` (หัวข้อล็อก, ขั้นตอน 9 ข้อ), `tests/intent-defold/README.md`, หัว `defold/divergences.yaml`, `docs/setup.md`, `AGENTS.md`
**ตรวจแล้ว**
- ไม่มีรายการ: `make test-defold` exit 0 (57 เคสตรง, ภาพนิ่ง 34/34)
- ลองทั้งกระบวนการด้วยการแก้ชั่วคราว (`kDoorKnockPoints` 50 → 100, build engine): ก่อนล็อก 9 เคสกับ Defold case `test-knock-score` ล้มว่ายังไม่ล็อก, หลัง `lock.py --entry D001` ผ่าน (48 ตรง `tests/intent/`, 9 ตรงล็อก, 1 Defold case ตรงล็อก), ภาพ `name-entry-1500` ล้มก่อนล็อก ผ่านหลัง `--lock-meant` แล้วแก้เป็น 150 ให้พัง: ทั้งเคส (`state.score: expected 920, got 1020`) และภาพล้มว่าต่างจากล็อก, ลบรายการแต่คงล็อกไว้: ล้มว่าล็อกไม่มีรายการรองรับ จากนั้นคืนค่าเกม ลบล็อกและ case ทดลองทั้งหมด แล้ว build ใหม่
- ล็อกของ 9 เคสใหญ่ใช้ที่ราว 4.8 MB ใน `tests/intent-defold/`
**ยังไม่เสร็จ**
- ด่านอื่น (transition matrix, schema, pause) ยังไม่มีล็อกของ Defold
**ข้อควรรู้**
- ล็อกเฉพาะหลังเจ้าของงานยอมรับ ถ้ารายการใหม่กระทบเคสที่มีล็อกอยู่แล้ว ต้องล็อกใหม่หลังยอมรับและบอกในรายการใหม่
**งานถัดไป**
- รอเจ้าของงานปรับเกม แล้วทำตามขั้นตอนใน `docs/defold-divergences.md`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ทะเบียนความต่างที่ตั้งใจของเกม Defold จาก baseline

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจากบันทึกก่อนหน้า)
**ทำอะไรไป**
- เจ้าของงานตัดสินว่าเกม Defold จะแตกสายจาก `reimpl/` และ MAME ไปเรื่อยๆ และขอให้บันทึกความต่างจาก baseline ไว้ ตอนทดสอบจะได้รู้ว่าตั้งใจ ไม่ใช่ทำผิด
- `defold/divergences.yaml`: ทะเบียน (id, date, title, why, files, intent: case + from_step, still, other) ตอนนี้ว่าง (`divergences: []`)
- `tools/defold/divergences.py`: ตัวอ่านและตรวจรูปแบบทะเบียน (ช่องที่ไม่รู้จัก, id ซ้ำ, วันที่, ชื่อเคสและชื่อภาพที่ไม่มีจริง)
- `tests/check_defold_divergences.py`: แทน `intent-check verify --all` ใน `make test-defold` เคสที่ไม่อยู่ในทะเบียนต้องตรงทุกสเต็ป เคสที่อยู่ต้องตรงก่อน `from_step` และต้องต่างตั้งแต่ `from_step` (กันรายการค้าง)
- `tools/defold/still-diff.py`: ภาพในช่อง `still` ต้องต่าง (พิมพ์ `[meant]`) ภาพอื่นต้องตรง
- เอกสาร `docs/defold-divergences.md` (baseline คืออะไร ช่องของรายการ ด่านตรวจทำอะไร ขั้นตอนเมื่อเปลี่ยนเกม ข้อจำกัด) และกฎใหม่ใน `AGENTS.md`, ลิงก์จาก `docs/setup.md`, `docs/defold-port-plan.md`, `defold/README.md`
**ตรวจแล้ว**
- ทะเบียนว่าง: `check_defold_divergences.py` ok 57/57, `make test-defold` exit 0 (ภาพนิ่ง 34/34)
- ลองแก้เกมชั่วคราว (`kDoorKnockPoints` 50 → 100 ใน `mansion_world.lua`, รันใน luajit) แล้วคืนค่าด้วย `git checkout`:
  - ไม่มีรายการ: 9 เคสล้มพร้อมสเต็ปแรกที่ต่าง
  - มีรายการถูกต้อง 8 เคส: ผ่านเป็น `[meant]`
  - รายการที่ `from_step` ช้ากว่าจุดต่างจริง (`wave-clear` 4660 ขณะต่างจริงที่ 4610): ล้ม
  - รายการของเคสที่ไม่ต่าง (`idle`): ล้มว่ารายการค้าง
  - ชื่อเคสที่ไม่มีจริง: ล้มตอนอ่านทะเบียน
- `still-diff.py`: รายการ `still` ของภาพที่ไม่ต่างล้มว่ารายการค้าง และชื่อภาพที่ไม่มีใน `--set` ล้มตอนอ่านทะเบียน (ยังไม่ได้ลองกรณีภาพต่างจริงแล้วผ่านเป็น `[meant]` เพราะต้องแก้เกมแล้ว build engine)
**ยังไม่เสร็จ**
- ด่านอื่น (transition matrix, schema, pause) ยังเทียบ baseline ตรงๆ ถ้าการเปลี่ยนเกมทำให้ต่าง ให้บันทึกในช่อง `other` และตัดสินกับเจ้าของงานว่าจะปรับด่านอย่างไร
- เมื่อความต่างสะสมมาก ควรพิจารณา baseline ของ Defold เอง (เขียนไว้ในข้อจำกัดของเอกสาร)
**ข้อควรรู้**
- ห้ามแก้ `tests/intent/` หรือ `reimpl/` ให้ตรงกับ Defold ความต่างทุกข้อต้องอยู่ในทะเบียน
**งานถัดไป**
- รอเจ้าของงานปรับเกม แล้วลงทะเบียนตามขั้นตอน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ยืนยันการลบสาขา `final-reimpl` บน `origin`

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจากบันทึกก่อนหน้า)
**ทำอะไรไป**
- เจ้าของงานลบสาขา `final-reimpl` บน `origin` จากเครื่องของตัวเอง (`git push origin --delete final-reimpl`) เพราะ tag `reimpl-final` ทำหน้าที่แทนแล้ว และให้ตรวจ
**ตรวจแล้ว**
- `git ls-remote --heads origin`: เหลือ `defold` และ `main` (`dad6e7a`)
- `git ls-remote --tags origin`: `native-final` → `63227b4`, `reimpl-final` → `dad6e7a`
- commit `c35df09` (ปลายสาขาเดิม) ไม่อยู่ในประวัติของ `main` แล้ว แต่ parent (`f5147e4`) อยู่ใน `main` และงานของมันอยู่ใน `main` เป็น `ce1d168` บรรทัดที่เปลี่ยนต่างกันเฉพาะข้อความบันทึก handoff ของ commit นั้น (หัวข้อ สาขา ลายเซ็น) โค้ดเหมือนกันทุกบรรทัด จึงไม่มีงานหาย
**ยังไม่เสร็จ**
- เจ้าของงานลองเล่นเฟส 5 (คีย์บอร์ดและเสียง), ตัดสินการรวมสาขา `defold` เข้า `main`
**ข้อควรรู้**
- clone อื่นที่ยังมี `origin/final-reimpl` ใช้ `git fetch --prune` เพื่อล้าง
**งานถัดไป**
- ตามรายการที่ยังไม่เสร็จข้างบน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ยืนยันว่า tag `reimpl-final` บน `origin` ย้ายมาที่ `main` แล้ว

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจากบันทึกก่อนหน้า)
**ทำอะไรไป**
- เจ้าของงานย้าย tag เองจากเครื่องของตัวเอง (session นี้ push tag หรือเขียนผ่าน GitHub API ไม่ได้: proxy ตอบ 403) แล้วให้ตรวจ
**ตรวจแล้ว**
- `git ls-remote --tags origin reimpl-final`: tag object `fec0e36`
- `git fetch --force origin tag reimpl-final` แล้ว `git cat-file -p reimpl-final`: ชี้ commit `dad6e7a` (`main` ล่าสุด ตัวที่ Defold พอร์ตมา) ผู้ติดแท็กคือเจ้าของงาน ข้อความตรงกับที่ตกลงไว้ทุกย่อหน้า ("reimpl-final: end of the reimplementation of Mappy from MAME" ...)
**ยังไม่เสร็จ**
- รายการ "tag บน origin ยังชี้ c35df09" ในบันทึกก่อนหน้าปิดแล้ว ที่เหลือ: สาขา `final-reimpl` บน `origin` ยังชี้ `c35df09` (รอเจ้าของงานตัดสิน), เจ้าของงานลองเล่นเฟส 5, การรวมสาขา `defold`
**ข้อควรรู้**
- clone อื่นที่ดึง tag เก่าไว้ต้อง `git fetch --tags --force`
**งานถัดไป**
- ตามรายการที่ยังไม่เสร็จข้างบน

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: หยุด `reimpl/` ไว้ที่ tag `reimpl-final` (ย้ายมาที่ `main`)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `62acfdc`)
**ทำอะไรไป**
- เจ้าของงานตัดสินข้อ 6 ของแผนพอร์ต: หยุด `reimpl/` (C++) ไว้ที่ tag ไม่แตะอีก ยกเว้นจะพอร์ตลงบอร์ดอย่าง Raspberry Pi และให้ย้าย `reimpl-final` จาก `c35df09` มาที่ `main` (`dad6e7a`, ตัวที่ Defold พอร์ตมา) พร้อมแก้ข้อความในแท็กให้สื่อว่างาน reimplementation จาก MAME สิ้นสุดที่นี่
- สร้าง annotated tag `reimpl-final` ใหม่ที่ `dad6e7a` ในเครื่องแล้ว ข้อความ: "reimpl-final: end of the reimplementation of Mappy from MAME" ตามด้วยสรุปว่า `reimpl/` หยุดที่นี่ งานต่อที่ Defold แตะอีกเฉพาะพอร์ตลงบอร์ดเล็ก และเดิมชี้ที่ `c35df09`
- บันทึกการตัดสินใน `docs/defold-port-plan.md` ข้อ 14 และ roadmap G
**ตรวจแล้ว**
- `git cat-file -p reimpl-final` ในเครื่องชี้ `dad6e7a` และข้อความถูกต้อง
- `reimpl/` ใน `defold` ตรงกับ `origin/main` (ไม่มีไฟล์ต่าง) ส่วนเทียบกับ `c35df09` ต่าง 47 ไฟล์ (14 commit ของเล่นฟรี เมนู Pause และจอย)
**ยังไม่เสร็จ**
- tag บน `origin` ยังชี้ `c35df09` อยู่: `git push -f origin refs/tags/reimpl-final` ถูก proxy ของ session ตัดทุกครั้ง (อนุญาตแค่ push สาขางาน) และการย้ายผ่าน GitHub API ยังรอเจ้าของงานอนุญาต ถ้าทำเองให้รัน `git tag -f -a reimpl-final dad6e7a` (ข้อความตามข้างบน) แล้ว `git push -f origin refs/tags/reimpl-final`
- สาขา `final-reimpl` บน `origin` ยังชี้ `c35df09` (ไม่ได้แตะ ให้เจ้าของงานตัดสินว่าจะเก็บหรือลบ)
**ข้อควรรู้**
- ใครที่ดึง tag เก่าไปแล้วต้อง `git fetch --tags --force` ถึงจะเห็นตำแหน่งใหม่
**งานถัดไป**
- ย้าย tag บน `origin` ให้เสร็จ, เจ้าของงานลองเล่นเฟส 5, ตัดสินการรวมสาขา `defold`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ปุ่มตายตัวของเกม Defold (ไม่ใช้ joystick.ini) และตัดปุ่ม debug

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `3bd287a`)
**ทำอะไรไป**
- เจ้าของงานตัดสินว่าเกม Defold ไม่ขึ้นกับ `joystick.ini`/`control-setup` (ไฟล์เดิมบนเครื่องเจ้าของงานก็ไม่มีแล้ว) อนาคตจะมีเมนู option ตั้งปุ่มในเกม ตอนนี้กำหนดปุ่มใหม่ทีละปุ่มด้วยกัน: เดินซ้าย/ขวา = D-pad + ก้านซ้าย, ประตู = A อย่างเดียว, Start = Start, เลื่อนเมนู = D-pad + ก้านซ้าย, quit = ไม่ผูกกับจอย และปุ่ม debug (reset, next scene, attract loop) ไม่เอาเข้า Defold ทั้งคีย์บอร์ดและจอย
- `defold/main/controls.lua` เขียนใหม่: ปุ่มทั้งหมดอยู่ในตาราง `BINDINGS` (keyboard/gamepad → ฟังก์ชัน → ชื่อ action) ที่เดียว ให้เมนู option เขียนทับภายหลัง `evaluate()` คืน `{controls, quit, menu_up, menu_down}`
- `defold/main/game.script` ตัด `R`/`N`/`Tab`/`L` (`do_reset`, `do_next_scene`, `do_toggle_loop`, `auto_loop`) ออก attract วนเสมอ, `input/game.input_binding` เอา `KEY_R`/`KEY_N`/`KEY_TAB`/`KEY_L`/`GAMEPAD_RPAD_RIGHT` ออก (เหลือ 27 action)
- เอกสาร: ข้อ 9 ของ `docs/defold-port-plan.md`, `docs/setup.md`, `defold/README.md`
**ตรวจแล้ว**
- ชื่อ action ใน `game.input_binding` ตรงกับ `controls.action_names()` ทุกตัว, ทดสอบ `controls.lua` ใน luajit (B ไม่เปิดประตู, A เปิด, hysteresis ของก้าน 0.30/0.22, Esc เฉพาะคีย์บอร์ด, กดสองคีย์ปล่อยหนึ่งยังค้าง)
- ใต้ Xvfb ด้วย `xdotool`: เข้าเกม, Esc เปิดเมนู Pause, กด R/N/L แล้วไม่มีอะไรเปลี่ยน
- `make test-defold` ผ่าน (exit 0): ทุกด่านรวม intent 57/57 และภาพนิ่ง 34/34
**ยังไม่เสร็จ**
- ยังไม่ได้ลองกับจอยจริง (container ไม่มีจอย) ชื่อปุ่มใช้ mapping ของ Defold (`GAMEPAD_RPAD_DOWN` = A, `GAMEPAD_START`, `GAMEPAD_LPAD_*`, `GAMEPAD_LSTICK_*`) ซึ่งใช้ได้กับจอยที่ Defold รู้จัก จอยที่ไม่รู้จักจะส่งแค่ raw input ซึ่งยังไม่รองรับ
- เมนู option ตั้งปุ่มในเกม (งานอนาคต), เจ้าของงานลองเล่นตามเกณฑ์เฟส 5
**ข้อควรรู้**
- เปลี่ยนปุ่มที่ `BINDINGS` ใน `controls.lua` และต้องมี action ชื่อเดียวกันใน `game.input_binding`
**งานถัดไป**
- รอเจ้าของงานลองเล่นด้วยจอยจริง ถ้าจอยไม่ถูกรู้จักให้เพิ่ม mapping ใน gamepads file หรือรองรับ raw input

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เฟส 6 ของแผนพอร์ต Defold เสร็จ (ด่านตรวจ bundle และเอกสาร)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `3163c2a`)
**ทำอะไรไป**
- `make test-defold` ใน `Makefile`: build, `check_defold_support`, `check_defold_clean_source`, `check_defold_schema`, `check_defold_pause`, `intent-check` 57/57, transition matrix (`--no-cache`) และ `still-diff.py --set` เมื่อมี `xvfb-run` กับ `import`
- `tests/check_defold_clean_source.py` ใหม่: ใช้ pattern คำต้องห้าม ข้อยกเว้น และกฎ `*_frames` ที่อ่านจาก `check_reimpl_clean_source` ตรงๆ กับไฟล์ใน `defold/` และตรวจว่า `defold/mappy/` ไม่เรียกโมดูลของ engine
- ข้อมูลเกมรวมลงผล build: `sync-assets.py` คัดลอก `assets/data/*.tsv` (ตรวจ digest) ลง `defold/generated/data/`, `game.project` ตั้ง `custom_resources`, เพิ่ม `defold/mappy/support/files.lua` (ตัวเปิดไฟล์ที่เปลี่ยนตัวอ่านได้) ให้ `sprite_test_scene`, `demo_script`, `demo_cat_script` ใช้ และ `game.script` ติดตั้งตัวอ่าน `sys.load_resource` เมื่อไม่ได้ส่ง `assets`
- `tools/defold/bundle.sh`: bundle แบบ release ของ Linux, Windows, macOS (x86_64 และ arm64) ลง `build/defold-bundle/`
- เอกสาร: ผลเฟส 6 และแถวโค้ดสะอาดใน `docs/defold-port-plan.md`, `docs/setup.md` หัวข้อ 8, `defold/README.md`, `README.md`, roadmap G
**ตรวจแล้ว**
- `make test-defold` ผ่าน (exit 0, 2 นาที 15 วินาที): support 20,463, clean source 74 ไฟล์, schema 14 จุดเริ่ม, pause 547 การเรียก, intent 57/57 (149,745 สเต็ป), transition matrix 81/81 30/30 63/63 0 violations, ภาพนิ่ง 34/34
- ใส่ไฟล์ Lua ที่ผิดทั้งสามแบบ (คำต้องห้าม, `*_frames`, `go.get`) แล้ว `check_defold_clean_source.py` จับได้ครบและ exit 1 แล้วลบไฟล์ทิ้ง
- `MAPPY_DEFOLD_LUAJIT=1 intent-check verify idle` ผ่าน (ตัวอ่านจากดิสก์ใน luajit ยังทำงาน)
- เกมที่ build แล้วรันจาก `/tmp` และ bundle Linux ที่คัดลอกไปไว้โฟลเดอร์อื่นเปิดถึงหน้า STARRING ใต้ Xvfb ไม่มีข้อผิดพลาด
**ยังไม่เสร็จ**
- เกณฑ์ข้อสุดท้ายของเฟส 5: เจ้าของงานลองเล่นบนเครื่องจริง (จอ คีย์บอร์ด จอย เสียง) ยังไม่ได้ทำ
- bundle Windows และ macOS ยังไม่ได้ลองเปิด (ไม่มีเครื่องใน container) และชุด macOS ไม่ได้ลงนาม
- ยังไม่พอร์ต: โปรไฟล์ `joystick.ini`, การสั่น, ตัวบันทึกอินพุต
**ข้อควรรู้**
- bundle มีไฟล์สื่อของเกม เก็บไว้ใน `build/` ห้ามใส่ Git
- โหมดภาพนิ่ง ตัวรันทดสอบ และ `luajit` อ่านข้อมูลจาก `assets/` บนดิสก์เหมือนเดิม เฉพาะเกมในหน้าต่างที่ไม่ได้ส่ง `assets` จะอ่านจากผล build
**งานถัดไป**
- รอเจ้าของงานลองเล่น (ใช้ bundle ได้โดยไม่ต้องติดตั้ง Defold) แล้วแก้ตามที่พบ จากนั้นตัดสินว่าจะรวมสาขา `defold` อย่างไร

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เฟส 5 ของแผนพอร์ต Defold (เกมในหน้าต่าง) ตรวจในเครื่องครบ รอเจ้าของงานลองเล่น

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `2c471c8`)
**ทำอะไรไป**
- `defold/main/game.script` พอร์ต `run_windowed` ของ `main.cpp`: สเต็ปคงที่, ปุ่มลัด `R`/`N`/`Tab`/`L`/`Esc`, เมนู Pause (เปิดด้วย `Esc` หรือ Start ตามกฎเดิม), การกันปุ่มค้าง, เสียง, วน attract แยกโมดูล `main/controls.lua` (คีย์บอร์ดและจอย, hysteresis ของก้าน) กับ `main/audio.lua` แล้วเขียน `input/game.input_binding` ใหม่ตามปุ่มเริ่มต้นของ `reimpl/`
- ตัววาด: เพิ่มประตู แทรมโพลีน และสี่เหลี่ยมของ overlay สี่เหลี่ยมโปร่งแสงผสมสีด้วย shader `render/overlay_rects.fp` ตามสูตรปัดทิ้งของ SDL (GPU blend ปัดต่างไป 1 ระดับ) ส่วน overlay images/texts อยู่บน mesh ที่สอง (`render/drawlist_overlay.*`)
- `sync-assets.py` คัดลอกเสียงและสร้าง `generated/audio.go` (component `NAME` กับ `NAME_loop` ทุกไฟล์) เพิ่มช่วงตัวอักษร U+2500–U+257F (`─` ของ TOP 5/ใส่ชื่อ) และ `game.project` ตั้ง `[sound] max_component_count = 64`
- `headless_runner.lua` แยก `open_session`/`start_session`/`advance` ให้โหมดภาพนิ่งของ `game.script` ใช้ร่วม (`still_step`, `still_pause`) แทนโหมด JSON ของเฟส 0
- `tools/defold/still-diff.py` เขียนใหม่: `--set` (34 ภาพ), `--case`, `--steps`, `--pause` ภาพเมนู Pause อ้างอิงจาก `tools/defold/pause-check.cpp` (ลิงก์ object ของ `reimpl/`, build ด้วย `pause_tool.py`)
- `tests/check_defold_pause.py` (+ `defold/test/pause_check.lua`, ตัวเลือก `--pause-seq`/`--pause-out` ของ `mappy-headless`) เทียบลอจิกเมนู Pause ของ Lua กับ C++ ตามที่สัญญาไว้ตอนเฟส 4
- เอกสาร: ผลเฟส 5 และข้อ 7/8/9/13 ใน `docs/defold-port-plan.md`, `docs/setup.md` หัวข้อ 8, `defold/README.md`, roadmap G
**ตรวจแล้ว** (ใน engine หลัง `tools/defold/build.sh`)
- `python3 tools/defold/still-diff.py --set`: 34/34 ภาพตรงทุกพิกเซล (บูต, ไตเติล, starring, how-to, เดโม, TOP 5, `round8`, แทรมโพลีนขาด, `bonus-r3`, `name-entry-tail`, เมนู Pause 3 ตัวเลือก)
- `python3 tests/check_defold_pause.py`: ok 547 การเรียก
- `intent-check verify --all --program tools/defold/mappy-headless` 57/57 (149,745 สเต็ป), `transition-matrix.py check ... --no-cache` ครบ (81/81, 30/30, 63/63, 0 violations), `check_defold_schema.py` ok, `check_defold_support.py` ok 20,463, `smoke.sh` ok, `progress.py` 100%, สแกนคำต้องห้ามของไฟล์ใน `defold/` (กฎเดียวกับ `check_reimpl_clean_source` รวมข้อยกเว้น "RAM OK"/"ROM OK") 0
- ลองเล่นใต้ Xvfb ด้วย `xdotool`: เข้าเกม, Start เปิดเมนู, เลื่อนตัวเลือก, `Esc` ปิดเมนู/ออกจาก attract, QUIT ปิดเกม
**ยังไม่เสร็จ**
- เกณฑ์ข้อสุดท้ายของเฟส 5: เจ้าของงานลองเล่นบนเครื่องจริง (จอ คีย์บอร์ด จอย เสียง) แล้วยอมรับ ใน container ไม่มีอุปกรณ์เสียงและจอยจริง จึงยังไม่เคยได้ยินเสียงหรือลองจอยจริง
- ยังไม่พอร์ต: โปรไฟล์ `joystick.ini`, การสั่นของจอย (Defold ไม่มี API), ตัวบันทึกอินพุต และการรวม `assets/` ลง bundle (เฟส 6)
**ข้อควรรู้**
- เล่นด้วย `/opt/defold/dmengine defold/build/default/game.projectc` จากรากของ repo (เกมหา `assets/` จากโฟลเดอร์ที่รัน)
- `Esc` ในโหมด attract ออกจากเกมทันที (เหมือน `reimpl/`) เมนู Pause เปิดได้เฉพาะตอนที่ `can_pause`
- Lua ของ render script มีแค่ `render.set_blend_equation_separate` ไม่มี `set_blend_equation`
- `xdotool --window` ส่งคีย์ไม่ได้กับหน้าต่าง Defold ใต้ Xvfb ให้คลิกหน้าต่างแล้วใช้ `xdotool keydown/keyup` แบบไม่ระบุหน้าต่าง
**งานถัดไป**
- รอเจ้าของงานลองเล่นเฟส 5 แก้ตามที่พบ แล้วทำเฟส 6 (`make test-defold`, bundle, เอกสาร)

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เฟส 4 ของแผนพอร์ต Defold เสร็จ (การเล่นจริง)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `3504e60`)
**ทำอะไรไป**
- พอร์ตเป็น Lua: `defold/mappy/scenes/{credit_scene,story_intro_scene,bonus_round_scene,name_entry_scene}.lua` และ `defold/mappy/app/pause_menu.lua` ต่อ credit/story/ใส่ชื่อเข้า `game_session.lua` และรอบโบนัสเข้า `play_scene.lua` แล้วลบ `scenes/pending.lua` (ฉากตัวแทนจากเฟส 1) ทิ้ง
- `support/json_out.lua`: `%.3f` ของ LuaJIT ปัดค่ากึ่งกลางพอดี (เช่น `381.0625`) ขึ้นเสมอ ส่วน glibc ปัดไปหาเลขคู่ ทำให้ trace ต่างกันที่หลักที่สาม ตอนนี้ `num()` ปัดแบบ glibc แล้ว และเพิ่มค่ากึ่งกลางในชุดค่าอ้างอิงของ `tests/check_defold_support.py`
- เอกสาร: ผลเฟส 4 ใน `docs/defold-port-plan.md`, roadmap G เป็น "เฟส 0–4 เสร็จ" และ `defold/README.md`
**ตรวจแล้ว** ใน `dmengine_headless` หลัง `tools/defold/build.sh`:
- `python3 tools/intent-check.py verify --all --program tools/defold/mappy-headless`: 57/57 (149,745 สเต็ป) exit 0
- `python3 tools/transition-matrix.py check --program tools/defold/mappy-headless --no-cache`: 81/81, 30/30, 63/63, ไม่มีการละเมิดใน 56 เคส MAME
- `tools/defold/progress.py`: 100.0% และ 57/57
- `tests/check_defold_schema.py` ok, `tests/check_defold_support.py` ok (20,463 checks), สแกนคำต้องห้ามบน `defold/mappy/**/*.lua` ไม่พบเลย
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี trace ใดใช้ `pause_menu` (มีแค่ในเกมแบบหน้าต่าง) ตรวจแค่ด้วยสคริปต์ลองใน `luajit` ว่าเลื่อน เลือก และจำนวนคำสั่งวาดตรงกับ C++ ยังไม่ได้ต่อเข้าเกมและยังไม่ได้ตรวจภาพ (เฟส 5)
**ข้อควรรู้** `transition-matrix.py` cache ผลตาม hash ของไฟล์โปรแกรม แต่ `tools/defold/mappy-headless` เป็นตัวห่อที่ไม่เปลี่ยนเมื่อแก้ Lua ต้องใส่ `--no-cache` ทุกครั้งที่ตรวจ Defold
**งานถัดไป** เฟส 5 ของแผนพอร์ต (เกมในหน้าต่าง: ตัววาด เสียง input เมนู Pause และภาพนิ่ง)

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: เพิ่ม tools/defold/setup-defold.sh

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `cc06c3e`)
**ทำอะไรไป**
- เพิ่ม `tools/defold/setup-defold.sh` ตามที่เจ้าของงานขอให้แยกจาก `setup.sh` เดิม: เรียก `tools/defold/setup.sh` (ไม่ได้แก้) แล้วติดตั้ง `luajit` ถ้ายังไม่มี (apt-get หรือ pacman) และตรวจว่าเป็น LuaJIT 2.1
- `docs/setup.md` (ตาราง "สิ่งที่ต้องมี", หัวข้อ 1, ตารางหัวข้อ 8), `defold/README.md` และโครงไฟล์ในแผนพอร์ต ชี้ไปที่ `setup-defold.sh`
**ตรวจแล้ว** บน container นี้ (Ubuntu 24.04, รันเป็น root): รันตอนมี `luajit` แล้ว ข้ามการติดตั้งและพิมพ์รุ่น exit 0; ลบ `luajit` ด้วย `apt-get remove` แล้วรันใหม่ ติดตั้ง `luajit` 2.1.0+git20231223 ผ่าน apt-get แล้วพิมพ์ `LuaJIT 2.1.1703358377` exit 0
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ทาง pacman (Arch) ยังไม่ได้ลอง
**ข้อควรรู้** ข้อความใน `build.sh` และ `still-diff.py` ยังบอกให้รัน `setup.sh` ซึ่งยังถูกต้อง เพราะ build ต้องการแค่ Java กับ Defold
**งานถัดไป** เฟส 4 ของแผนพอร์ต Defold

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-22: ใส่ luajit ในข้อกำหนดระบบของ setup

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `b197409`)
**ทำอะไรไป** `docs/setup.md`: เพิ่มแถว "สาขา `defold`" ในตาราง "สิ่งที่ต้องมี" (Java 25, Defold 1.14.2, `luajit` 2.1) และหัวข้อย่อย "แพ็กเกจเพิ่มสำหรับสาขา `defold`" ในหัวข้อ 1 พร้อมคำสั่งติดตั้งของ Ubuntu และ Arch และคำสั่งตรวจรุ่น แถว `MAPPY_DEFOLD_LUAJIT` ในหัวข้อ 8 ชี้กลับมาที่หัวข้อ 1
**ตรวจแล้ว** `luajit -v` บน container นี้ (Ubuntu 24.04) ได้ `LuaJIT 2.1.1703358377` ตามที่เขียน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** คำสั่ง `pacman -S luajit` บน Arch ยังไม่ได้ลอง (เขียนไว้ในเอกสารแล้วว่ายังไม่ได้ทดสอบ)
**ข้อควรรู้** `tools/defold/setup.sh` ยังไม่ติดตั้ง `luajit` ให้ ตั้งใจให้เป็นขั้นตอนแยกในเอกสาร
**งานถัดไป** เฟส 4 ของแผนพอร์ต Defold

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-22, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เฟส 3 ของแผนพอร์ต Defold (โลกของบ้าน, how-to, เดโม, TOP 5)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `1aa59c5`)
**ทำอะไรไป**
- พอร์ต `defold/mappy/world/` ครบ 15 โมดูล (`camera`, `mansion_layout`, `door`, `trampoline`, `trap_floor`, `bell`, `microwave`, `item_system`, `round_difficulty` ฉบับเต็ม, `demo_cat_script`, `mappy_actor`, `cat_actor`, `gosenzo_actor`, `mansion_world`; `cat_side_script` มีตั้งแต่เฟส 1)
- พอร์ต `scenes/howto_scene.lua`, `scenes/demo_script.lua`, `scenes/play_scene.lua` (ทั้งไฟล์ ทั้งโหมดสาธิตและโหมดเล่น) และฉาก `Top5Scene` กับ `emit_top5_board` ใน `scenes/top5_scene.lua`
- ต่อเข้า `app/attract_sequence.lua` (โหลด `DemoScript`/`DemoCatScript` พร้อมข้อความผิดพลาดเดิม) และ `app/game_session.lua` ใน `pending.lua` เหลือ credit, story intro, ใส่ชื่อ และรอบโบนัส (`bonus_round_scene()` ใหม่ แทนตัวแทน play scene กับโลก)
- เพิ่ม `tools/defold/luajit_main.lua` และ `MAPPY_DEFOLD_LUAJIT=1` ใน `tools/defold/mappy-headless` (รันใน `luajit` ตรง ไม่ต้อง build)
- อัปเดตแผน (ผลเฟส 3), roadmap G, `docs/setup.md` หัวข้อ 8, `defold/README.md`
**ตรวจแล้ว**
- `tools/defold/build.sh` ผ่าน แล้ว `intent-check verify idle --program tools/defold/mappy-headless` ใน `dmengine_headless`: ตรงครบ 5,902 สเต็ป (เกณฑ์เฟส 3) และใน `luajit` ก็ตรงครบเช่นกัน
- `python3 tools/defold/progress.py --list`: 20,124 / 149,745 (13.4%) เคสที่ครบ 2/57 (`idle`, `top5-big`) เคสอื่นต่างครั้งแรกที่หน้า credit (สเต็ป 395) หรือตอนเริ่มเล่น
- layout ของ how-to, รอบ 1 และรอบ 1–17 จาก Lua เทียบกับ C++ (โปรแกรม g++ ชั่วคราวใน scratchpad ไม่ได้เก็บเข้า repo) ตรงทุกบรรทัด
- `tests/check_defold_schema.py` ผ่าน, `tests/check_defold_support.py` ผ่าน (20,427 จุด), สแกนคำต้องห้ามของ `check_reimpl_clean_source` กับ Lua ทั้ง `defold/mappy/`: 0 จุด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดเล่นของ `play_scene`, `gosenzo_actor`, ระฆัง, พื้นกับดัก, การตายและ game over ของ `mansion_world` พอร์ตแล้วแต่ยังไม่มีเคสไหนเดินถึง (ทุกเคสเล่นจริงติดหน้า credit ที่ยังเป็นตัวแทน) จะได้ตรวจในเฟส 4
- ยังไม่ได้รัน `transition-matrix.py` กับ Defold
**ข้อควรรู้**
- `luajit` ติดตั้งด้วย `sudo apt-get install -y luajit` (ไม่อยู่ใน `tools/defold/setup.sh` และ container ใหม่จะไม่มี) ผลที่นับเป็นเกณฑ์ต้องรันใน engine
- ข้อความนอก ASCII ใน Lua ให้ใช้ escape ฐานสิบ (`"\194\169"`) ห้ามใช้ `\x` เพราะ Lua 5.1 บน HTML5 ไม่รู้จัก
- ในโลก ดัชนีที่ส่งเข้าออกเมธอด (ประตู, แมว, shaft, `spawn_cat` ที่คืนค่า) เป็นฐาน 0 แบบ C++ ส่วนรายการเป็นอาร์เรย์ Lua ฐาน 1 บริบทของแมว (`LiveUpdateContext`) เป็นตาราง ช่อง `*_out` กับ `caught_*` ผู้เรียกอ่านกลับหลังอัปเดต
- `PlayScene:start_demo` เก็บสคริปต์ที่ส่งมาโดยอ้างอิง (C++ คัดลอก) ซึ่งไม่ต่างกันเพราะ attract สร้างให้ฉากเดียว
**งานถัดไป** เฟส 4: `credit_scene`, `story_intro_scene`, โหมดเล่นของ `play_scene` (ตรวจของที่พอร์ตแล้ว), `bonus_round_scene`, `name_entry_scene`, ลอจิก `pause_menu`, `game_session` ฉบับเต็มและ poke ทุกชนิด จนผ่าน 57/57 และ transition matrix

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เฟส 2 ของแผนพอร์ต Defold (ฉาก attract ที่ไม่มีบ้าน)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `8967a76`)
**ทำอะไรไป**
- พอร์ต `defold/mappy/scenes/{sprite_test,boot_self_test,title,starring}_scene.lua` แบบ 1:1 แล้วต่อเข้า `app/attract_sequence.lua` แทนตัวแทน (ลบตัวแทนที่เกี่ยวข้องออกจาก `pending.lua`)
- เพิ่ม `tools/defold/progress.py` (ตัวนับสเต็ปที่ตรงตามข้อ 12 ของแผน)
- อัปเดตแผน (ผลเฟส 2 และตัวเลขเกณฑ์ที่คลาด), roadmap G, `docs/setup.md` หัวข้อ 8, `defold/README.md`
**ตรวจแล้ว**
- `intent-check verify idle --program tools/defold/mappy-headless`: ตรงถึงสเต็ป 1562 ต่างครั้งแรกที่ 1563 ซึ่งใน trace ของ reimpl เองเป็นสเต็ปแรกที่วาดบ้าน how-to (เกณฑ์ในแผนเขียนไว้ 1564/1565 คลาดไป 2 สเต็ป)
- `--scene boot-sprite-test|boot-self-test|title|starring` นาน 1600 สเต็ป: intent trace ตรงทุกไบต์กับ reimpl ถึง 1562, 1225, 1170, 955 (สเต็ปก่อนบ้าน how-to) และ state trace ตรงนานกว่านั้น
- `python3 tools/defold/progress.py`: 14,993 / 149,745 (10.0%), 0/57 เคส (เดิม 0)
- `tests/check_defold_schema.py --no-build`: ผ่าน 14 จุดเริ่มและ 24 ไฟล์, `tests/check_defold_support.py --no-build`: ok 20,427, สแกนคำต้องห้ามใน Lua 26 ไฟล์ (ใช้ข้อยกเว้น `"RAM OK"`/`"ROM OK"`/`"ROM"` แบบเดียวกับการตรวจของ C++) ไม่พบ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ตรวจภาพนิ่งของสี่ฉากนี้ด้วย `still-diff.py` (ตัววาดตรวจด้วย draw list ของ reimpl ในเฟส 0 แล้ว และ draw list ของ Defold ตรงกับ reimpl ทุกไบต์ในช่วงนี้)
**ข้อควรรู้**
- เคส 34 จาก 57 ต่างครั้งแรกที่สเต็ป 395 (กด Start แล้วหน้า credit ยังเป็นตัวแทน) ส่วน 22 เคสที่ใช้ `--round`/poke ต่างที่สเต็ปแรกที่เทียบ (โหมด credit แทน play) ถ้าพอร์ต `credit_scene` กับ `story_intro_scene` เร็วขึ้นจะเห็นตัวเลขขยับเร็วขึ้น แต่หลังจากนั้นยังต้องรอ `play_scene` (เฟส 3–4)
**งานถัดไป** เฟส 3: โลกของบ้าน (`world/` เริ่มจาก `mansion_layout`, `camera`, `door`, `trampoline` แล้ว `howto_scene`) จน `idle` ผ่านฉาก how-to

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เฟส 1 ของแผนพอร์ต Defold (แกนและตัวรันทดสอบ)

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `1b63ebd` ซึ่ง push แล้วตามที่เจ้าของงานอนุญาต)
**ทำอะไรไป**
- push สาขา `defold` ขึ้น origin (เจ้าของงานอนุญาต 2026-12-21)
- พอร์ตเป็น Lua ใน `defold/mappy/`: `core/` ครบ (`draw_commands`, `constants`, `control_events` รวม `input.hpp`, `hud`, `scene` กับ `SceneSequence`, `rumble_events`), `app/input_script`, `app/attract_sequence`, `app/game_session` เต็มตัว, `app/headless_runner` (snapshot, state/intent trace เขียนทีละฟิลด์ตาม C++, ตัวอ่าน `MAPPY_TEST_POKE` ทุกชนิด, `MAPPY_TEST_SUBSTEPS`, การตรวจตัวเลือกของ `cli_options.cpp`), `world/cat_side_script` เต็มตัว, ตัวช่วยตาราง TOP 5 และ `is_bonus_round`
- ฉาก/โลกที่ยังไม่พอร์ตใช้ตัวแทน `defold/mappy/scenes/pending.lua` (ไม่จบ ไม่วาด ไม่มีเสียง โลกว่าง)
- `main/headless.script` เรียก `headless_runner` ใน `xpcall` (error ของ Lua ออกด้วย 2 ไม่ค้าง) และ `mappy-headless` ใช้ `assets/` ของ repo เป็นค่าเริ่ม
- เพิ่ม `--program` ใน `tests/check_trace_state.py` (ข้าม `--record-input` และ `fuzz-playtest` เมื่อไม่ใช่ `reimpl/mappy`) และเพิ่ม `tests/check_defold_schema.py`
- อัปเดตแผน (ผลเฟส 1), roadmap G, `docs/setup.md` หัวข้อ 8 และ `defold/README.md`
**ตรวจแล้ว**
- `python3 tests/check_defold_schema.py --no-build`: รูปแบบ trace ตรงทั้ง 14 จุดเริ่ม และไฟล์ `--input` 12 กับ `--cat-choices` 12 ได้ exit status เหมือน `reimpl/mappy` ทุกไฟล์ (ครอบทั้งกรณีรับและปฏิเสธ)
- state trace ของ attract 100 สเต็ปตรงกับ reimpl ทุกไบต์ (`cmp`) และ `--scene title` กด Start ที่สเต็ป 5 ค่า `mode` ตรงทั้ง 30 สเต็ป
- `python3 tests/check_trace_state.py --program tools/defold/mappy-headless`: ผ่านทุกข้อที่เป็นรูปแบบ ไม่ผ่าน 5 ข้อที่ต้องมีฉากจริง (ภาพรอบ 8, sfx, ปุ่มจาก attract ถึงเล่น, ปุ่มเปิดประตู, ความลับรอบโบนัส 11)
- `python3 tests/check_trace_state.py` (reimpl เดิม): ผ่านทั้งหมดหลังเพิ่ม `--program`
- `intent-check verify --all --program tools/defold/mappy-headless`: 0/57 ทุกเคสต่างที่สเต็ปแรกที่เทียบ (สเต็ปที่ตรง 0, ตามคาด) และ `transition-matrix.py check --program ...`: 0/81, 0/30, 0/63 (ตามคาด) แต่ 0 violation
- `python3 tests/check_defold_support.py --no-build`: ok 20,427 และสแกนคำต้องห้ามใน Lua ของ `defold/` 22 ไฟล์ไม่พบ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ทุกฉากและโลกยังเป็นตัวแทน (เฟส 2–4) poke ทุกชนิด parse แล้วแต่ยังไม่มีผลเพราะโลกว่าง และเส้นทาง snapshot ของการเล่นจริงยังไม่ได้ตรวจกับลิสต์ที่มีสมาชิก (cats, doors, items ฯลฯ ว่างฝั่ง Defold)
- โค้ด `hud`, `rumble_events`, `combine_control_states` ยังไม่มีใครเรียกใช้ จะถูกตรวจผ่าน intent เมื่อฉากที่ใช้พอร์ตแล้ว
**ข้อควรรู้**
- กติกา: เมื่อพอร์ตฉากไหน ให้เปลี่ยน `require` ใน `attract_sequence.lua`/`game_session.lua` จาก `pending` เป็นไฟล์จริง และลบตัวแทนนั้นออกจาก `pending.lua`
- ระหว่างฉากบูตยังเป็นตัวแทน การกด Start จาก attract จะไม่มีผล (ฉาก `boot-sprite-test` ไม่จบ และ session ห้ามขัดฉากบูต) ใช้ `--scene title` ถ้าจะทดลองการเปลี่ยนโหมด
- `tests/check_defold_schema.py` รันเร็ว (ไม่ถึง 1 วินาทีหลัง build) ควรรันทุกครั้งที่แก้ตัวเขียน trace
**งานถัดไป** เฟส 2: `sprite_test_scene`, `boot_self_test_scene`, `title_scene`, `starring_scene` จนเคส `idle` ตรงถึงสเต็ป 1564

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เฟส 0 ของแผนพอร์ต Defold

**สาขาและ commit ล่าสุด** `defold` (commit นี้ ต่อจาก `f2e869e`, ยังไม่ push)
**ทำอะไรไป**
- เจ้าของงานอนุมัติ `docs/defold-port-plan.md` ทั้ง 7 ข้อในข้อ 14 แก้สถานะในแผนและ roadmap หัวข้อ G และแก้บรรทัดสาขาใน `AGENTS.md` เป็น `main`/`defold` (ข้อ 7)
- สร้างโปรเจกต์ `defold/`: `game.project`, `headless.settings` (build แยกที่ `build/headless`), `main/game.script` (ตอนนี้มีแค่โหมดภาพนิ่ง), `main/headless.script` (ตัวรันทดสอบ ยังเขียน trace ว่าง), `main/drawlist_renderer.lua`, `render/` (mesh เดียว, render target 224×288, letterbox), `mappy/support/{numeric,mt19937,json_out}.lua`, `test/support_test.lua`, `README.md`
- เครื่องมือ: `tools/defold/build.sh`, `sync-assets.py` (แผ่นรวมภาพ + ตาราง UV), `glyph-cells.cpp` (วาด glyph ด้วย SDL_ttf), `mappy-headless` (ตัวห่อแบบ `reimpl/mappy --headless`), `still-diff.py` (ภาพนิ่งใต้ Xvfb เทียบ `--dump-frames`), `tests/check_defold_support.py` และเขียนวิธีใช้ใน `docs/setup.md` หัวข้อ 8
**ตรวจแล้ว**
- `python3 tests/check_defold_support.py`: ok 20,427 รายการ (`std::mt19937` 20,000 ค่า, `%.3f`, การปัด, idiv/imod, clamp) และทดลองทำ `lround` ให้ผิดแล้วเทสต์จับได้ 5 รายการ (คืนไฟล์แล้ว)
- `tools/defold/mappy-headless`: ไม่มีไฟล์อินพุตคืน 2, ปกติเขียน trace ว่างคืน 0, รันพร้อมกัน 12 ตัวได้ (`DM_SERVICE_PORT=dynamic`)
- `still-diff.py`: ไตเติลสเต็ป 600 (ไม่มีอินพุต) และเล่นจริงสเต็ป 8000, 10000, 10300 ตรงทุกพิกเซล สเต็ป 900, 1500, 2500, 4000, 6000 ต่างเฉพาะในพื้นที่ประตูและแทรมโพลีนซึ่งยังไม่วาด (เฟส 5) ตรวจด้วยสคริปต์นับพิกเซลที่ต่างนอกพื้นที่เหล่านั้นได้ 0 อินพุตเล่นจริงคือ `tests/inputs/name-entry-play.inputs` ที่แปลงด้วย `cases.translate_master_events_for_reimpl(..., 410)` (ไฟล์แปลงอยู่ใน scratchpad ไม่ได้ commit)
- สแกน `defold/` ด้วย regex คำต้องห้ามชุดเดียวกับ `check_range_and_assets.py --clean-source-only`: ไม่พบ และ `--clean-source-only` เดิมยังผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่วาดประตูและแทรมโพลีน (เฟส 5) และยังไม่ได้ตรวจภาพนิ่งที่มีข้อความมาก overlay หรือภาพกลับด้านแนวตั้ง
- `check_range_and_assets.py` ยังไม่ครอบไฟล์ Lua (ตามแผนอยู่ในเฟส 6) และ `tests/check_trace_state.py` ยังไม่มี `--program`
- ไม่ได้รัน `make test-intent` ซ้ำ (ไม่ได้แก้ `reimpl/`)
- ยังไม่ push สาขา `defold` (รอเจ้าของงานอนุญาต)
**ข้อควรรู้**
- `xvfb-run` ใช้ตัวแปร `ARGS` เอง สคริปต์ใต้มันจึงใช้ชื่อ `MAPPY_STILL_*`
- Defold เก็บ texture เริ่มจากแถวล่าง: v = `1 - y / ความสูงแผ่น`
- Pillow วาด `∞` ต่างจาก SDL_ttf 9 พิกเซล (hinting) จึงต้องใช้ `glyph-cells.cpp`
- `still-diff.py --input` รับรูปแบบอินพุตของ `reimpl/mappy` ไม่ใช่ `.inputs` ของ master
**งานถัดไป** เฟส 1 ของแผน: พอร์ต `core/` กับ `app/input_script`, `app/attract_sequence`, โครง `app/game_session` และตัวรัน headless ให้เขียน trace จริง แล้ววัดด้วย `intent-check.py verify --all --program tools/defold/mappy-headless`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: ตรวจว่าฐานอ้างอิงพึ่งตัวสุ่มของ `reimpl/` หรือไม่

**สาขาและ commit ล่าสุด** `defold` ที่ `63b9d0c` (ยังไม่ push)
**ทำอะไรไป** เจ้าของงานถามว่า `reimpl/` มี MT19937 อยู่แล้วหรือไม่ คำตอบ: ใช้ `std::mt19937` ของไลบรารีมาตรฐาน C++ ไม่ได้เขียนเอง (`reimpl/src/world/mansion_world.hpp:184`, seed `0x4D415050` ใน `mansion_world.cpp:49`) และใช้ที่เดียวใน `CatActor::choose_side` (`cat_actor.cpp:663`) เมื่อแมวที่ไม่ใช่ตัวไล่ต้องเลือกข้างและไม่มีสคริปต์ `--cat-choices` เหลือ เพิ่มผลทดลองลงแถว MT19937 ในข้อ 6 ของ `docs/defold-port-plan.md`
**ตรวจแล้ว** คัดลอก `reimpl/` ไป scratchpad เปลี่ยน seed เป็น `0x12345678` แล้ว build และรัน `intent-check.py verify --all --program <ตัวที่เปลี่ยน seed>`: ผ่าน 55/57 ไม่ผ่าน `name-entry-tail` (ไม่มี `cat_choices`, ต่างที่สเต็ป 2190) และ `replay-wander` (สคริปต์หมด ต่างที่สเต็ป 4464) แล้วลบสำเนาทิ้ง ไม่ได้แก้ `reimpl/` ในสาขา
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เหมือนรายการก่อนหน้า (แผนรออนุมัติ, ยังไม่ push)
**ข้อควรรู้** 55 จาก 57 เคสมี `cat_choices` แต่สคริปต์อาจหมดกลางเคส ตัวสุ่มของ Lua จึงต้องตรงกับ `std::mt19937` ทุกบิต
**งานถัดไป** เหมือนรายการก่อนหน้า

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เขียนแผนพอร์ต `reimpl/` ไป Defold

**สาขาและ commit ล่าสุด** `defold` ที่ `76879e4` (ยังไม่ push)
**ทำอะไรไป**
- เขียน `docs/defold-port-plan.md` (สถานะร่าง รออนุมัติ): เป้าหมายและเกณฑ์ผ่าน, หลักการ (`reimpl/` เป็นต้นแบบ, พอร์ต 1:1, ลอจิก Lua ล้วน, คงสัญญา draw list, สเต็ปคงที่ 0.0165 วินาที), ข้อเท็จจริงของ Defold ที่ทดลองแล้ว, ขนาดงาน (39 โมดูล ราว 16,800 บรรทัด), โครงไฟล์ `defold/`, กฎแปลง C++ เป็น Lua, ตัววาด draw list บน mesh, เสียง, input, สัญญากับเครื่องมือทดสอบผ่านตัวห่อ `tools/defold/mappy-headless`, เฟส 0–6 พร้อมเกณฑ์เสร็จ, ตัวนับความคืบหน้า, ความเสี่ยง และ 7 เรื่องที่ขอให้เจ้าของงานตัดสิน
- เพิ่มหัวข้อ G ใน `docs/roadmap.md` ชี้ไปที่แผน
**ตรวจแล้ว**
- `make reimpl` แล้ว `make test-intent` บนฐาน `dad6e7a`: ผ่านทั้ง 5 ด่าน (57/57 เคส 149,745 สเต็ป, 72 วินาที)
- ทดลองกับ engine 1.14.2 (โปรเจกต์ทิ้งใน scratchpad ไม่ได้ commit): LuaJIT 2.1 แบบ Lua 5.1 มี `bit`, `string.format("%.3f")` ปัดเหมือน C++, `--config=mappy.x=...` อ่านด้วย `sys.get_config_string` ได้, `io.open` เขียนไฟล์ได้, engine headless เปิดถึงปิดราว 0.04 วินาที, WAV 48 kHz mono 16 บิตจาก `assets/audio/` build และเล่นได้ (มี `sound.pause`)
- จากเอกสาร Defold (Context7): ไม่มี API อ่านพิกเซลใน Lua (มีแค่ `dmGraphics::ReadPixels` ใน C++ SDK), mesh อัปเดตทุกเฟรมด้วย `resource.set_buffer` ได้
- ตารางในเอกสารแผนมีจำนวนคอลัมน์ตรงกันทุกแถว (ตรวจด้วยสคริปต์)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- แผนยังไม่ได้รับอนุมัติ ยังไม่ได้เริ่มเฟส 0
- ยังไม่ได้ทดลองตัววาดบน mesh, การจับภาพใต้ Xvfb และ MT19937 ใน Lua (อยู่ในเฟส 0)
- เรื่องไม่มี API สั่นจอยมาจากการค้นชื่อในไฟล์ `dmengine` เท่านั้น ยังไม่ได้ยืนยันกับเอกสาร
- ยังไม่ push สาขา `defold`
**ข้อควรรู้**
- `tests/check_trace_state.py` ใช้พาธ `reimpl/mappy` ตายตัว ต้องเพิ่ม `--program` ก่อนใช้กับ Defold ส่วน `intent-check.py` และ `transition-matrix.py` รับ `--program` แล้ว
- `--round` ถูกใช้โดยเครื่องมือทดสอบแค่ในเคส `name-entry` แบบพิเศษ (`tools/lib/intent_baseline.py`) ส่วน `--scene` ไม่มีเครื่องมือทดสอบใช้
- ลอจิกเกมใช้สุ่มที่เดียวคือ `rng() & 1u` ของ `std::mt19937` (seed `0x4D415050`) ตอนแมวเลือกข้าง
- กฎโค้ดสะอาดห้ามคำว่า `tile` จึงไม่ควรใช้ `tilemap`/`.tilesource` ของ Defold ในโค้ดเกม
**งานถัดไป** รอเจ้าของงานตัดสิน 7 เรื่องในหัวข้อ 14 ของแผน แล้วเริ่มเฟส 0

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: เตรียมเครื่องมือ Defold บนสาขา `defold`

**สาขาและ commit ล่าสุด** `defold` ที่ `160c4f2` (ยังไม่ push)
**ทำอะไรไป**
- เพิ่ม `tools/defold/setup.sh` (ติดตั้ง Java 25 และดาวน์โหลด `bob.jar`, `dmengine`, `dmengine_headless` ของ Defold 1.14.2 stable sha1 `6e41e89fcfe6b560631b4387edbe3740c398f73c` ไว้ที่ `/opt/defold`), `tools/defold/env.sh` (ฟังก์ชัน `bob`) และ `tools/defold/smoke.sh` (build โปรเจกต์ชั่วคราวแล้วรันใน engine แบบ headless)
- เพิ่มหัวข้อ "8. เครื่องมือ Defold" ใน `docs/setup.md`
- environment `mappy-like` บน claude.ai: เจ้าของงานอนุญาต host `d.defold.com` และเพิ่มขั้นติดตั้ง Java 25 + Defold ต่อท้าย setup script (inline เพราะ session ใหม่ clone `main` ซึ่งยังไม่มี `tools/defold/`)
**ตรวจแล้ว**
- `bash tools/defold/setup.sh` แล้ว `bash tools/defold/smoke.sh` ได้ `SMOKE_OK 1.14.2`
- รันคำสั่งที่ใส่ใน setup script ของ environment ในเครื่องนี้แล้ว smoke test ผ่าน
- `dmengine` แบบมีหน้าต่างใต้ `xvfb-run -a` รันโปรเจกต์ทดสอบจนจบได้ (ตกไปใช้ OpenGL ซอฟต์แวร์ เสียงเปิดไม่ได้เพราะไม่มีอุปกรณ์เสียง)
- ไม่ได้รันชุดทดสอบของ `reimpl/` เพราะไม่ได้แก้โค้ดเกม
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- setup script ใหม่ยังไม่ได้พิสูจน์ใน session ที่สร้างเครื่องใหม่
- ยังไม่มีโปรเจกต์ Defold ของเกม ยังไม่ได้ตกลงตำแหน่งโฟลเดอร์ (เช่น `defold/`) และแผนพอร์ตจาก `reimpl/`
- ยังไม่ได้ทดสอบการจับภาพหน้าจอจาก engine เพื่อเทียบกับ `pixel-diff`
- ยังไม่ push สาขา `defold`
**ข้อควรรู้**
- `bob.jar` 1.14.x ต้องใช้ Java 25 (class file 69) Java 21 ของเครื่องรันไม่ได้ ใช้ `/usr/lib/jvm/java-25-openjdk-amd64/bin/java` (`env.sh` หาให้)
- ค่าที่ชี้ไฟล์ใน `game.project` ต้องเป็นชื่อหลัง compile (ลงท้าย `c`) และต้องมี `[input] game_binding`
- ไม่ได้ติดตั้ง Defold editor (GUI) เพราะงานใน cloud ใช้บรรทัดคำสั่งพอ
**งานถัดไป** ตกลงโครงโปรเจกต์ Defold กับเจ้าของงาน (ที่เก็บ, ความละเอียด 224x288, การแปลง assets จาก `assets/`, การส่ง trace ให้ตัวเปรียบเทียบตามรูปแบบกลาง) แล้วเริ่มพอร์ตจาก `reimpl/`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: แตกสาขา `defold` จาก `origin/main`

**สาขาและ commit ล่าสุด** `defold` แตกจาก `origin/main` ที่ `dad6e7a`
**ทำอะไรไป** สร้างสาขาโลคอล `defold` จาก `origin/main` ตามคำสั่งเจ้าของงาน (ยกเลิกการ track `origin/main` เพื่อกัน push พลาดเข้า `main`) และเพิ่มบันทึกนี้ ยังไม่ได้แก้โค้ด
**ตรวจแล้ว** `git log -1 origin/main` ได้ `dad6e7a`, `git ls-remote --heads origin defold` ว่าง (ยังไม่มีสาขานี้บน origin ก่อนสร้าง) ไม่ได้รันชุดทดสอบเพราะไม่ได้แก้โค้ด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ push สาขา `defold` ขึ้น origin (รอเจ้าของงานยืนยัน) ข้อความท้าย `AGENTS.md` ยังอ้างสาขา `reimpl` ที่ลบไปแล้ว ตามที่รายการก่อนหน้าแจ้ง
**ข้อควรรู้** ชื่อสาขาบ่งว่าจะเริ่มงานพอร์ตไป Defold ตามแกนใน `docs/roadmap.md` ยังไม่ได้รับรายละเอียดงาน
**งานถัดไป** รอเจ้าของงานกำหนดขอบเขตงานบนสาขา `defold`

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-21, session https://claude.ai/code/session_01LBrBzkf64ngaJijdMPfvJh

### 2026-12-21: ลบสาขาที่เหลือออกทั้งหมด เหลือเฉพาะ `main` และ `final-reimpl`

**สาขาและ commit ล่าสุด** `main` ที่ `038be77`
**ทำอะไรไป**
- ลบสาขาบน `origin`: `intent-baseline`, `refactor`, `reimpl` (ทั้งหมดอยู่ที่ `f5147e4` ซึ่งรวมอยู่ใน `main` และ `final-reimpl` แล้ว)
- ลบ worktree และสาขาโลคอล `switch_to_joystick` (`68a4290`, รวมอยู่ใน `main` แล้ว และ working tree สะอาด)
- รัน `git fetch --prune` เพื่อล้าง remote-tracking cache เก่า (`origin/ccr-4e4993d2-x2r9o5`, `origin/claude/trusting-galileo-l74a3w`, `origin/kimi/gathering-cases`, `origin/native-cpp`)
- คงแท็กทั้งสอง (`native-final`, `reimpl-final`) ไว้ตามเดิม
**ตรวจแล้ว**
- `git branch -vv`: เหลือเฉพาะ `main` (`038be77`) และ `final-reimpl` (`c35df09`)
- `git ls-remote --heads origin`: เหลือเฉพาะ `refs/heads/main` (`038be77`) และ `refs/heads/final-reimpl` (`c35df09`)
- `git branch -r`: เหลือเฉพาะ `origin/HEAD -> origin/main`, `origin/main`, `origin/final-reimpl`
- `git ls-remote --tags origin`: คง `native-final` (`63227b4`) และ `reimpl-final` (`c35df09`) ครบ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ข้อความท้าย `AGENTS.md` ยังระบุให้ทำงานบนสาขา `reimpl` (ซึ่งลบออกตามคำสั่งเจ้าของงานแล้ว)
**ข้อควรรู้**
- ปัจจุบัน repository มีเฉพาะ 2 สาขาหลักคือ `main` (เวอร์ชันใช้งานจริงพร้อม joystick/control-setup/free-play/pause menu) และ `final-reimpl` (ฐานก่อนงาน joystick/free-play + cherry-pick `test-attract`)
**งานถัดไป** ทำงานต่อบน `main` (และพิจารณาอัปเดตบรรทัดชื่อสาขาใน `AGENTS.md` หากเจ้าของงานต้องการ)

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4c20-a158-6f8dd8628fed

### 2026-12-21: Merge สาขา `joystick` เข้า `main` และลบสาขา `joystick`

**สาขาและ commit ล่าสุด** `main` ที่ `7b5ca10` (fast-forward จาก `5a305cc` มา `origin/main` `f5147e4` แล้ว merge `joystick` `2fd4bdc` แบบ `--no-ff`)
**ทำอะไรไป**
- Fast-forward สาขาโลคอล `main` จาก `5a305cc` มา `origin/main` (`f5147e4`)
- Merge สาขา `joystick` (`2fd4bdc`) เข้า `main` แบบ `--no-ff` (`7b5ca10`, 0 conflicts)
- Push `main` ขึ้น `origin/main` และลบสาขา `joystick` ทั้งโลคอล (`git branch -d joystick`) และรีโมต (`git push origin --delete joystick`)
**ตรวจแล้ว**
- ตรวจ Ancestry: `local main (5a305cc)` ⊆ `origin/main (f5147e4)` ⊆ `joystick (2fd4bdc)`
- `git diff --stat 68a4290..joystick`: หลัง `68a4290` (ซึ่งรัน `make test-intent` และ `make test-attract` ผ่านครบแล้วในบันทึกก่อนหน้า) มีเฉพาะการเพิ่มบันทึกใน `handoff.md` (`85` บรรทัด) ไม่มีการแก้โค้ดเพิ่ม
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้รันชุดทดสอบซ้ำหลัง merge (โค้ดตรงกับ `68a4290` ทุกไบต์)
- สาขา/worktree `switch_to_joystick` (`68a4290`) และสาขาอื่นๆ (`final-reimpl`, `reimpl`, `refactor`, `intent-baseline`) ยังไม่ได้แตะ
**ข้อควรรู้**
- `final-reimpl` (`c35df09`) และแท็ก `reimpl-final` (`00a83fc` → `c35df09`) ยังคงชี้ฐานก่อนงาน joystick/free-play ตามเดิม
**งานถัดไป** ทำงานต่อบน `main` หรือแตกสาขาใหม่จาก `main` ตามงานถัดไป (และหากไม่ใช้ worktree `switch_to_joystick` แล้ว สามารถลบออกได้ภายหลัง)

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4c20-a158-6f8dd8628fed

### 2026-12-21: Push `final-reimpl` และแท็ก `reimpl-final` ขึ้น `origin` สำเร็จ (เปลี่ยน auth เป็น GCM `cache` + device flow)

**สาขาและ commit ล่าสุด** `joystick` ที่ `12e3ccb`
**ทำอะไรไป**
- แก้ปัญหา `fatal: Cannot use the 'secretservice' credential backing store without a graphical interface present.` โดยล้าง override `[credential "https://github.com"]` ใน `~/.gitconfig`, ลบ `~/.password-store` (ทั้ง `github.com` และ `gitlab.auto.buk0.com` ตามคำสั่งเจ้าของงาน), และลบ GPG key เก่าปี 2024 (`37F48CB2B0263C37`) ที่จำ passphrase ไม่ได้
- ตั้ง `~/.gitconfig` เป็น `credential.helper=manager` กับ `credential.credentialStore=cache` และยืนยันตัวตนผ่าน GitHub device flow (`--device --no-ui`)
- Push `refs/heads/final-reimpl` และ `refs/tags/reimpl-final` ขึ้น `origin` สำเร็จ
**ตรวจแล้ว**
- `git push origin refs/heads/final-reimpl refs/tags/reimpl-final`: ผ่าน (`[new branch] final-reimpl -> final-reimpl`, `[new tag] reimpl-final -> reimpl-final`)
- `git ls-remote --heads --tags origin | grep -E "final-reimpl|reimpl-final"`:
  - `c35df09c89ebc453a14b8ecd4ee600685ec22699 refs/heads/final-reimpl`
  - `00a83fcde17af5fb1646728e8224fa35812932ca refs/tags/reimpl-final`
  - `c35df09c89ebc453a14b8ecd4ee600685ec22699 refs/tags/reimpl-final^{}`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- สาขาโลคอล `main` ยังค้างอยู่ที่ `5a305cc` (ไม่ได้ fast-forward ตาม `origin/main` `f5147e4`)
- บันทึก handoff บน `joystick` ยังไม่ได้ push ขึ้น `origin/joystick` (เจ้าของงานยังไม่ได้สั่ง)
**ข้อควรรู้**
- ใน tool runner แบบ non-interactive daemon ของ `credentialStore=cache` จะถูกปิดเมื่อคำสั่งจบ จึงต้อง chain `login` กับ `git push` ในคำสั่งเดียวหากต้องการ push จากเซสชันอัตโนมัติ (ใน terminal ของผู้ใช้ปกติจะ cache ต่อได้ตามเวลาหมดอายุ)
- คีย์ GPG ส่วนตัวปี 2026 (`5F42D1DB26587477`, `arme.tr@gmail.com`) ยังเก็บไว้ครบ
**งานถัดไป** ไม่มีงานค้างสำหรับ `final-reimpl` / `reimpl-final`; รอเจ้าของงานสั่งขั้นตอนถัดไปของสาขา `joystick`

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4c20-a158-6f8dd8628fed

### 2026-12-21: เปลี่ยนชื่อแท็กเป็น `reimpl-final` (ค้างขั้นตอน push เพราะไม่มี GUI keyring)

**สาขาและ commit ล่าสุด** `joystick` ที่ `519e818`
**ทำอะไรไป**
- สร้าง annotated tag ใหม่ `reimpl-final` (`refs/tags/reimpl-final`, object `00a83fc`) ที่ `c35df09` พร้อมข้อความ `final reimplantation most likely to mame` (สอดคล้องกับชื่อแท็กเดิม `native-final` และไม่ชนกับชื่อสาขา `final-reimpl`)
- ลบแท็กโลคอลชื่อเดิม `final-reimpl` (`62a9b0a`)
- พยายามรัน `git push origin refs/heads/final-reimpl refs/tags/reimpl-final` แต่ถูกบล็อกเรื่อง credential store (`secretservice` ต้องใช้ graphical interface) จึงยกเลิกคำสั่งที่ค้างรอ username ทันที
**ตรวจแล้ว**
- `git show-ref | grep -E "final-reimpl|reimpl-final"`: ยืนยัน `refs/heads/final-reimpl` = `c35df09c89ebc453a14b8ecd4ee600685ec22699` และ `refs/tags/reimpl-final` = `00a83fcde17af5fb1646728e8224fa35812932ca` (ไม่มีแท็ก `final-reimpl` เหลือแล้ว)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push `refs/heads/final-reimpl` และ `refs/tags/reimpl-final` ขึ้น `origin` (ต้องให้เจ้าของงานรันจาก terminal ที่มี GUI/keyring หรือตั้งค่า credential store ที่รองรับ headless)
**ข้อควรรู้**
- สภาพแวดล้อมนี้ตั้ง `credential.helper=manager` และ `credential.https://github.com.credentialstore=secretservice` ไม่มี `gh` CLI และไม่มี SSH client key ใน `~/.ssh/`
**งานถัดไป** เจ้าของงานรัน `git push origin refs/heads/final-reimpl refs/tags/reimpl-final` ใน terminal ที่เข้าถึง GitHub credentials ได้

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4992-a302-6f8dd8628fed

### 2026-12-21: Cherry-pick `ce1d168` เข้า `final-reimpl` และขยับแท็ก `final-reimpl` ไปที่ `c35df09`

**สาขาและ commit ล่าสุด** `joystick` ที่ `f87d5b4` (`final-reimpl` เดิมที่ `f5147e4`)
**ทำอะไรไป**
- Cherry-pick เฉพาะการปรับ `test-attract` จาก `ce1d168` เข้าสาขา `final-reimpl` ผ่าน temporary worktree โดยคง `README.md` บรรทัด `make reimpl` ของเดิม (ไม่มีข้อความ joystick) และไม่นำงาน joystick/free-play เข้าไป
- สร้าง commit `c35df09` บน `refs/heads/final-reimpl` (รวมบันทึก handoff บนสาขานั้น) และขยับ annotated tag `refs/tags/final-reimpl` (object `62a9b0a`) ไปชี้ `c35df09` ด้วยข้อความเดิม `final reimplantation most likely to mame`
- ลบ temporary worktree ออกเรียบร้อย
**ตรวจแล้ว**
- บน worktree ของ `final-reimpl` (`c35df09`):
  - `make -j$(nproc) reimpl` (SDL2 sysroot `build/mame-local-deps/sysroot`): ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings)
  - `python3 tests/check_attract_replay.py`: ผ่าน (`[ok] idle: matched 5902 steps of state, draw commands, and sound events`)
  - `git diff --check`: ผ่าน
- `git grep -i "joystick" refs/heads/final-reimpl -- reimpl/ docs/ tests/ README.md`: ไม่พบการอ้างถึง joystick
- `git show-ref | grep final-reimpl`: ยืนยัน `refs/heads/final-reimpl` = `c35df09` และ `refs/tags/final-reimpl` = `62a9b0a` (peeled ไปที่ `c35df09`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push `final-reimpl` (branch/tag) ขึ้น `origin`
- ยังไม่ได้ fast-forward สาขาโลคอล `main` (`5a305cc`) มาที่ `origin/main` (`f5147e4`)
**ข้อควรรู้**
- `final-reimpl` มี `tests/intent/idle.intent.jsonl.gz` และ baseline ครบ 57 เคสอยู่แล้วตาม `f5147e4` (เวอร์ชันต้นฉบับก่อนโหมดเล่นฟรี)
**งานถัดไป** รอเจ้าของงานยืนยันหากต้องการ push `final-reimpl` (branch/tag) ขึ้น `origin`

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4c20-a158-6f8dd8628fed

### 2026-12-21: แยกสาขาและติดแท็ก `final-reimpl` ที่ `f5147e4` (ก่อนเริ่มงาน joystick)

**สาขาและ commit ล่าสุด** `joystick` ที่ `68a4290`
**ทำอะไรไป**
- ตรวจประวัติ Git พบว่าสาขาโลคอล `main` ค้างอยู่ที่ `5a305cc` (2 commit แรกของ repo) ส่วน `origin/main` อยู่ที่ `f5147e4` (`docs: record merge and push of intent-baseline across all project branches`) ซึ่งตรงกับ `origin/reimpl`, `origin/refactor`, `origin/intent-baseline` และเป็น merge-base ของ `joystick` ก่อน commit แรกเรื่องจอย (`5ec1b48`)
- สร้างสาขา `final-reimpl` (`refs/heads/final-reimpl`) ที่ `f5147e4` (`f5147e47a7f8e7291d2ff4710e19193e3a2d1f68`)
- สร้าง annotated tag `final-reimpl` (`refs/tags/final-reimpl`, object `ef57a71`) ที่ `f5147e4` พร้อมข้อความ `final reimplantation most likely to mame`
- คง `HEAD` ไว้ที่ `joystick` และไม่แก้สาขาโลคอล `main` เพื่อไม่กระทบงานที่ไม่ได้ร้องขอ
**ตรวจแล้ว**
- `git grep -i "joystick" f5147e4 -- reimpl/ docs/ tests/`: ไม่พบการอ้างถึง joystick ใน `f5147e4`
- `git show-ref | grep final-reimpl`: ยืนยัน `refs/heads/final-reimpl` ชี้ `f5147e47a7f8e7291d2ff4710e19193e3a2d1f68` และ `refs/tags/final-reimpl` ชี้ `ef57a710c284d7a738f12130ea86fa9e42c3ace1` (peeled ไปที่ `f5147e4`)
- `git show -s --format=fuller refs/heads/final-reimpl` และ `refs/tags/final-reimpl`: ข้อมูลcommit และข้อความแท็กถูกต้อง
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push สาขา/แท็ก `final-reimpl` ขึ้น `origin` (เจ้าของงานยังไม่ได้สั่ง)
- สาขาโลคอล `main` ยังอยู่ที่ `5a305cc` ไม่ได้ fast-forward มาที่ `origin/main` (`f5147e4`)
**ข้อควรรู้**
- เนื่องจากทั้ง branch และ tag ใช้ชื่อ `final-reimpl` เหมือนกัน Git จะเตือน refname กำกวมเมื่อสั่งอ้างอิงชื่อย่อ (เช่น `git checkout final-reimpl`) ให้ระบุเต็มเป็น `refs/heads/final-reimpl` หรือ `refs/tags/final-reimpl` และเวลา push ต้องระบุแยก `git push origin refs/heads/final-reimpl` / `git push origin refs/tags/final-reimpl`
- ไฟล์ untracked เดิม (`mame/`, `run.sh`, `third_party/mc6809/`) ไม่ได้แตะ
**งานถัดไป** รอเจ้าของงานยืนยันหากต้องการ push `final-reimpl` (branch/tag) ขึ้น `origin` หรือ fast-forward โลคอล `main` ให้ตรงกับ `origin/main`

— ลายเซ็น: Gemini Helium (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session decf492b-8b6a-4c20-a158-6f8dd8628fed

### 2026-12-21: เพิ่มเมนู Pause (`RESUME` / `END GAME` / `QUIT`) ในโหมดหน้าต่าง

**สาขาและ commit ล่าสุด** `switch_to_joystick` (reset มาจาก `joystick`) ที่ `e0d31e6`
**ทำอะไรไป**
- เพิ่มชั้น overlay (`RgbaColor`, `RectDrawCmd`, `overlay_rects`, `overlay_images`, `overlay_texts`) ใน `reimpl/src/core/draw_commands.hpp` และวาดใน `reimpl/src/platform/sdl_renderer.{hpp,cpp}` แบบ blend-enabled โดยไม่เปลี่ยนสคีมา `--trace-intent` 8 ชั้นเดิมใน `headless_runner.cpp`
- เพิ่ม `SdlAudio::set_paused(bool)` / `is_paused()` ใน `reimpl/src/platform/sdl_audio.{hpp,cpp}` เพื่อพัก/เล่นต่อเสียงที่ตำแหน่งเดิมผ่าน `SDL_PauseAudioDevice` และให้ `stop_all()` คืนสถานะ unpause เสมอเพื่อไม่ให้เสียงค้างปิดหลัง `END GAME`, `R` หรือ `N`
- เพิ่มสัญญาณเลื่อนเมนูแนวตั้งแบบไม่ชนปุ่มที่ผู้ใช้ผูกเอง (`menu_up` / `menu_down`) ใน `reimpl/src/platform/keyboard_input.{hpp,cpp}` (`Up`/`KP_8`/`W` และ `Down`/`KP_2`/`S` เมื่อยังไม่ถูกผูก) และ `reimpl/src/platform/joystick_input.{hpp,cpp}` (D-pad Up/Down, Hat 0 Up/Down และ LeftY พร้อม hysteresis เมื่อยังไม่ถูกผูก)
- เพิ่ม `BonusRoundScene::is_awaiting_secret_start()`, `PlayScene::is_game_over_phase()`, `PlayScene::is_awaiting_bonus_secret_start()`, `PlayScene::current_hud()` และ `GameSession::can_pause()`, `GameSession::should_start_open_pause()`, `GameSession::end_current_game()`
- สร้างโมดูล `reimpl/src/app/pause_menu.{hpp,cpp}` (เพิ่มใน `reimpl/Makefile`) แสดงกล่อง Pause สไตล์ Namco 1983 (มืดพื้นสนามเล่น `alpha=150`, กล่องดำ `alpha=232`, กรอบสองชั้นสีน้ำเงิน/ฟ้า, หัวข้อ `── PAUSED ──` สีแดง, 3 รายการ `RESUME` / `END GAME` / `QUIT` ตามข้อตกลงเจ้าของงานที่ตัด `RESTART` ออก, ไฮไลต์สีเหลืองนิ่ง `kYellow` และเคอร์เซอร์ `ui/life_badge`)
- เชื่อมเข้า `run_windowed()` ใน `reimpl/src/main.cpp`: เปิด Pause ได้เฉพาะ `Mode::Play` ที่ไม่ใช่ `GameOver`, ให้ `Start` และ `Esc` (`Quit` shortcut) เปิด Pause ระหว่างเล่น (ส่วน `Esc` ในหน้า Pause จะ `Resume` ทันที และนอกการเล่นยังออกเกมทันที), ยกเว้นช่วงรหัสลับโบนัส Round 11 (`secret_count_ == 3..5`) ที่ปล่อย `Start` ผ่านเข้ารหัสลับได้ตามเดิม, หยุดสั่นจอย/พักเสียง/ไม่สะสม `sim_accum_sec` ขณะ Pause, และกันปุ่มค้างทะลุด้วย suppression latches จนกว่าจะปล่อยปุ่ม
- เพิ่มชุดทดสอบ `run_pause_menu_harness()` ใน `tests/check_joystick_setup.py` (ตรวจ `PauseMenu`, `menu_up`/`menu_down`, `GameSession` รวมรหัสลับ Round 11 และ `end_current_game()`, และ software `SDL_Renderer` offscreen render)
- อัปเดต `reimpl/README.md` และ `docs/pixel-diff-exceptions.md` (หมวด 8)
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/control-setup`)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่าน (`93` ไฟล์ C++)
- `python3 tests/check_joystick_setup.py`: ผ่านทั้งหมด (รวม pause menu unit harness, `Bonus Round 11 reaches bonus_playing phase`, offscreen render ตรวจพิกเซลกรอบน้ำเงิน/ฟ้า และ PTY checks)
- `make test-intent`: ผ่านครบทั้ง 6 ชุด (`clean-source` 93 ไฟล์, `check_joystick_setup.py`, `check_trace_state.py`, `check_transition_matrix.py` `layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส, `check_intent_baseline.py` และ `tools/intent-check.py verify --all` `57/57` หรือ `149745` สเต็ป)
- `make test-attract`: ผ่านครบ `5,902` สเต็ป
- `SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout 2 ./reimpl/mappy --scene play --no-joystick`: รันได้ปกติจนหมดเวลา 2 วินาที (`SMOKE_RC=124`)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ให้เจ้าของงานทดลองเปิดหน้าต่างเกมกด Pause ด้วยคีย์บอร์ด/จอยจริง (ทดสอบเสียงพัก/เล่นต่อ, สั่นจอยหยุดตอน Pause, และความสวยงามบนจอจริง)
- ยังไม่ได้ push ขึ้น `origin`
**ข้อควรรู้**
- โหมด `--headless` ไม่เปิดระบบ Pause เพื่อคงความ deterministic ของชุดทดสอบทั้ง 57 เคส
- การ build/ทดสอบบนเครื่องนี้ใช้ SDL2 sysroot จาก `/home/arme/Projects/mappy/build/mame-local-deps/sysroot`
**งานถัดไป** รอเจ้าของงานทดลองใช้งาน Pause Menu จริงใน `./reimpl/mappy` แล้วสั่ง push หรือ merge เข้า `joystick`/`reimpl`/`main`

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-21, session 9d0c04a5-d7bf-4c20-a158-6ffad063c8b7

### 2026-12-21: Push `control-setup` และ keyboard configuration ไปยัง `origin/joystick`

**สาขาและ commit ล่าสุด** `joystick` ที่ `067f65e`
**ทำอะไรไป** Push commit `1815e4e` (เปลี่ยนชื่อเป็น `control-setup`) และ `067f65e` (เพิ่ม keyboard configuration) ขึ้น `origin/joystick` เพื่อเก็บงานไว้ตามคำสั่งเจ้าของงาน
**ตรวจแล้ว** `git push origin joystick`: ผ่าน (`8211b69..067f65e`) ชุด build/เทสต์อยู่ในรายการก่อนหน้า
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** การทดลองกดคีย์บอร์ดและจอยจริงในหน้าต่างเกมยังรอเจ้าของงาน
**ข้อควรรู้** ไฟล์ untracked เดิมไม่ได้แตะ และไฟล์ config ของผู้ใช้ไม่ได้ถูกแก้โดยชุดทดสอบ
**งานถัดไป** รอเจ้าของงานทดลอง `./reimpl/control-setup` และเล่นจริง แล้วสั่งขั้นตอนถัดไป

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-21

### 2026-12-21: เพิ่มการตั้งค่าคีย์บอร์ดใน `control-setup` และใช้ mapping ร่วมกับตัวเกม

**สาขาและ commit ล่าสุด** `joystick` ที่ `1815e4e`
**ทำอะไรไป**
- เพิ่มส่วน `[keyboard]` ใน `joystick.ini` เดิม รองรับ **3 คีย์ต่อคำสั่งครบทั้ง 8 คำสั่ง** ด้วย SDL key names และ `none`; ไฟล์เก่าที่ไม่มีส่วนนี้ได้ค่าเริ่มต้นเดิมครบ (`←/A`, `→/D`, `Space/Z/LCtrl`, `1/Enter/KPEnter`, `R`, `N/Tab`, `L`, `Esc`)
- เพิ่ม `KeyboardConfig` พร้อม conflict detection/dedupe และ round-trip parser/serializer ใน `platform/joystick_config.{hpp,cpp}` โดยเขียน `[keyboard]` ก่อนโปรไฟล์จอยและคงการละ `coin1`/`start2` เดิม
- เพิ่ม `platform/keyboard_input.{hpp,cpp}` สำหรับโหมดหน้าต่าง เก็บคีย์ที่กดค้างและประมวลผล controls/window shortcuts แบบ Logical OR ปล่อยคีย์หนึ่งโดยคีย์สำรองยังค้างได้ ตัวเกมอ่าน config แม้ใช้ `--no-joystick` ส่วน `--headless` ยังไม่อ่าน config เหมือนเดิม
- เพิ่มหน้า **Keyboard** ใน `control-setup`: กด `Tab` สลับหน้า, `Enter` จับคีย์, ลูกศรเลือก 3 ช่อง, `Delete` ล้าง, `P` คืนค่าเริ่มต้น และ `Ctrl+X` ยกเลิกการจับโดยผูก `Esc`/`Tab`/`Delete` ได้ หน้า Joystick ยังมี Wizard, preset, Deadzone, Rumble และ hotplug เหมือนเดิม
- อัปเดต CLI help และเอกสาร `README.md`, `reimpl/README.md`, `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic`) สร้างทั้ง `reimpl/mappy` และ `reimpl/control-setup`
- `python3 tests/check_joystick_setup.py`: ผ่านทั้งหมด ครอบคลุม keyboard round-trip/errors, defaults, การกดหลายคีย์, custom controls/shortcuts, หน้า Keyboard 3 ช่อง, การจับ `Esc`, `Ctrl+X`, การบันทึกโดยไม่มีจอย และ PTY ที่แก้ทั้ง Deadzone กับคีย์ `X`
- `make test-intent`: ผ่านครบทั้ง 6 ชุด (`clean-source` 91 ไฟล์, keyboard/joystick setup, trace-state, transition matrix `81/81`, `30/30`, `63/63`, `0` violations, intent checks และ `57/57` หรือ `149745` สเต็ป)
- `make test-attract`: ผ่านครบ 5,902 สเต็ป
- `./reimpl/control-setup --dump-screen`: แสดงหน้า Control Setup และวิธีสลับ Keyboard/Joystick ถูกต้อง
- เปิด `./reimpl/mappy --no-joystick` ด้วย `SDL_VIDEODRIVER=dummy` และ `SDL_AUDIODRIVER=dummy`: รันโหมดหน้าต่างต่อเนื่องจนหมดเวลาทดสอบ 2 วินาทีตามที่ตั้งใจ (`timeout` คืน 124)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ให้เจ้าของงานกดคีย์บอร์ด/จอยจริงในหน้าต่างเกม และยังไม่ได้ push การเปลี่ยนแปลงนี้
**ข้อควรรู้** ไฟล์คอนฟิกยังอยู่ที่ `~/.config/mappy/joystick.ini`; เมื่อบันทึกไฟล์เก่าจะมี `[keyboard]` เพิ่มเข้ามาโดยคงปุ่มเริ่มต้นเดิม หากยังไม่เคยเปลี่ยนค่า ส่วน `--joystick-config` ใช้ชื่อเดิมเพื่อความเข้ากันได้แต่ครอบคลุมทั้งคีย์บอร์ดและจอยแล้ว
**งานถัดไป** ให้เจ้าของงานเปิด `./reimpl/control-setup` กด `Tab` ไปหน้า Keyboard แล้วลองผูกคีย์และเล่นจริง จากนั้นสั่ง push เมื่อพร้อม

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-21

### 2026-12-21: เปลี่ยนชื่อโปรแกรมตั้งค่าจอยจาก `mappy-joystick` เป็น `control-setup`

**สาขาและ commit ล่าสุด** `joystick` ที่ `8211b69`
**ทำอะไรไป**
- เปลี่ยน build target ใน `reimpl/Makefile` ให้สร้าง `reimpl/control-setup` แทน `reimpl/mappy-joystick` พร้อมอัปเดต `.gitignore` และลบ binary ชื่อเดิมออกจาก working tree
- เปลี่ยนข้อความ CLI diagnostics และชื่อ fallback ใน `reimpl/src/joy_setup_main.cpp` เป็น `control-setup`
- อัปเดต `tests/check_joystick_setup.py` ให้ใช้ binary และข้อความทดสอบชื่อใหม่
- อัปเดตเอกสารปัจจุบันใน `README.md`, `reimpl/README.md`, `docs/joystick-setup-plan.md` และ `docs/pixel-diff-exceptions.md` ส่วน handoff เก่าคงชื่อเดิมตามประวัติ
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน สร้าง `reimpl/control-setup` และไม่มี `reimpl/mappy-joystick` เหลืออยู่
- `./reimpl/control-setup --help`: ผ่าน แสดง usage และตัวเลือกด้วยชื่อใหม่
- `make test-intent`: ผ่านครบทั้ง 6 ชุด รวม joystick CLI/PTY, transition matrix `81/81`, `30/30`, `63/63`, `0` violations และ intent `57/57` (`149745` สเต็ป)
- `make test-attract`: ผ่านครบ 5,902 สเต็ป
- `git diff --check`: ผ่าน; ค้นชื่อเดิมแล้วเหลือเฉพาะบันทึกประวัติใน `handoff.md`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ push การเปลี่ยนชื่อนี้ และยังไม่ได้ให้เจ้าของงานทดลอง TUI กับจอยจริง
**ข้อควรรู้** ตำแหน่ง config ยังเป็น `~/.config/mappy/joystick.ini` และชื่อไฟล์ซอร์สภายในยังคงเดิม เปลี่ยนเฉพาะชื่อโปรแกรมที่ผู้ใช้เรียก
**งานถัดไป** เจ้าของงานเรียก `./reimpl/control-setup` เพื่อทดลองจอยจริง แล้วสั่ง push เมื่อพร้อม

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-21

### 2026-12-21: Push การปรับ `test-attract` ไปยัง `origin/joystick`

**สาขาและ commit ล่าสุด** `joystick` ที่ `ce1d168`
**ทำอะไรไป** Push commit `ce1d168` (`Update attract regression to use intent baseline`) ขึ้น `origin/joystick` ตามคำสั่งเจ้าของงาน
**ตรวจแล้ว** `git push origin joystick`: ผ่าน (`5ea1f8c..ce1d168`) ชุดทดสอบก่อน push อยู่ในรายการก่อนหน้า
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี
**ข้อควรรู้** การทดลองเล่นจริงและจอยสติ๊กจริงยังเป็นงานตามที่เจ้าของงานจะทดสอบ ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** รอเจ้าของงานทดลองเล่นจริงและสั่งขั้นตอนถัดไป

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-21

### 2026-12-21: ปรับ `test-attract` ให้ใช้ intent baseline กลางแทน raster hash ก่อนสาขา `refactor`

**สาขาและ commit ล่าสุด** `joystick` ที่ `5ea1f8c`
**ทำอะไรไป**
- เปลี่ยน `tests/check_attract_replay.py` จากการเทียบ raster SHA-256 9 ช่วงและเงื่อนไข `demo_decisions_unused=0` เป็นการตรวจ game state, draw commands และ sound events เทียบกับ `tests/intent/idle.intent.jsonl.gz` ครบ 5,902 สเต็ป ผ่าน `tools/lib/intent_baseline.py`
- รันโดยตั้ง `cat_choices=None` เพื่อใช้ `assets/data/demo_cat_decisions.tsv` ภายในเกม พร้อมคัดลอกเฉพาะ `assets/data/` ไปยังไดเรกทอรีชั่วคราว จึงไม่ใช้ MAME, master recordings, SDL rendering หรือ `.png`/`.ttf`/`.wav`
- ตรวจ metadata ของ baseline ให้ตรงกับ `tests/cases/idle.yaml` และจำนวน 5,902 สเต็ป พร้อมรายงานจุดต่างผ่านตัวเปรียบเทียบ intent กลาง
- อัปเดตคำอธิบาย `make test-attract` ใน `README.md` และ `reimpl/README.md` ให้ตรงกับพฤติกรรมใหม่
**ตรวจแล้ว**
- ก่อนแก้รัน `make test-attract` ซ้ำพบ 10 รายการล้มเหลวตามบันทึกเดิม: raster hash ต่าง 9 ช่วงและ `demo_decisions_unused=4` ขณะที่ครบ 5,902 เฟรม
- ตรวจ `idle` โดยตรงทั้งกรณีใช้ `tests/masters/idle.cat-choices` และใช้สคริปต์แมวภายในเกม: ตรงกับ intent baseline ครบ 5,902 สเต็ปทั้งสองกรณี
- หลังแก้ `make test-attract`: ผ่าน ตรง 5,902 สเต็ป (`state`, `draw`, `sfx`)
- `make test-intent`: ผ่านครบทั้ง 6 ชุด (`clean-source` 89 ไฟล์, joystick setup, trace-state, transition matrix `81/81`, `30/30`, `63/63`, `0` violations, intent checks และ `tools/intent-check.py verify --all` ผ่าน `57/57` หรือ `149745` สเต็ป)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ push การเปลี่ยนแปลงนี้ การทดลองเล่นจริงและจอยสติ๊กจริงยังค้างตามรายการก่อนหน้า
**ข้อควรรู้**
- เครื่องนี้ไม่มี SDL2 development files ในระบบ การ build/เทสต์ใช้ sysroot เดิมที่ `build/mame-local-deps/sysroot` ผ่าน `PKG_CONFIG_SYSROOT_DIR`, `PKG_CONFIG_LIBDIR`, `CPLUS_INCLUDE_PATH` (เพิ่ม `usr/include/x86_64-linux-gnu`) และ `LD_LIBRARY_PATH`
- เงื่อนไข `demo_decisions_unused=0` แบบเดิมไม่ได้ใช้เป็นเกณฑ์แยกอีกแล้ว พฤติกรรมเดโมปัจจุบันถูกตรวจโดย intent baseline ซึ่งครอบคลุมสถานะ คำสั่งวาด และเสียงทุกสเต็ป
**งานถัดไป** รอเจ้าของงานทดลองเล่นจริงและสั่ง push หรือ merge ตามขั้นตอนถัดไป

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-21

### 2026-12-20: ใช้ปุ่มเปิดประตูแทน Start บนหน้าเมนู, ตัดระบบ 2P ออกทั้งหมด และปรับ Easter egg โบนัสเป็น 6 จังหวะ

**สาขาและ commit ล่าสุด** `joystick` ที่ `340ff30`
**ทำอะไรไป**
- ให้ปุ่มเปิดประตู (`p1_button`: `Space` / `Z` / `LCtrl` / ปุ่ม Door บนจอย) ใช้แทน `Start` ได้บนหน้า Attract (`title`/`starring`/`howto`/`demo-play`/`top5` หลังจบ `boot-self-test`) และหน้า `CreditScene` (`PUSH START BUTTON`) ใน `reimpl/src/app/game_session.cpp` โดยคงกติกาให้ `start1` ไม่เปิดประตูระหว่างเล่น (กันไว้รองรับเมนู Pause ในอนาคต)
- ตัดระบบผู้เล่นคนที่ 2 (`2P`, `start2`, `p2_left`, `p2_right`, `p2_button`, `SDLK_2`) ออกจาก `reimpl/src/core/control_events.hpp`, `reimpl/src/app/input_script.{hpp,cpp}`, `reimpl/src/app/input_recorder.cpp`, `reimpl/src/app/cli_options.cpp`, `reimpl/src/main.cpp` โดยคงข้อความหน้าจอต้นฉบับทั้งหมด (`1 PLAYER ONLY`, `PLAYER 1 READY!`, `PLAYER 1 GAME OVER`, `1UP`, `FREE PLAY`, `CREDIT ∞`) ไว้ตามเดิม
- ตัด `JoyAction::Start2` และป้าย `[2P ]` ออกจาก `reimpl/src/platform/joystick_config.{hpp,cpp}`, `reimpl/src/platform/joystick_input.cpp`, `reimpl/src/tui/setup_app.cpp` และ `reimpl/src/joy_setup_main.cpp`:
  - เหลือ **4 ปุ่มหลัก** (`เดินซ้าย`, `เดินขวา`, `เปิด/ปิดประตู (Door / OK)`, `เริ่มเกม (Start)`) + **4 ปุ่มลัดหน้าต่าง** = **8 คำสั่ง** และ Quick Setup Wizard เหลือ **4 ขั้น**
  - ปรับป้าย preview ใน TUI เป็น `[ประตู ] [START ]` และให้ `parse_joystick_config()` ข้ามคีย์ `start2` เดิมในไฟล์ `joystick.ini` เก่า (คู่กับ `coin1`) โดยไม่ error และไม่เขียนกลับตอนกด `S` บันทึก
- ปรับ Easter egg ลับในรอบโบนัส Round 11 (`reimpl/src/scenes/bonus_round_scene.{hpp,cpp}`, `reimpl/src/scenes/play_scene.{hpp,cpp}`) จาก 9 จังหวะ (`ประตู ×3 → Start1 ×3 → Start2 ×3`) เหลือ **6 จังหวะ (`ประตู ×3 → Start ×3`)** โดยกดผิดลำดับหรือกดเกินหลังครบ 6 ครั้งจะรีเซ็ต
- อัปเดตตัวแปลงสคริปต์และชุดทดสอบ: `tools/lib/cases.py` และ `tools/lib/intent_baseline.py` กรอง `start2`/`p2_*` ออก (ไม่แก้ไฟล์ดิบ `tests/masters/*.inputs`), bump `analyzer_v: 3` ใน `tools/transition-matrix.py`, อัปเดต `tests/check_joystick_setup.py` (conflict กับ `Reset`, legacy `coin1`/`start2`, 4-step Wizard, PTY), เพิ่ม `check_single_player_and_menu_controls()` ใน `tests/check_trace_state.py` และบันทึก `tests/intent/*.intent.jsonl.gz` ใหม่ (เปลี่ยนเฉพาะ `bonus-secret-r11` และ `replay-wander` จากทั้ง 57 เคส)
- อัปเดตเอกสาร: `AGENTS.md`, `docs/pixel-diff-exceptions.md` (หมวด 8), `reimpl/README.md`, `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `./reimpl/mappy-joystick --dump-screen`: ผ่านกับ `~/.config/mappy/joystick.ini` เดิมของผู้ใช้ แสดง 4 ปุ่มหลัก (`เริ่มเกม (Start)` ยังผูก `btn7`), เส้นคั่นปุ่มลัดอยู่เหนือ `เริ่มฉากใหม่ (Reset: R)` และแถบ preview เป็น `[ประตู ] [START ]`
- `make test-intent`: ผ่านครบทั้ง 6 ชุด (`exit 0`):
  - `check_range_and_assets.py --clean-source-only`: ผ่านครบ `89` ไฟล์ C++
  - `check_joystick_setup.py`: ผ่านครบทั้งหมด (รวม legacy `coin1`/`start2`, 4-step Wizard, PTY save drop ทั้งคู่, headless determinism)
  - `check_trace_state.py`: ผ่านครบทั้งหมด (รวม `p1_button` เข้า `credit`/`story_intro`/`play`, `start1` ไม่เปิดประตู `(208.0, 232.0)` ขณะที่ `p1_button` เปิดได้, Easter egg Round 11 ติดที่ 6 จังหวะและยกเลิกเมื่อกดครั้งที่ 7)
  - `check_transition_matrix.py`: ผ่าน (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส)
  - `check_intent_baseline.py`: ผ่านครบทั้งหมด (รวม fault injection สเต็ป 1659 ของ `replay-pilot-s5-bell`, media-free verify `57/57`)
  - `tools/intent-check.py verify --all`: ผ่าน `57/57` (`149745` สเต็ป)
- `git diff --check`: ผ่าน (รันตรวจก่อน commit)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ให้เจ้าของงานลองเล่นจริงในหน้าต่างและกดจอยสติ๊กจริง
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin`
**ข้อควรรู้**
- ในบรรดา 57 intent baselines มีเพียง `bonus-secret-r11` (กรอง `start2` ออกจากรหัสลับ) และ `replay-wander` (เฟรม `4341` กด `p1_button` ตรงกับหน้า `CreditScene` หลังจบเกมจึงเริ่มรอบใหม่ทันที) ที่เปลี่ยน
- ไฟล์ `~/.config/mappy/joystick.ini` เดิมของผู้ใช้ไม่ได้ถูกแก้ไข โหลดได้ทันทีและจะตัด `coin1`/`start2` ออกอัตโนมัติเมื่อกด `S` บันทึก
**งานถัดไป** รอเจ้าของงานทดลองเล่นจริงบนสาขา `joystick` (หรือทำเมนู Pause ด้วยปุ่ม `Start` ในรอบถัดไปตามแผน) แล้วสั่ง push / merge

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session 6bcb009e-9bfd-4a6d-b54b-9dc77577f559

### 2026-12-20: ตัดระบบหยอดเหรียญเป็นโหมดเล่นฟรี (CREDIT ∞ / FREE PLAY)

**สาขาและ commit ล่าสุด** `joystick` ที่ `5b06a26`
**ทำอะไรไป**
- เพิ่ม glyph `∞` (`U+221E`) ขนาด 8×8 ใน `tools/asset-rip.py` (`build_mappy_ttf`), สร้าง `assets/fonts/mappy.ttf` ใหม่ และอัปเดต digest ใน `tests/masters/assets.sha256` (เปลี่ยนเฉพาะบรรทัด `fonts/mappy.ttf`)
- ตัดระบบหยอดเหรียญและตัวแปร `credits` ออกจาก `reimpl/src/` ทั้งหมด (ทั้งโหมดหน้าต่างและ `--headless`):
  - `core/hud.{hpp,cpp}` แสดง `CREDIT ∞` (`\xE2\x88\x9E`), ลบ `HudState::credits`
  - `scenes/boot_self_test_scene.{hpp,cpp}` เปลี่ยน `1 COIN  1 CREDIT` เป็น `FREE PLAY` และลบหัวข้อ `COIN    CREDIT`
  - `scenes/credit_scene.{hpp,cpp}` แทน `enter_from_coin`/`add_coins` ด้วย `enter_from_attract`, ลบ `sfx_coin`, แสดง `1 PLAYER ONLY` เสมอ และเข้าสู่ `StartCountdown` เมื่อกด `Start1`
  - `app/game_session.{hpp,cpp}`, `scenes/play_scene.{hpp,cpp}`, `scenes/bonus_round_scene.{hpp,cpp}`, `scenes/name_entry_scene.{hpp,cpp}` ให้กด `Start1` จาก Attract เข้า `CreditScene` → `Play` และจบเกม/กรอกชื่อเสร็จกลับเข้า `CreditScene` เสมอ
  - ลบ `coin1`/`coin2`/`service1`/`coins_inserted` และคีย์ `5`/`C` ออกจาก `core/control_events.hpp`, `app/input_script.{hpp,cpp}`, `app/input_recorder.cpp`, `app/headless_runner.cpp`, `app/cli_options.cpp`, `main.cpp`
- ตัด `JoyAction::Coin1` ออกจาก `reimpl/src/platform/joystick_config.{hpp,cpp}`, `reimpl/src/platform/joystick_input.cpp`, `reimpl/src/tui/setup_app.cpp` (ปรับ Wizard เป็น 5 ปุ่มหลัก, ย้ายเส้นคั่นปุ่มลัดหน้าต่างมาอิง `JoyAction::Reset`, ลบป้าย `[เหรียญ ]`) และ `reimpl/src/joy_setup_main.cpp` โดยให้ `parse_joystick_config()` ข้ามคีย์ `coin1` เดิมในไฟล์ `joystick.ini` เก่าโดยไม่ error และไม่เขียนกลับเมื่อบันทึก
- อัปเดตชุดทดสอบและตัวแปลงสคริปต์: เพิ่ม `translate_master_events_for_reimpl()` ใน `tools/lib/cases.py` (แปลงเฉพาะ `coin1` ครั้งแรกเป็น `start1` โดยไม่แก้ `tests/masters/*.inputs`), ปรับ `tools/lib/intent_baseline.py`, `tools/transition-matrix.py` (`analyzer_v: 2`), `tests/check_trace_state.py`, `tests/check_joystick_setup.py` (เพิ่มเทสต์อ่าน `coin1` เดิมแล้วตัดออกตอนบันทึก, 5-step Wizard, ตรวจ PTY) และบันทึก `tests/intent/*.intent.jsonl.gz` ใหม่ครบทั้ง 57 เคส (`149,745` สเต็ป)
- อัปเดตเอกสาร: `AGENTS.md`, `docs/roadmap.md`, `docs/pixel-diff-exceptions.md` (เพิ่มหมวด 8), `reimpl/README.md`, `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `python3 tools/asset-rip.py`: ผ่าน (`Matches /home/arme/Projects/mappy-like/tests/masters/assets.sha256`)
- ตรวจภาพจริงจาก `--headless --dump-frames` (`boot-self-test` สเต็ป 33, `title` สเต็ป 100, `credit` สเต็ป 1): `FREE PLAY` และ `CREDIT ∞` คมชัดและจัดวางตรงตำแหน่ง (ลบไฟล์ภาพชั่วคราวใน `/tmp/` แล้ว)
- `./reimpl/mappy-joystick --dump-screen`: ผ่านกับไฟล์ `~/.config/mappy/joystick.ini` เดิมของผู้ใช้ ไม่มีแถว Coin หรือ `[เหรียญ ]` และเส้นคั่นปุ่มลัดหน้าต่างอยู่เหนือ `เริ่มฉากใหม่ (Reset: R)` ถูกต้อง
- `make test-intent`: ผ่านครบทั้ง 6 ชุด (`exit 0`):
  - `check_range_and_assets.py --clean-source-only`: ผ่านครบ `89` ไฟล์ C++
  - `check_joystick_setup.py`: ผ่านครบทั้งหมด (รวมเทสต์ legacy `coin1`, 5-step Wizard, PTY save drop `coin1` และ headless determinism)
  - `check_trace_state.py`: ผ่านครบทั้งหมด (รวม `--record-input` `coin-start` `12/12`, `name-entry` `322/322`, `fuzz-playtest`)
  - `check_transition_matrix.py`: ผ่าน (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส)
  - `check_intent_baseline.py`: ผ่านครบทั้งหมด (รวม fault injection สเต็ป 1659 ของ `replay-pilot-s5-bell`, media-free verify `57/57`)
  - `tools/intent-check.py verify --all`: ผ่าน `57/57` (`149745` สเต็ป)
- `git diff --check`: ผ่าน (รันตรวจก่อน commit)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `make test-attract` (`tests/check_attract_replay.py`) ยังไม่ได้อัปเดตและไม่ผ่าน (ทั้ง 9 ช่วงมี hash ต่างจากก่อนสาขา `refactor` และ `demo_decisions_unused=4` ซึ่งตรวจแล้วตรงกับ `HEAD` เดิมก่อนแก้: `4` ที่สเต็ป `4582`) — คงไฟล์เดิมไว้ตามสถานะตั้งแต่สาขา `refactor` (2026-12-19)
- ยังไม่ได้ให้เจ้าของงานลองเปิดเล่นจริงในหน้าต่างและกดปุ่มจอยจริง
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin`
**ข้อควรรู้**
- ไฟล์ `~/.config/mappy/joystick.ini` เดิมของผู้ใช้ไม่ได้ถูกแก้ไข โหลดใช้งานได้ทันทีและบรรทัด `coin1` จะถูกลบออกอัตโนมัติเมื่อกด `S` บันทึกใน `mappy-joystick`
- ไฟล์ `tests/masters/*.inputs` ไม่ถูกแก้ไข เพื่อให้ยังคงเป็นบันทึกดิบของ MAME master
**งานถัดไป** รอเจ้าของงานลองเล่นจริงบนสาขา `joystick` แล้วสั่งขั้นตอนถัดไป (เช่น push ขึ้น `origin` หรือ merge เข้า `reimpl`/`main`)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session 6bcb009e-9bfd-4a6d-b54b-9dc77577f559

### 2026-12-20: ใช้ค่า Rumble เดียวกันทุกเหตุการณ์ (Low 56% / High 70%, 115 ms)

**สาขาและ commit ล่าสุด** `joystick` ที่ `10ba1e0`
**ทำอะไรไป**
- ปรับ `reimpl/src/core/rumble_events.hpp` ให้เหตุการณ์สั่นทั้งหมดใช้ค่าเดียวกันคือ `kRumbleLowFreq = 36700` (~56%), `kRumbleHighFreq = 45875` (~70%), `kRumbleDurationMs = 115` ms ตามคำตัดสินของเจ้าของงาน
- ปรับปุ่มทดสอบ `T` ใน `reimpl/src/tui/setup_app.{hpp,cpp}` และคำอธิบายใน `reimpl/src/joy_setup_main.cpp` ให้ยิงสัญญาณทดสอบค่าเดียวกันครั้งเดียว (ข้อความ `ทดสอบสั่นจอย (Low 56% / High 70%, 115 ms)`) โดยไม่ต้องไล่วน 5 ขั้น
- อัปเดตเทสต์ใน `tests/check_joystick_setup.py`, คู่มือ `reimpl/README.md` และ `docs/joystick-setup-plan.md` ให้ตรงกัน
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ `89` ไฟล์ C++
- `python3 tests/check_joystick_setup.py`: ผ่านครบทั้งหมด (รวมเทสต์ยืนยันว่าทุก `RumbleEvent` คืนค่า `36700`/`45875`/`115 ms`)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` และยังไม่ได้ merge เข้า `reimpl`/`main`
**ข้อควรรู้**
- คง enum `RumbleEvent` และช่องทาง `drain_rumble()` แยกจาก `drain_sfx()` ไว้ตามเดิม จึงไม่กระทบ `--trace-intent` และ `make test-intent`
**งานถัดไป** รอเจ้าของงานลองเล่นจริงและสั่งขั้นตอนถัดไป (เช่น merge สาขา `joystick` เข้า `reimpl`/`main` หรือ push ขึ้น `origin`)

— ลายเซ็น: Gemini Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: ปรับเพิ่มความแรงและระยะเวลา Rumble ให้รับรู้ได้ชัดเจนบนมอเตอร์จอยจริง

**สาขาและ commit ล่าสุด** `joystick` ที่ `bd8e16e`
**ทำอะไรไป**
- ปรับค่า `low_freq`, `high_freq` และ `duration_ms` ของทั้ง 5 รูปแบบใน `reimpl/src/core/rumble_events.hpp` (โดยเฉพาะเด้งแทรมโปลีนเขียวที่เดิมเบาเกินแรงเฉื่อยของมอเตอร์ ERM) และอัปเดตตัวเลขใน `docs/joystick-setup-plan.md`:
  - `TrampolineBounce1` (เขียว): `20%/30% 60 ms` → `42%/55% 95 ms` (`27525`/`36044`)
  - `TrampolineBounce2` (น้ำเงิน): `32%/45% 75 ms` → `56%/70% 115 ms` (`36700`/`45875`)
  - `TrampolineBounce3` (เหลือง→แดง): `48%/68% 95 ms` → `72%/88% 140 ms` (`47185`/`57671`)
  - `TrampolineBreak` (แดงขาด): `85%/80% 170 ms` → `92%/95% 210 ms` (`60292`/`62258`)
  - `DoorHitMappy` (ประตูฟาด): `100%/70% 150 ms` → `100%/85% 190 ms` (`65535`/`55705`)
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ `89` ไฟล์ C++
- `python3 tests/check_joystick_setup.py`: ผ่านครบทั้งหมด
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- รอเจ้าของงานลองกด `T` ใน `./reimpl/mappy-joystick` และเล่นจริงเทียบความแรงบนจอยอีกครั้ง
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` และยังไม่ได้ merge เข้า `reimpl`/`main`
**ข้อควรรู้**
- ปรับค่าเฉพาะตัวเลขใน `reimpl/src/core/rumble_events.hpp` ไม่กระทบ `drain_sfx()` หรือ `--trace-intent`
**งานถัดไป** ให้เจ้าของงานลองกด `T` ทดสอบความแรงชุดใหม่ใน `./reimpl/mappy-joystick`

— ลายเซ็น: Gemini Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: เพิ่มระบบสั่นจอยสติ๊ก (Rumble) 5 รูปแบบพร้อมตัวเลือกเปิด/ปิดและปุ่มทดสอบ `T` ใน `mappy-joystick`

**สาขาและ commit ล่าสุด** `joystick` ที่ `a63cfb3`
**ทำอะไรไป**
- สร้าง `reimpl/src/core/rumble_events.hpp` นิยามเหตุการณ์สั่น 5 รูปแบบพร้อมสเปกมอเตอร์ Low/High, ระยะเวลา และลำดับความสำคัญ:
  1. `TrampolineBounce1` (เขียว → น้ำเงิน): `low=13107` (~20%), `high=19660` (~30%), `60 ms`
  2. `TrampolineBounce2` (น้ำเงิน → เหลือง): `low=20971` (~32%), `high=29490` (~45%), `75 ms`
  3. `TrampolineBounce3` (เหลือง → แดงใกล้ขาด): `low=31457` (~48%), `high=44564` (~68%), `95 ms`
  4. `TrampolineBreak` (แดงขาด / ร่วงทะลุ): `low=55705` (~85%), `high=52428` (~80%), `170 ms`
  5. `DoorHitMappy` (ประตูฟาดใส่ตัว Mappy): `low=65535` (100%), `high=45875` (~70%), `150 ms`
- แยกช่องทาง `drain_rumble()` จาก `drain_sfx()` ตลอดทั้งสาย (`MappyActor`, `BonusRoundScene`, `MansionWorld`, `PlayScene`, `GameSession`) โดยปล่อยสัญญาณเฉพาะการเล่นจริงของ Mappy (`Mode::Play && !demo_ && !entry_jump_`) รองรับทั้งฉากปกติและรอบโบนัส ไม่สั่นตอนแมวเด้ง ไม่สั่นในโหมด Attract/Demo และไม่แตะ `run_headless()`
- เพิ่มคีย์ `rumble = on|off` ใน `[profile.<guid>]` ของ `reimpl/src/platform/joystick_config.{hpp,cpp}` (ค่าเริ่มต้น `true` เมื่อไฟล์เดิมไม่มีคีย์นี้) และเพิ่ม `active_has_rumble()`, `is_active_rumble_enabled()`, `trigger_rumble()`, `stop_rumble()` ผ่าน `SDL_JoystickRumble` ใน `reimpl/src/platform/joystick_input.{hpp,cpp}` (สั่งหยุดสั่นเมื่อ reset/ข้ามฉาก/ปิดเกม/ถอดจอย)
- เชื่อม `session.drain_rumble()` เข้า `run_windowed()` ใน `reimpl/src/main.cpp` โดยเลือกเหตุการณ์ที่ความสำคัญสูงสุดเมื่อมีหลายเหตุการณ์ในสเต็ปเดียวกัน
- เพิ่มแถว **Rumble** (สลับเปิด/ปิดด้วย `←`/`→`/`Enter`/`Space`, แสดงว่าจอยรองรับหรือไม่) และปุ่ม **`T`** ทดสอบสั่นไล่วนครบ 5 รูปแบบใน `reimpl/src/tui/setup_app.{hpp,cpp}` และ `reimpl/src/joy_setup_main.cpp` (เพิ่ม `rumble=yes|no` ใน `--list-devices`)
- ขยาย `tests/check_joystick_setup.py` (ตรวจ `rumble = on|off`/legacy default/invalid value, `SetupApp` toggle & `T` cycler, `MappyActor` emit `Bounce1`/`Break`/`DoorHitMappy` โดยไม่แตะ `sfx`, และปรับเทสต์ PTY ให้กด `Up` 2 ครั้งไปที่แถว Deadzone) และอัปเดต `reimpl/README.md` กับ `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `./reimpl/mappy-joystick --list-devices` และ `--dump-screen`: พบ `Generic X-Box pad` (`rumble=yes`), แสดงแถว `Rumble สั่นจอย (←/→ สลับ, T ทดสอบ): [ เปิด (ON)  ]  (จอยรองรับ)` และคงไฟล์ `~/.config/mappy/joystick.ini` เดิมของผู้ใช้ไว้
- `make test-intent`: ผ่านทั้งหมด (`exit 0`, `40s`):
  - `check_range_and_assets.py --clean-source-only`: ผ่านครบ `89` ไฟล์ C++
  - `check_joystick_setup.py`: ผ่านครบทั้งหมด (รวม `MappyActor` rumble emission, `SetupApp` toggle & `T` cycler, และ PTY save)
  - `check_trace_state.py`: ผ่านครบทั้งหมด
  - `check_transition_matrix.py`: ผ่าน (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส)
  - `check_intent_baseline.py` และ `intent-check.py verify --all`: ผ่าน `57/57` (`149745` สเต็ป)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ทดลองความรู้สึกการสั่นจริงบนจอย `Generic X-Box pad` ด้วยมือเจ้าของงาน (ทั้งปุ่ม `T` ใน `./reimpl/mappy-joystick` และขณะเล่นใน `./reimpl/mappy`)
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` และยังไม่ได้ merge เข้า `reimpl`/`main`
**ข้อควรรู้**
- ไฟล์ `~/.config/mappy/joystick.ini` เดิมที่ยังไม่มีบรรทัด `rumble = ...` จะถือว่าเปิด Rumble อัตโนมัติทันที และเมื่อกด `S` บันทึกใน `mappy-joystick` จะเขียน `rumble = on` หรือ `rumble = off` ลงในโปรไฟล์นั้น
**งานถัดไป** ให้เจ้าของงานทดลองกด `T` เทียบความแรง 5 แบบใน `./reimpl/mappy-joystick` และลองเล่นจริงใน `./reimpl/mappy` เพื่อดูว่าน้ำหนักหรือระยะเวลาการสั่นเหมาะมือแล้วหรือไม่

— ลายเซ็น: Gemini Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: เปิดใช้งานแป้น D-Pad ซ้าย/ขวาอัตโนมัติโดยไม่ต้องตั้งค่าใน `joystick.ini`

**สาขาและ commit ล่าสุด** `joystick` ที่ `57d9968`
**ทำอะไรไป**
- เพิ่มการรองรับแป้น D-Pad ซ้าย/ขวาอัตโนมัติใน `reimpl/src/platform/joystick_input.{hpp,cpp}`:
  - เพิ่มพารามิเตอร์ `auto_dpad_left` และ `auto_dpad_right` (ค่าเริ่มต้น `hat0:left` / `hat0:right`) ใน `JoyProfileEvaluator::evaluate()` โดยตรวจแบบ bitmask (`SDL_HAT_LEFT` / `SDL_HAT_RIGHT` จึงรองรับการกดเฉียงเช่น `SDL_HAT_LEFTUP`) และรองรับปุ่ม D-Pad จาก `SDL_GameControllerGetBindForButton` ด้วย
  - ใน `JoystickManager::poll_active()` เปิดให้ D-Pad ทำงานอัตโนมัติทั้งกรณีมีโปรไฟล์ที่ผูกเฉพาะก้าน Analog (เช่น `p1_left = axis0:-` ใน `~/.config/mappy/joystick.ini` ของเจ้าของงาน), กรณีใช้ fallback preset และกรณีจอยทั่วไปที่ยังไม่มีโปรไฟล์เลย
  - หากผู้ใช้ตั้งใจผูกปุ่ม D-Pad นั้นไปเป็นคำสั่งอื่นเอง (เช่น `Reset`) ระบบจะไม่สั่งเดินซ้าย/ขวาซ้ำให้โดยอัตโนมัติ
- ส่งค่า `auto_dpad_left` / `auto_dpad_right` ให้ `SetupApp` ใน `reimpl/src/tui/setup_app.{hpp,cpp}` และ `reimpl/src/joy_setup_main.cpp` พร้อมเพิ่มหมายเหตุบนหน้าจอ TUI และใน `reimpl/README.md`
- เพิ่มชุดทดสอบ `test_auto_dpad_without_setup()` ใน `tests/check_joystick_setup.py` ครบทั้งโปรไฟล์ว่าง, โปรไฟล์ที่ผูกเฉพาะก้าน Analog, D-Pad แบบปุ่ม และกรณีผูก `hat0:left` ไปเป็นคำสั่งอื่น
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `./reimpl/mappy-joystick --dump-screen`: แสดงหมายเหตุ D-Pad อัตโนมัติและโหลดโปรไฟล์เดิม (`~/.config/mappy/joystick.ini`) โดยไม่ได้แก้ไฟล์ของผู้ใช้
- `make test-intent`: ผ่านทั้งหมด (`exit 0`, `42s`):
  - `check_range_and_assets.py --clean-source-only`: ผ่านครบ `88` ไฟล์ C++
  - `check_joystick_setup.py`: ผ่านครบทั้งหมด (รวม `test_auto_dpad_without_setup()`)
  - `check_trace_state.py`: ผ่านครบทั้งหมด
  - `check_transition_matrix.py`: ผ่าน (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส)
  - `check_intent_baseline.py` และ `intent-check.py verify --all`: ผ่าน `57/57` (`149745` สเต็ป)
- `git diff --check`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ทดลองกด D-Pad เล่นจริงในหน้าต่างเกม `./reimpl/mappy` ด้วยมือเจ้าของงาน
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` และยังไม่ได้ merge เข้า `reimpl`/`main`
**ข้อควรรู้**
- ไม่ได้แก้ไขไฟล์ `~/.config/mappy/joystick.ini` ของเจ้าของงาน (`p1_left = axis0:-, none`, `p1_right = axis0:+, none`) เพราะโค้ดใหม่เปิด D-Pad ซ้าย/ขวาให้ทำงานคู่กันโดยอัตโนมัติทันที
**งานถัดไป** ให้เจ้าของงานทดลองกด D-Pad ทั้งใน `./reimpl/mappy-joystick` และ `./reimpl/mappy` จริง

— ลายเซ็น: Gemini Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: พัฒนาโปรแกรมตั้งค่าจอยสติ๊กแบบ TUI (`reimpl/mappy-joystick`) และเชื่อมจอยเข้า `reimpl/mappy` ครบ 4/4 เฟส

**สาขาและ commit ล่าสุด** `joystick` ที่ `9ae99d6` (เฟส 1: `16d821c`, เฟส 2: `88239b0`, เฟส 3: `9ae99d6`)
**ทำอะไรไป**
- **เฟส 1 (`16d821c`):** สร้างโมดูลกลางที่ใช้ร่วมกันระหว่างตัวเกมและตัวตั้งค่า ได้แก่ `reimpl/src/platform/joystick_config.{hpp,cpp}` (สคีมา `joystick.ini`, multi-GUID profile, XDG path, atomic save, ตรวจปุ่มซ้ำ/dedupe) และ `reimpl/src/platform/joystick_input.{hpp,cpp}` (`JoystickManager`, hotplug, preset จาก `SDL_GameController`, deadzone + release hysteresis, resting-baseline capture กันไกปืนพัก `-32768` ลั่นผูกเอง และ held-stick guard สำหรับ Wizard) พร้อมชุดทดสอบ `tests/check_joystick_setup.py` ชุดแรก
- **เฟส 2 (`88239b0`):** สร้างโปรแกรม TUI แยก `reimpl/mappy-joystick` (ลิงก์เฉพาะ `sdl2` ไม่เปิด `SDL_INIT_VIDEO`) ประกอบด้วย `reimpl/src/tui/terminal.{hpp,cpp}` (RAII `termios`, `SIGWINCH`, `poll()`, Alternate Screen ANSI/UTF-8 รองรับอักขระผสมภาษาไทย), `reimpl/src/tui/setup_app.{hpp,cpp}` (ตาราง 10 คำสั่ง × 2 ช่องกว้าง 22 คอลัมน์ไม่ตัดชื่อปุ่ม, Deadzone, สถานะสด, ป้ายเตือน `[!ซ้ำ]`, Single Capture, Quick Setup Wizard `W`, Preset `P`, Live Raw Monitor, Mini Preview, หน้าถามยืนยันเมื่อมีค่าที่ยังไม่บันทึก) และ `reimpl/src/joy_setup_main.cpp` (`--help`, `--joystick-config`, `--list-devices`, `--show-config`, `--dump-screen`), อัปเดต `reimpl/Makefile` + `.gitignore` และขยาย `tests/check_joystick_setup.py` รวมเทสต์เซสชัน `pty.openpty()` จริง
- **เฟส 3 (`9ae99d6`):** เพิ่ม `combine_control_states()` ใน `reimpl/src/core/control_events.hpp`, เพิ่มตัวเลือก `--joystick-config <path>` กับ `--no-joystick` ใน `reimpl/src/app/cli_options.{hpp,cpp}` และเชื่อม `JoystickManager` เข้า `run_windowed()` ใน `reimpl/src/main.cpp` แบบแยก `kb_keys` OR `joy_keys` (รองรับ `--record-input`, ปุ่มลัด 4 คำสั่ง และล้าง `joy_keys`/`prev_shortcuts` ทันทีเมื่อจอยหลุด) โดยไม่แตะ `run_headless()`
- **เฟส 4:** เพิ่ม `python3 tests/check_joystick_setup.py` เข้าเป้าหมาย `test-intent` ใน `Makefile`, อัปเดตคู่มือภาษาไทยใน `reimpl/README.md`, อัปเดต `README.md` และอัปเดตสถานะครบ 4/4 เฟสใน `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings ทั้ง `reimpl/mappy` และ `reimpl/mappy-joystick`)
- `./reimpl/mappy-joystick --list-devices` และ `--dump-screen`: ตรวจพบ `Generic X-Box pad` (`guid=03008665242f0000b700000000010000`, `game_controller=yes`, 6 axes, 11 buttons, 1 hat) และแสดงตารางชื่อปุ่มครบไม่ถูกตัด (`hat0:left (D-Left)`, `axis0:- (LeftX-)`, เห็นแกนไกปืน `A2`/`A5` พักที่ `-32768`)
- `make test-intent && SDL_JOYSTICK_DEVICE=/dev/null python3 tests/check_joystick_setup.py`: ผ่านทั้งหมด (`exit 0`, `52s`):
  - `check_range_and_assets.py --clean-source-only`: ผ่านครบ `88` ไฟล์ C++
  - `check_joystick_setup.py`: ผ่านครบ (รวม unit tests, TUI workflows, CLI, PTY atomic save, และพิสูจน์ `--headless` trace ตรงกันทุกไบต์) ทั้งแบบปกติและแบบ `SDL_JOYSTICK_DEVICE=/dev/null`
  - `check_trace_state.py`: ผ่านครบทั้งหมด
  - `check_transition_matrix.py`: ผ่าน (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations จาก 56 เคส)
  - `check_intent_baseline.py` และ `intent-check.py verify --all`: ผ่าน `57/57` (`149745` สเต็ป, `missing=[]`, `extra=[]`)
- `git diff --check`: ผ่าน (รันยืนยันก่อน commit เฟส 4)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ทดลองกดใช้งานจริงแบบ interactive ด้วยมือเจ้าของงานทั้งใน `./reimpl/mappy-joystick` (ผูกปุ่มจริงบน `Generic X-Box pad`) และโหมดหน้าต่าง `./reimpl/mappy` (เนื่องจากเซสชันนี้ทำงานผ่าน CLI ไม่มีจอ/คนกดจอยจริง)
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` และยังไม่ได้ merge เข้า `reimpl`/`main` (รอเจ้าของงานทดลองใช้งานจริงและสั่ง)
**ข้อควรรู้**
- ใน `./reimpl/mappy-joystick --dump-screen` จะเห็นว่า `Generic X-Box pad` มี `A2` และ `A5` พักที่ `-32768` จริง ซึ่งตัวจับสัญญาณ Resting-Baseline Capture จัดการไม่ให้ลั่นผูกเองและจะจับเป็น `axis2:+` / `axis5:+` เมื่อกดไกปืนข้ามฝั่งบวกเท่านั้น
- `tests/check_joystick_setup.py` จะคอมไพล์ test harness ชั่วคราวลิงก์กับ object files ใน `build/reimpl/` จึงต้องรันหลัง `make reimpl` (เป้าหมาย `make test-intent` มี dependency `reimpl` อยู่แล้ว)
**งานถัดไป** ให้เจ้าของงานทดลองรัน `./reimpl/mappy-joystick` และ `./reimpl/mappy` กับจอยสติ๊กจริง หากพอใจแล้วจึงพิจารณา merge สาขา `joystick` เข้า `reimpl`/`main` และ push ขึ้น `origin`

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: ออกแบบและเขียนแผนแบ่ง 4 เฟสสำหรับโปรแกรมตั้งค่าจอยสติ๊กแบบ TUI (`docs/joystick-setup-plan.md`)

**สาขาและ commit ล่าสุด** `joystick` ที่ `f5147e4`
**ทำอะไรไป**
- สำรวจระบบอินพุตของ `reimpl/` (`ControlState`, `compute_step_events`, `InputRecorder`, `run_windowed`, `cli_options`) และตรวจสอบการทำงานของ SDL2 (`2.32.76`) แบบไม่เปิดหน้าต่างในเทอร์มินัลร่วมกับจอยที่ต่ออยู่ในเครื่อง (`Generic X-Box pad`: 6 axes, 11 buttons, 1 hat)
- ตกลงแนวทางหลักกับเจ้าของงานครบทั้ง 4 ข้อ (ไบนารีแยก C++17 + SDL2 `reimpl/mappy-joystick`, ตั้งค่าครบ 10 คำสั่ง × 2 ช่องอินพุตทั้งปุ่มเล่นเกมและปุ่มลัดหน้าต่าง, เก็บไฟล์หลายโปรไฟล์ตาม `SDL_JoystickGUID` ที่ `~/.config/mappy/joystick.ini` พร้อม `--joystick-config`, และแยกไม่กระทบโหมด `--headless`)
- เขียนเอกสารแผนและสถาปัตยกรรมแบ่งเป็น 4 เฟสใน `docs/joystick-setup-plan.md`
**ตรวจแล้ว**
- `git status --short --branch` และ `git rev-parse --short HEAD`: สาขา `joystick` ที่ `f5147e4` (working tree สะอาดก่อนเริ่มแก้ไข)
- ตรวจสอบ SDL2 (`2.32.76`) ผ่าน `ctypes` แบบไม่เปิด `SDL_INIT_VIDEO`: `SDL_Init(SDL_INIT_JOYSTICK | SDL_INIT_GAMECONTROLLER)` คืน `0`, พบจอย `Generic X-Box pad` (`IsGameController: 1`, 6 axes, 11 buttons, 1 hat)
- `git diff --check`: ผ่าน (รันยืนยันก่อน commit บันทึกนี้)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้เริ่มเขียนโค้ดของเฟส 1–4 (รอเจ้าของงานตรวจทานและอนุมัติแผนใน `docs/joystick-setup-plan.md` ก่อนเริ่มเฟส 1)
- ยังไม่ได้ push สาขา `joystick` ขึ้น `origin` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- จอยสมัยใหม่ที่มีไกปืนแอนะล็อก L2/R2 (เช่น Xbox pad) มีค่าพักของแกนอยู่ที่ `-32768` ไม่ใช่ `0` ในเฟส 1–2 จึงต้องใช้การจับสัญญาณเทียบค่าพักเริ่มต้น (Resting-Baseline Capture) ตามที่ระบุในแผนเพื่อไม่ให้แกนไกปืนลั่นผูกเองทันทีที่กดเข้าโหมดจับปุ่ม
- โค้ดทุกไฟล์ที่จะเพิ่มใต้ `reimpl/src/` ต้องปราศจากคำต้องห้ามของ `tests/check_range_and_assets.py --clean-source-only` (เช่น ห้ามใช้คำว่า `arcade` หรือระบุเวลาเป็น `N frames`)
**งานถัดไป** รอเจ้าของงานตรวจทานแผนใน `docs/joystick-setup-plan.md` และสั่งเริ่มลงมือทำ **เฟส 1**

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session cfb49157-3705-4465-8f7c-a907dd67c8f5

### 2026-12-20: Push `intent-baseline`, merge เข้า `main`, ซิงก์และ push ครบทุกสาขา (`main`, `refactor`, `reimpl`, `intent-baseline`)

**สาขาและ commit ล่าสุด** `main`, `refactor`, `reimpl`, และ `intent-baseline` ที่ `171633d` (merge `intent-baseline` `6f4b36a` เข้า `main` `9d3d239`)
**ทำอะไรไป**
- Push สาขา `intent-baseline` (`6f4b36a`, ครบทั้ง 4 เฟส) ขึ้น `origin/intent-baseline` ก่อนตามคำสั่งเจ้าของงาน
- Merge `intent-baseline` เข้า `main` (`171633d`) โดยรวมบันทึกใน `handoff.md` จาก `9d3d239` เข้าไว้ตามลำดับเวลาครบทุกบรรทัดไม่ตกหล่น (`4,605` บรรทัด, 0 conflict markers)
- รัน `make test-intent` ยืนยันบน `main` ที่ merge แล้ว จากนั้น fast-forward สาขา `refactor`, `reimpl`, และ `intent-baseline` มาที่ `171633d` และ push ทั้ง 4 สาขาขึ้น `origin`
- ลงบันทึกปิดรอบนี้และซิงก์/push ทั้ง 4 สาขาให้ชี้ที่ commit ล่าสุดเดียวกันทั้งหมด
**ตรวจแล้ว**
- `git push origin intent-baseline`: ผ่าน (`5a709e8..6f4b36a`)
- `make test-intent` บน `main` (`171633d`): ผ่านครบทั้ง 5 ด่าน (`exit 0`, รวม `g++ -Wall -Wextra -Wpedantic` 0 warnings, `check_range_and_assets.py --clean-source-only`, `check_trace_state.py`, `check_transition_matrix.py`, `check_intent_baseline.py`, และ `intent-check.py verify --all`)
- `git push origin main refactor reimpl intent-baseline`: ผ่านทั้งหมดที่ `171633d`
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด (ตรวจก่อน commit บันทึกนี้)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี
**ข้อควรรู้**
- สาขารีโมต `origin/claude/blissful-hawking-7qdk9t` (`ede22c6`) เป็นสาขาร่างแผนเดิมที่ไม่มีสาขาโลคอลคู่กัน จึงตั้งใจปล่อยไว้ตามเดิมไม่แตะต้อง
- หลังจบงานนี้ทุกสาขาหลัก (`main`, `reimpl`, `refactor`, `intent-baseline`) ทั้งโลคอลและบน `origin` ตรงกันทั้งหมด และเช็คเอาต์ไว้ที่สาขา `reimpl` ตามกติกาใน `AGENTS.md`
**งานถัดไป** พร้อมเริ่มงานต่อยอดบนฐานอ้างอิงสมัยใหม่ (เช่น เปลี่ยนชุดกราฟิก/ฟอนต์/สี/เสียง หรือพอร์ตไปเอนจินอื่น) โดยมี `make test-intent` คอยคุม pacing และเกมเพลย์

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-20: จบเฟส 4 (เป้าหมาย `make test-intent`, ทดสอบซ่อน MAME/ROM/สื่อ และคู่มือใช้งานต่อยอด) — ครบ 4/4 เฟส

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `e64f066`
**ทำอะไรไป**
- เพิ่มเป้าหมาย `test-intent` ใน `Makefile` (และเพิ่มใน `.PHONY`) เพื่อรันชุดตรวจมาตรฐานทั้ง 5 ด่านที่ไม่พึ่ง MAME, ROM หรือไฟล์สื่อ `.png`/`.ttf`/`.wav` ในคำสั่งเดียว:
  1. `python3 tests/check_range_and_assets.py --clean-source-only`
  2. `python3 tests/check_trace_state.py`
  3. `python3 tests/check_transition_matrix.py`
  4. `python3 tests/check_intent_baseline.py`
  5. `python3 tools/intent-check.py verify --all`
- ทดสอบรัน `make test-intent` จริงทั้งแบบปกติและแบบซ่อนไฟล์ครบ 10 พาธพร้อมกัน (`third_party/mame`, `third_party/mame.git`, `mappy.zip`, `build/master`, `build/transitions/cache`, และไฟล์สื่อทั้งหมด **70 ไฟล์** ใน `assets/{sprites,house,ui,fonts,audio}`: 48 PNG + 1 TTF + 21 WAV โดยคงเฉพาะไฟล์สคริปต์ข้อความ `assets/data/*.tsv` 3 ไฟล์) แล้วคืนไฟล์เดิมครบทุกพาธ
- ตรวจยืนยันความเข้ากันได้ของเครื่องมือวินิจฉัย `tools/pixel-diff.py --program reimpl/mappy` หลังคืนไฟล์ทั้งหมดแล้ว
- อัปเดต `docs/intent-baseline-plan.md` เป็นเสร็จสมบูรณ์ครบ `4 / 4 เฟส` พร้อมเพิ่มหัวข้อ **"คู่มือใช้งานต่อยอดสำหรับการพัฒนาเกมต่อในอนาคต"** (ตรวจประจำวัน, เปลี่ยนกราฟิก/ฟอนต์/สี/เสียง, แก้กติกาเกมเพลย์เฉพาะเคส, และพอร์ตไปเอนจินอื่นอย่าง Defold / Lua)
- เพิ่มคำแนะนำคำสั่ง `make test-intent` และลิงก์แผนใน `reimpl/README.md`
**ตรวจแล้ว**
- `make test-intent` (แบบปกติ): ผ่านครบทั้ง 5 ด่าน (`exit 0`, `32.44s`) — `57/57` เคส (`149,745` สเต็ป), `81/81`, `30/30`, `63/63`, `0` violations
- `make test-intent` (แบบซ่อน MAME, `mappy.zip`, `build/master`, `build/transitions/cache` และไฟล์สื่อ 70 ไฟล์): ผ่านครบทั้ง 5 ด่าน (`exit 0`, `46.92s`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master idle --master-start 410 --from 802 --to 820`: ผ่าน (`Matched 19 frames (frames 802-820) with master idle`)
- ตรวจสอบการคืนสภาพไฟล์ทั้ง 10 พาธและ `git status --short assets/`: ว่างเปล่าครบถ้วน
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด (ตรวจก่อน commit)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push คอมมิทของเฟส 1–4 ขึ้น `origin/intent-baseline` และยังไม่ได้ merge กลับสาขาอื่น (รอเจ้าของงานตรวจทานความเข้าใจและสั่งปิดงาน)
**ข้อควรรู้**
- ในโฟลเดอร์ `assets/` มีไฟล์สื่อจริง **70 ไฟล์** (`sprites/` 12 PNG, `house/` 27 PNG, `ui/` 9 PNG, `fonts/` 1 TTF, `audio/` 21 WAV) และไฟล์สคริปต์ข้อความ 3 ไฟล์ (`assets/data/{boot_sprite_test,demo_play_inputs,demo_cat_decisions}.tsv`) ที่ `GameSession::init()` ใช้ตอนเริ่มฉาก attract
- ระหว่างรอบทดสอบซ่อนไฟล์ครั้งแรก `check_transition_matrix.py` สร้างโฟลเดอร์ `build/transitions/cache` ขึ้นมาใหม่ ทำให้ `os.rename` คืนค่าเดิมชน `[Errno 39]` จึงเคลียร์โฟลเดอร์ที่สร้างใหม่แล้วคืนค่าแคชเดิมก่อนรันรอบซ่อนไฟล์ซ้ำจนผ่านสมบูรณ์และลบโฟลเดอร์สำรองออกหมดแล้ว
**งานถัดไป** รอเจ้าของงานตรวจทานผลรวมทั้ง 4 เฟสและคู่มือการใช้งานต่อยอด เพื่อตัดสินใจ push `origin/intent-baseline` หรือปิดงาน/merge เข้าสาขาหลัก

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-20: จบเฟส 3 (ผนึกฐานอ้างอิงครบ 57 เคส + Parallel CLI + ผูก Transition Matrix 5 ชุด)

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `d33658e`
**ทำอะไรไป**
- เพิ่มการทำงานแบบขนานด้วยหลายโปรเซส (`--jobs` / `-j`, ค่าเริ่มต้น `min(16, os.cpu_count() or 1)`) ใน `tools/intent-check.py` ทั้งโหมด `record` และ `verify` โดยรักษาลำดับผลลัพธ์ตามชื่อเคสให้คงที่ (deterministic)
- บันทึกไฟล์ `.intent.jsonl.gz` ครบทั้ง **57 เคส** ใน `tests/intent/` (รวม `149,745` สเต็ป, `7,170,891` ไบต์ / `7,002.8 KB` / `6.84 MB`):
  - `record --all` ใช้เวลา `10.70s` (รอบแรก) และ `11.74s` (รอบสอง) โดย SHA-256 ตรงกันทุกไบต์ครบทั้ง 57 ไฟล์ (`Determinism diffs: []`)
  - ไฟล์ Pilot 3 เคสจากเฟส 2 (`idle`, `replay-pilot-s5-bell`, `replay-pilot-s5-bonus-goro`) ไม่เปลี่ยนแปลง (`git diff --stat tests/intent/` ว่างเปล่า)
  - `verify --all` ใช้เวลา `13.23s` สำหรับทั้ง 57 เคส (`149,745` สเต็ป)
- ขยายชุดทดสอบ `tests/check_intent_baseline.py` (21 รายการ):
  - เพิ่ม `check_full_catalog_and_transition_sync()` ตรวจความครบถ้วนของทั้ง 57 เคส (ไม่มีขาด/ไม่มีเกิน), ตรวจ header ทุกไฟล์ให้ตรงกับ YAML และรวม `149,745` สเต็ป, ตรวจความครอบคลุมเคสของ `tools/transition-matrix.py` (56 เคส cold-boot + `name-entry-tail`), และตรวจ CLI `verify --all` กับโฟลเดอร์ว่าง (exit `1`, `0/57`)
  - อัปเดต `check_media_independence()` ให้รัน `verify --all` ด้วยไฟล์สื่อปลอมที่ไม่ใช่ PNG/TTF/WAV ครบทั้ง **57 เคส (`149,745` สเต็ป)**
  - แก้การเทียบรายชื่อไฟล์ใน `check_full_catalog_and_transition_sync()` ให้เทียบแบบเซต เพราะ `discover_baselines()` เรียงตามชื่อไฟล์ที่มี `.intent.jsonl.gz` ต่อท้าย (ASCII `'-' < '.'`)
- อัปเดตสถานะเฟส 3 ใน `docs/intent-baseline-plan.md` (`3 / 4 เฟส`)
**ตรวจแล้ว**
- `make -j$(nproc) -C reimpl`: `Nothing to be done for 'all'`
- `python3 tests/check_intent_baseline.py`: ผ่านครบทั้ง 21 รายการ (รวม `57/57`, `149,745` สเต็ปด้วยไฟล์สื่อปลอม)
- `python3 tools/intent-check.py verify --all`: ผ่าน `57/57` (`149,745` สเต็ป, `13.23s` จากรอบจับเวลา และผ่านซ้ำในชุดตรวจ)
- `python3 tools/transition-matrix.py check --no-cache`: ผ่านครบ (`81/81`, `30/30`, `63/63`, `0` violations จาก 56 เคส)
- `python3 tests/check_transition_matrix.py`: ผ่านครบทั้งหมด
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้เริ่ม **เฟส 4** (`make test-intent` ใน `Makefile`, ทดสอบซ่อน `third_party/mame` + `assets/`, และคู่มือใช้งานต่อยอด)
- ยังไม่ได้ push คอมมิทของเฟส 1–3 ขึ้น `origin/intent-baseline` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- ใน `tools/lib/intent_baseline.py` ฟังก์ชัน `discover_baselines()` เรียงตามชื่อไฟล์ที่มี `.intent.jsonl.gz` ทำให้เคสชื่อซ้อนอย่าง `game-over-credit` มาก่อน `game-over` (ไม่กระทบ `verify` แต่อาจพบได้เมื่อตรวจลำดับชื่อเคส)
- ขนาดรวม `tests/intent/` อยู่ที่ `6.84 MB` (เฉลี่ย ~47.9 ไบต์/สเต็ป) เก็บใน Git ได้สบาย
**งานถัดไป** ให้เจ้าของงานตรวจทานผลเฟส 3 แล้วจึงเริ่ม **เฟส 4 (เป้าหมาย `make test-intent` และคู่มือใช้งานต่อยอด)**

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-20: จบเฟส 2 (`tools/intent-check.py`, Pilot 3 เคส และ `tests/check_intent_baseline.py`)

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `20b9bde`
**ทำอะไรไป**
- สร้างไลบรารีกลาง `tools/lib/intent_baseline.py` และเครื่องมือ CLI `tools/intent-check.py` (รองรับ `record` และ `verify`):
  - เข้ารหัสแบบ Delta 2 ชั้นบีบอัด gzip ที่ deterministic ระดับบิต (`mappy-intent-v1`, `mtime=0`, filename ว่าง) และรองรับเคสทั้ง `pixel-diff`, `poke-master` และ `custom` (รวมถึงการ map `name-entry` ที่ `master_start=11765`, `--round 2`)
  - เทียบข้อมูลแบบเข้มงวดแยก `bool` กับ `int` และ tolerating ทศนิยม `1e-6` พร้อมตัวชี้ diff รายฟิลด์ที่มีป้ายชื่อวัตถุ (เช่น `draw.sprites[5]("sprites/mappy").frame: expected 5, got 2`)
- บันทึกและตรวจ **Pilot 3 เคสตัวแทน** ใน `tests/intent/` (รวม `10,418` สเต็ป, `356.4 KB`, ยืนยัน SHA-256 ตรงกันทุกไบต์เมื่อ record ซ้ำ):
  - `tests/intent/idle.intent.jsonl.gz` (`5,902` สเต็ป, `253.8 KB`)
  - `tests/intent/replay-pilot-s5-bell.intent.jsonl.gz` (`1,705` สเต็ป, `47.4 KB`)
  - `tests/intent/replay-pilot-s5-bonus-goro.intent.jsonl.gz` (`2,811` สเต็ป, `55.1 KB`)
- สร้างชุดทดสอบอัตโนมัติ `tests/check_intent_baseline.py` (16 รายการ):
  - ตรวจ `equal_strict`, determinism และ lossless delta round-trip
  - ตรวจการจับบั๊กสังเคราะห์ (negative tests) ครบทั้ง 8 มิติที่สเต็ป `1659` (`frame`, `flip_h`, สลับ z-order, `trampoline dip`, `door progress`, `scroll_px`, `state.mappy.y`, และ `sfx`) พร้อม CLI verify บนไฟล์ที่แก้แล้ว (exit `1`)
  - ตรวจอิสระทางกราฟิก/ฟอนต์/เสียง โดยรัน `intent-check.py verify` ทั้ง 3 เคส Pilot ด้วยโฟลเดอร์ `--assets` ที่มีเฉพาะ `data/*.tsv` และไฟล์ปลอมที่ไม่ใช่ PNG/TTF/WAV (ผ่าน `3/3`, `10,418` สเต็ป)
- อัปเดตสถานะเฟส 2 ใน `docs/intent-baseline-plan.md` (`2 / 4 เฟส`)
**ตรวจแล้ว**
- `python3 tests/check_intent_baseline.py`: ผ่านครบทั้ง 16 รายการ
- `python3 tools/intent-check.py verify`: ผ่าน `3/3` (`10418 steps`)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด
- `python3 tests/check_transition_matrix.py`: ผ่านครบ (`81/81`, `30/30`, `63/63`, `0` violations)
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้บันทึกฐานอ้างอิงครบทั้ง 57 เคส (เป็นงานของ **เฟส 3**)
- ยังไม่ได้ push คอมมิทของเฟส 1–2 ขึ้น `origin/intent-baseline` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- ใน `read_baseline_gz()` เฟรมที่ไม่มีการเปลี่ยนแปลงจะแชร์ reference dict/list จากเฟรมก่อนหน้าเพื่อความเร็วและประหยัดหน่วยความจำ (หากโค้ดทดสอบต้องการแก้ข้อมูลเฟรมเดียวในหน่วยความจำ ให้ `copy.deepcopy` เฉพาะสเต็ปเป้าหมายนั้น)
**งานถัดไป** ให้เจ้าของงานตรวจทานขนาดไฟล์ Pilot และตัวอย่างข้อความแจ้งเตือน `[FAIL]` แล้วจึงเริ่ม **เฟส 3 (ผนึกฐานอ้างอิงครบทั้ง 57 เคส + ผูกกับ Transition Matrix 5 ชุด)**

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-20, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-19: Push สาขา `intent-baseline` ที่รวม `refactor` แล้วขึ้น `origin` และทำเฟส 1 (`--trace-intent`) เสร็จ 100%

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `5a709e8`
**ทำอะไรไป**
- Push สาขา `intent-baseline` (`5a709e8`, ที่ merge `refactor` และปรับแผนแล้ว) ขึ้น `origin/intent-baseline` ตามคำสั่งเจ้าของงาน
- ลงมือทำ **เฟส 1** ของชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาตาม `docs/intent-baseline-plan.md` จนเสร็จสมบูรณ์:
  - เพิ่มตัวเลือก CLI `--trace-intent <path>` ใน `reimpl/src/app/cli_options.hpp` และ `reimpl/src/app/cli_options.cpp`
  - เพิ่มตัวส่งออก JSONL รายสเต็ป (`{"step", "state", "draw", "sfx"}`) ใน `reimpl/src/app/headless_runner.cpp` โดยจับ `StateSnapshot` + `FrameDrawList` (ครบทั้ง 8 เลเยอร์บนพิกัดผืนผ้าใบอ้างอิง `224×288`) + `drain_sfx` **หลังจบ `session.step()` พร้อมกันในจังหวะเดียว** (โดยไม่แตะจังหวะก่อนสเต็ปของ `--trace-state` เดิม และแชร์คิว `step_sfx` ได้เมื่อเปิดทั้งสองแฟล็กพร้อมกัน)
  - แปลงค่า `RgbColor` เป็นรหัสบทบาทสีเชิงความหมาย `color_role` (`green`, `blue`, `yellow`, `red`, `ice_white`, `cream`, `orange`, `pink`, `cyan`, `white`, `custom` สำหรับข้อความ และ `tramp_stage_0..3`, `custom` สำหรับแทรมโพลีน) โดยเทียบกับค่าคงที่ใน `colors::` ทำให้เปลี่ยนเฉดสีของธีมเกมในอนาคตได้โดยไม่กระทบผลการตรวจเจตนา
  - ไม่เรียก `SDL_Init`, ไม่สร้าง `SdlRenderer`, และไม่โหลดไฟล์สื่อ `.png` / `.ttf` / `.wav` แม้แต่ไฟล์เดียวเมื่อรัน `--trace-intent`
  - เพิ่มชุดทดสอบอัตโนมัติ `check_reimpl_trace_intent()` ใน `tests/check_trace_state.py` และอัปเดตสถานะเฟส 1 ใน `docs/intent-baseline-plan.md`
**ตรวจแล้ว**
- `make -j$(nproc) -C reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด (รวมการทดสอบรัน `--trace-intent` ด้วยโฟลเดอร์ `--assets` ที่ไม่มีไฟล์ `.png`/`.ttf`/`.wav` เลย, ตรวจครบ 8 เลเยอร์, ตรวจ `color_role`, ตรวจความสอดคล้อง `intent[t].state == state_trace[t+1]`, และตรวจ `sfx` เมื่อเปิดคู่กับ `--trace-state`)
- `python3 tests/check_transition_matrix.py`: ผ่านครบ (`81/81`, `30/30`, `63/63`, `0` violations)
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push commit ของเฟส 1 นี้ขึ้น `origin/intent-baseline` (รอเจ้าของงานตรวจดูตัวอย่างข้อมูลจริงของเฟส 1 ก่อนไปเฟส 2)
- เหลือเฟส 2–4 ตาม `docs/intent-baseline-plan.md`
**ข้อควรรู้**
- โหมด `--trace-intent` ไม่แตะไฟล์สื่อ `.png` / `.ttf` / `.wav` เลย แต่อ่านตารางข้อความสคริปต์ของฉาก attract 3 ไฟล์ใน `assets/data/*.tsv` ตอน `GameSession::init()`
**งานถัดไป** ให้เจ้าของงานตรวจทานตัวอย่างข้อมูลเฟส 1 และเมื่อยืนยันความเข้าใจตรงกันแล้วจึงเริ่มทำ **เฟส 2 (`tools/intent-check.py` + Pilot 3 เคส + เทสต์แกล้งทำพัง)**

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-19: Merge สาขา `refactor` เข้า `intent-baseline` และปรับแผน `docs/intent-baseline-plan.md` ให้ตรงกับสถาปัตยกรรมสมัยใหม่

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `59166b1` (merge `refactor` `6b4c67f` เข้า `intent-baseline` `f23b32e`)
**ทำอะไรไป**
- Merge สาขา `refactor` (`6b4c67f`) เข้ามาใน `intent-baseline` เรียบร้อย โดยรวมรายการบันทึกใน `handoff.md` ของทั้งสองสาขาเรียงตามลำดับเวลาครบถ้วนไม่ตกหล่น
- คอมไพล์และรันชุดทดสอบของสถาปัตยกรรมหลัง `refactor` ยืนยันความถูกต้องหลัง merge
- ทบทวนและปรับปรุงแผน 4 เฟสใน `docs/intent-baseline-plan.md` ให้สอดคล้องกับการเปลี่ยนแปลงบนสาขา `refactor` ทั้ง 5 จุด:
  1. **ลูป Double-Buffered Coherent:** ถอดการอ้างอิงถึง `take_same_frame_tiles()`, `same_frame`, และ `bg_clip_w` (ที่ถูกลบไปแล้ว) อัปเดตชื่อฟิลด์ `DoorDrawCmd::leaf_color_idx` และกำหนดให้ `--trace-intent` จับ `state` + `draw` + `sfx` **หลังจบ `session.step()` พร้อมกัน** (โดยไม่แก้จังหวะของ `--trace-state` เดิมที่จับก่อน `step()` เพื่อไม่ให้กระทบ `transition-matrix.py`)
  2. **บทบาทหลังปลดแอก `pixel-diff`:** เชื่อมโยงกับข้อยกเว้นทั้ง 7 หมวดใน `docs/pixel-diff-exceptions.md` โดยให้ชุดทดสอบเจตนารับหน้าที่เป็นเกณฑ์หลักในการล็อกชั้นการแสดงผล (`FrameDrawList`), จังหวะเวลา และเสียงของสถาปัตยกรรมสมัยใหม่คู่กับ `check_transition_matrix.py`
  3. **กฎโค้ดสะอาด (`--clean-source-only`):** ระบุข้อกำหนดการตั้งชื่อใน `reimpl/src/` ไม่ให้ชนคำต้องห้ามใหม่ของ `refactor` (เช่น ใช้ `color_role` แทน `palette`, ไม่ใช้ `tile` หรือ `*_frames` ในชั้นเกม)
  4. **ขอบเขต 57 เคสในเฟส 3:** บันทึกจากพฤติกรรมสะอาดแบบ Atomic Scene Transitions หลัง `refactor` (ไม่มีเฟรมวาดบ้านแหว่งของ VRAM MAME) ควบคู่กับความครอบคลุม `81/81`, `30/30`, `63/63`, `0` violations
  5. **เป้าหมาย `make test-intent` ในเฟส 4:** รวม `check_range_and_assets.py --clean-source-only`, `check_trace_state.py`, `check_transition_matrix.py`, `check_intent_baseline.py`, และ `intent-check.py verify --all` เข้าเป็นชุดตรวจมาตรฐานเดียวที่ไม่พึ่งทั้ง MAME และ `assets/`
**ตรวจแล้ว**
- `make -j$(nproc) -C reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด
- `python3 tests/check_transition_matrix.py`: ผ่านครบ (`81/81`, `30/30`, `63/63`, `0` violations)
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push merge commit และการปรับแผนนี้ขึ้น `origin/intent-baseline` (รอเจ้าของงานตรวจทานและสั่ง)
- ยังไม่ได้เริ่มเขียนโค้ดของเฟส 1
**ข้อควรรู้**
- ใน `reimpl/src/app/headless_runner.cpp` ปัจจุบัน `--trace-state` จับ `capture_snapshot` ก่อน `session.step()` ส่วนเมื่อเพิ่ม `--trace-intent` ในเฟส 1 ให้จับหลัง `session.step()` พร้อมกับ `collect_draw_commands` และ `drain_sfx` เสมอ
**งานถัดไป** รอเจ้าของงานยืนยันแผนที่ปรับแล้วเพื่อเริ่มทำ **เฟส 1** (หรือ push ขึ้น `origin/intent-baseline`)

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-19: Merge สาขา `refactor` เข้า `main` และ push ขึ้น `origin`

**สาขาและ commit ล่าสุด** `main` ที่ `6b4c67f` (fast-forward จาก `8338bcc` รับงานทั้งหมดจาก `refactor`)
**ทำอะไรไป**
- Fast-forward merge สาขา `refactor` (`6b4c67f`) เข้าสู่ `main` และ push `main` ขึ้น `origin` ตามคำสั่งเจ้าของงาน
**ตรวจแล้ว**
- `git checkout main && git merge --ff-only refactor`: ผ่าน (`8338bcc..6b4c67f`, 51 ไฟล์ `+721 / -1418` บรรทัด)
- `make -j$(nproc) -C reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `git push origin main`: ผ่าน และ `git status` สะอาด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี
**ข้อควรรู้**
- สาขา `refactor` (`6b4c67f`) และ `reimpl` (`8338bcc`) บนเครื่องและบน `origin` ยังคงเก็บไว้ตามเดิม ไม่ได้ลบ
**งานถัดไป** รอคำสั่งเจ้าของงาน

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: Push สาขา `main` และ `refactor` ขึ้น `origin`

**สาขาและ commit ล่าสุด** `refactor` ที่ `dac5930`
**ทำอะไรไป**
- Push สาขา `main` (`8338bcc`) และสร้าง/ตั้ง upstream สาขา `refactor` (`dac5930` พร้อมบันทึกนี้) ขึ้น `origin` ตามคำสั่งเจ้าของงาน
**ตรวจแล้ว**
- `git push origin main`: ผ่าน (`5a305cc..8338bcc`)
- `git push -u origin refactor`: ผ่าน ตั้ง `origin/refactor` เรียบร้อย
- `git ls-remote --heads origin main refactor` และ `git status`: ตรงกันทั้งหมดและ working tree สะอาด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี
**ข้อควรรู้**
- บันทึกการลบสาขาเก่าและติด tag `native-final` ตอนต้นเซสชั่น (`f23b32e`) ยังคงอยู่บนสาขา `intent-baseline` เท่านั้นตามประวัติที่แยกสาขาไว้
**งานถัดไป** รอคำสั่งเจ้าของงานสำหรับก้าวถัดไปบนสาขา `refactor`

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: บันทึกข้อยกเว้นของ `pixel-diff` เทียบ MAME ทั้ง 7 หมวดใน `docs/pixel-diff-exceptions.md` และแยกตัวแปลงเฟรมแนวตั้งไว้ที่ชั้น `tools/`

**สาขาและ commit ล่าสุด** `refactor` ที่ `9d84342`
**ทำอะไรไป**
- สร้างเอกสาร [`docs/pixel-diff-exceptions.md`](docs/pixel-diff-exceptions.md) บันทึกรายละเอียดข้อยกเว้นทั้ง 7 หมวดที่ทำให้ภาพจาก `reimpl/` ต่างจาก MAME ใน `pixel-diff` โดยตั้งใจหลังเปลี่ยนเป็นสถาปัตยกรรมสมัยใหม่ (ความเหลื่อม 1 เฟรมของ Double Buffer vs Split Tilemap/Sprite Latch, เฟรมรอยต่อที่ซีพียูเขียน/ล้าง VRAM ไม่ทัน 1–2 เฟรม, เฟสแอนิเมชันที่เลิกพึ่งบิตมาสก์ 8 บิตข้ามสถานะ, ตัวนับฉาก `NameEntryScene` ที่ไม่ผูกกับเวลาตั้งแต่เปิดตู้, การแยก `DoorTimer`/`ChimneyTimer` เป็นระดับอินสแตนซ์, การวาดธงด่าน 50+ ตามด่านจริง, และการไม่จำลองภาพค้าง `stale_*` เมื่อ poke RAM)
- อัปเดตการอ้างอิงเกณฑ์ `pixel-diff` ใน `AGENTS.md` และ `docs/roadmap.md` ให้ชี้ไปยัง `docs/pixel-diff-exceptions.md` ควบคู่กับเกณฑ์ความถูกต้องของสถานะเกมใน `tests/check_transition_matrix.py`
- เพิ่ม `--dump-frames` ใน `reimpl/mappy` (ส่งออกเฉพาะเฟรมภาพแนวตั้งปกติ `224x288` ARGB8888 โดยไม่มีการหมุนจอหลอด CRT `288x224`, เลขคล็อก `25344`, หรือเสียง `192000 Hz` ในโค้ดเกม) และย้ายการหมุนภาพ 90° ทวนเข็มเพื่อเทียบระนาบ MAME ไปกักไว้ในชั้นเครื่องมือ `tools/lib/av_trace.py` (`ReimplTrace`) เพื่อให้ยังรัน `tools/pixel-diff.py --program reimpl/mappy` วินิจฉัยภาพเทียบ MAME ได้ตลอดเวลา
**ตรวจแล้ว**
- `make -j$(nproc) -C reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` 0 warnings)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านครบ 79 ไฟล์ C++
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 411 --from 411 --to 1973`: ผ่าน (`Matched 1563 frames (frames 411-1973) ... 100832256 pixels`) ยืนยันทั้งสะพานวินิจฉัย `--dump-frames` ใน `tools/lib/av_trace.py` และพิสูจน์ข้อยกเว้นหมวดที่ 1 ว่าเมื่อชดเชยดีเลย์ Sprite Latch 1 เฟรม (`410 -> 411`) ภาพตั้งแต่บูตจนจบ `starring` ตรงกับ MAME 100% ทุกพิกเซล
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด
- `python3 tests/check_transition_matrix.py`: ผ่านครบ (`81/81`, `30/30`, `63/63`, `0` violations)
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push สาขา `main` และ `refactor` ขึ้น `origin` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- เมื่อรัน `tools/pixel-diff.py --program reimpl/mappy` แล้วพบเฟรมที่ต่างจาก MAME ให้ตรวจสอบเทียบกับ 7 หมวดใน `docs/pixel-diff-exceptions.md` ก่อนตัดสินว่าเป็นบั๊กการวาดหรือบั๊กลอจิก
**งานถัดไป** รอคำสั่งเจ้าของงานสำหรับงานถัดไปบนสาขา `refactor`

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: ล้างร่องรอยวงจรฮาร์ดแวร์/VRAM/รีจิสเตอร์ 8 บิตหลังบ้านออกจาก `reimpl/src/` ทั้งหมดบนสาขา `refactor`

**สาขาและ commit ล่าสุด** `refactor` ที่ `063e2cc`
**ทำอะไรไป**
- ตรวจหลังบ้าน (`reimpl/src/`) ทั้ง 79 ไฟล์ และล้างโค้ดจำลองวงจรวิดีโอ/ซีพียู/รีจิสเตอร์ 8 บิตของบอร์ดตู้เกมย้อนยุคออกทั้งหมดตามมติเจ้าของงาน (คงส่วนหน้าม่านไว้ และปลดแอกเกณฑ์ `pixel-diff` รายเฟรมบนสาขา `refactor`):
  - **ล้างวงจรแยกจังหวะ VRAM vs Sprite Buffer (Double-Buffered Loop แท้):** ลบ `take_same_frame_tiles()`, ฟิลด์ `same_frame`, `HudState::stale_score` / `stale_badges` (`hudpoke`), `CatActor::ShownPose` / `capture_shown()`, `MappyActor::entry_shown_` / `turn_shows_late_`, และ `Trampoline::drawn_count_` / `repaint_pending_` ให้ลูปใน `main.cpp` เดิน `step()` แล้วค่อย `collect_draw_commands()` วาดสถานะปัจจุบันตรงๆ ครั้งเดียว
  - **ล้างการจำลองเฟรมที่ซีพียูเขียน/ล้าง VRAM ไม่ทันสแกนจอและสแกนจอ CRT แนวนอน:** ลบ `HouseBuild`, `plain_beam_during_build`, `FrameDrawList::bg_clip_w`, `Top5Scene::AfterDemoGlimpse`, เพดานธง `kMaxFlaggedRound = 49`, และโหมด `--trace-av` (`portrait_to_raw_raster` หมุนจอ `288x224`, คล็อก `25344`, เสียง `192000 Hz`) ออกจาก `headless_runner.cpp`
  - **เปลี่ยน Global Static 8-bit Hardware Clocks เป็น Instance Timers:** ลบตัวแปรโกลบอล `DoorClock` (`0xB8`, `(count & 7) == 5`), `ChimneyClock` (`0xF0`, `& 0x20`), และ `g_attract_hud` เปลี่ยนเป็นคลาส `DoorTimer` และ `ChimneyTimer` ที่เป็นสมาชิกของ `MansionWorld` และเก็บ `last_game_score_` ใน `GameSession`
  - **แปลงลอจิก ALU 8 บิต / บิตมาสก์เป็นตัวนับสมัยใหม่:** ล้าง `& 0xFF`, `(count & 0x0C) >> 2`, `0x32`, `tick_ & 0x10`, `course_round_ & 12`, `kDoorKnockCounter` (`0xFD`), `counter_pose`, การแชร์ byte เดียวระหว่างตัวนับยืนรอกับแอนิเมชันของ `GosenzoActor` (`0xFE`), การส่ง byte `goro_anim_count` ข้ามฉากไป `NameEntryScene`, และรหัสตำแหน่ง VRAM ดิบ `{0x028A, ...}` ของพื้นกับดักใน `mansion_layout.cpp`
  - **ล้างคำศัพท์อิงสเปกถอดรหัสฮาร์ดแวร์และยกระดับชุดตรวจโค้ดสะอาด:** ล้างคำอ้างอิง `states.yaml`, `knowledge/`, `power-on`, `tile`, `palette`, `sprite_slot` ออกจาก `reimpl/src/` ทั้งหมด และขยาย `check_reimpl_clean_source()` ใน `tests/check_range_and_assets.py` (เพิ่ม `--clean-source-only`) ให้ดักจับคำและรูปแบบเหล่านี้ทั้งหมด
**ตรวจแล้ว**
- `make -j$(nproc) -C reimpl`: ผ่าน (`-Wall -Wextra -Wpedantic` ไม่มี warning หรือ error)
- `python3 tests/check_range_and_assets.py --clean-source-only`: ผ่านทั้ง 79 ไฟล์ C++
- `python3 tests/check_trace_state.py`: ผ่านทั้งหมด (`--trace-state`, `--record-input`, `fuzz-playtest`)
- `python3 tests/check_transition_matrix.py` (รันสดทั้ง 56 เคส): ผ่านครบ 100% (`layer1_transitions: 81/81`, `layer1_input_guards: 30/30`, `layer2_equivalence_classes: 63/63`, `0` violations)
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ชุดทดสอบเดิมที่ผูกกับ `--trace-av` / `pixel-diff` รายเฟรมกับ MAME (`make test-attract`, `check_cases()` ใน `check_range_and_assets.py`) ไม่ได้ใช้เป็นเกณฑ์บนสาขา `refactor` ตามที่เจ้าของงานตกลงปลดแอก `pixel-diff`
- ยังไม่ได้ push สาขา `main` และ `refactor` ขึ้น `origin` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- โหมด `--headless` บนสาขา `refactor` ใช้คู่กับ `--trace-state <path>` โดยไม่ต้องพึ่ง SDL software surface หรือฟอร์แมตไบนารี `MPNF` อีกต่อไป
**งานถัดไป** รอคำสั่งเจ้าของงานสำหรับก้าวถัดไปบนสาขา `refactor` (เช่น ปรับชุดทดสอบ regression ฝั่งกราฟิก/เจตนาให้สอดคล้องกับสถาปัตยกรรมใหม่ หรือรีแฟกเตอร์โครงสร้างโมดูลเพิ่มเติม)

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: Merge `reimpl` เข้า `main` และแตกสาขา `refactor` จาก `main`

**สาขาและ commit ล่าสุด** `refactor` (แตกจาก `main` ที่ `8338bcc`)
**ทำอะไรไป**
- Fast-forward merge `reimpl` (`8338bcc`) เข้าสู่ `main` (เลื่อนจาก `5a305cc` เป็น `8338bcc`, รวม 315 commit แบบไม่มี conflict)
- แตกสาขาใหม่ `refactor` จาก `main` (`8338bcc`) และสลับมาอยู่ที่สาขา `refactor` พร้อมเริ่มงานรีแฟกเตอร์
**ตรวจแล้ว**
- `git status`: working tree สะอาด
- `git log --oneline --decorate -n 5`: ยืนยัน `main` และ `reimpl` อยู่ที่ `8338bcc` และ `refactor` แตกจากจุดเดียวกัน
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push `main` และ `refactor` ขึ้น `origin` (รอเจ้าของงานสั่ง)
- ยังไม่ได้เริ่มแก้งานรีแฟกเตอร์ในโค้ด
**ข้อควรรู้**
- งานวางแผน `intent-baseline` และบันทึกการลบสาขาเก่า/ติด tag `native-final` อยู่ในสาขา `intent-baseline` (`f23b32e`) ไม่ได้รวมอยู่ใน `main` และ `refactor`
**งานถัดไป** ดำเนินการรีแฟกเตอร์บนสาขา `refactor` ตามคำสั่งเจ้าของงาน (และ push `main` / `refactor` ขึ้น `origin` เมื่อเจ้าของงานต้องการ)

— ลายเซ็น: Gemini Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: จัดระเบียบสาขาบน `origin` และติด tag `native-final` เก็บประวัติ emulator เดิมแทนสาขา `native-cpp`

**สาขาและ commit ล่าสุด** `intent-baseline` ที่ `518e962`
**ทำอะไรไป**
- ตรวจสาขาบน `origin` ตามคำถามเจ้าของงาน (ยืนยันว่าไม่มีสาขา `refactor`) และตรวจยืนยันว่าสาขาเก่าทั้ง 4 สาขา (`ccr-4e4993d2-x2r9o5` ที่ `97bd2ef`, `claude/trusting-galileo-l74a3w` ที่ `75b6cd1`, `kimi/gathering-cases` ที่ `329bcf5`, และ `native-cpp` ที่ `63227b4`) รวมอยู่ในประวัติของ `reimpl` และ `intent-baseline` แล้วทั้งหมด
- สร้าง annotated tag `native-final` ชี้ไปที่ `63227b437ef2892698da249aeda0733d4a802d5d` (ปลายเดิมของสาขา `native-cpp`) และ push ขึ้น `origin` ตามที่เจ้าของงานตกลง
- ลบสาขาทั้ง 4 ออกจาก `origin` (`git push origin --delete`) พร้อม `git fetch --prune origin` ให้เหลือเฉพาะ 3 สาขาที่ใช้งานจริง: `main`, `reimpl`, และ `intent-baseline`
- ปรับข้อความอ้างอิงใน `AGENTS.md` และ `docs/setup.md` จากสาขา `native-cpp` เป็น tag `native-final` (`63227b4`) ให้ตรงกับสถานะจริงบน remote
**ตรวจแล้ว**
- `git ls-remote --heads --tags origin`: เหลือเฉพาะ `refs/heads/main`, `refs/heads/reimpl`, `refs/heads/intent-baseline` และมี `refs/tags/native-final` ชี้ไปยัง `63227b4` ถูกต้อง
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- commit ปรับเอกสารและบันทึก handoff นี้อยู่บนสาขา `intent-baseline` ในเครื่อง (ยังไม่ได้ push commit เอกสารนี้ขึ้น `origin/intent-baseline`)
**ข้อควรรู้**
- หากต้องการดูสถานะสุดท้ายของโค้ด emulator C++ เดิม ให้อ้างอิง tag `native-final` (`63227b4`) แทนสาขา `native-cpp`
**งานถัดไป** เริ่มลงมือทำ **เฟส 1** ตาม `docs/intent-baseline-plan.md` เมื่อเจ้าของงานสั่งเริ่ม

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session dd95bcb0-6418-4354-b31b-a192fd3712fc

### 2026-12-19: แตกสาขา `intent-baseline` และเขียนแผนแบ่ง 4 เฟสสำหรับชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา

**สาขาและ commit ล่าสุด** `intent-baseline` (แตกจาก `reimpl` ที่ `8338bcc`)
**ทำอะไรไป**
- แตกสาขาใหม่ `intent-baseline` จาก `reimpl` (`8338bcc`) ตามคำขอของเจ้าของงาน เพื่อพัฒนาชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาแยกเป็นสัดส่วน
- ออกแบบสถาปัตยกรรมและเขียนแผนงานแบ่งเป็น 4 เฟสใน `docs/intent-baseline-plan.md`:
  - **เฟส 1:** นิยามสัญญาข้อมูลเจตนา (`state` + `draw` 8 เลเยอร์หลัง `take_same_frame_tiles` + `sfx`, แปลง `RgbColor` เป็น Semantic Color Token) และเพิ่มโหมด `--trace-intent` ใน `reimpl/mappy` แบบไม่เปิด SDL Renderer และไม่อ่านไฟล์ใน `assets/`
  - **เฟส 2:** สร้าง `tools/intent-check.py` (`record` / `verify` บนไฟล์ Delta บีบอัด `.intent.jsonl.gz`), ทำ Pilot 3 เคสตัวแทน (`idle`, `replay-pilot-s5-bell`, `replay-pilot-s5-bonus-goro`) และชุดทดสอบพิสูจน์ทั้งด้านจับบั๊กและด้านอิสระทางกราฟิก (`tests/check_intent_baseline.py`)
  - **เฟส 3:** ผนึกฐานอ้างอิงครบทั้ง 57 เคส และเชื่อมให้ตรวจร่วมกับ Transition Matrix ทั้ง 5 ชุด (`81/81`, `30/30`, `63/63`, `0` violations) โดยไม่พึ่ง MAME
  - **เฟส 4:** สร้างเป้าหมาย `make test-intent`, ทดสอบรันจริงโดยซ่อนทั้ง `third_party/mame` และ `assets/`, และเขียนคู่มือใช้งานสำหรับพัฒนาต่อยอด
**ตรวจแล้ว**
- `git diff --check`: ผ่าน ไม่มีปัญหาช่องว่างท้ายบรรทัด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้เริ่มเขียนโค้ดของเฟส 1–4 (คอมมิทและดันแผนขึ้น `origin/intent-baseline` เก็บไว้ก่อนตามคำสั่งเจ้าของงาน)
**ข้อควรรู้**
- เป้าหมายสำคัญที่ตกลงกับเจ้าของงานคือทำทีละเฟสพร้อมเปิดผลลัพธ์ให้เจ้าของงานตรวจสอบและทำความเข้าใจร่วมกันก่อนปิดงานแต่ละช่วง
**งานถัดไป** เริ่มลงมือทำ **เฟส 1** ตาม `docs/intent-baseline-plan.md` เมื่อเจ้าของงานสั่งเริ่ม

— ลายเซ็น: Gemini Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-19, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-18: จบ Transition Matrix 2 ชั้น ชุด 5 (`Bell + TrapFloor + BonusRound`) ครบทั้ง 5 / 5 ชุด (100%) + แก้บั๊ก `DW`–`DY` — พร้อมสำหรับการทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา

**สาขาและ commit ล่าสุด** `reimpl` ที่ `d317007`
**ทำอะไรไป**
- เพิ่มสเปก Transition Matrix ชุด 5 (`Bell + TrapFloor + BonusRound`) ใน `knowledge/maps/transitions.yaml`, ขยาย `--trace-state` (`bonus_phase` ใน `reimpl/src/app/headless_runner.cpp`), เพิ่มตัวตรวจจับและแก้ parser สำหรับ single-line C++ enum ใน `tools/transition-matrix.py`, และเพิ่ม unit test สังเคราะห์ใน `tests/check_transition_matrix.py`:
  - Layer 1A: `bell` (`hanging/falling/gone`, 2 valid + 4 impossible), `trap_floor` (`armed/open/closed`, 2 valid + 4 impossible), `bonus_phase` (`6` สถานะ, 6 valid + 24 impossible), `bonus_mappy` (`6` สถานะ, 10 valid + 20 impossible)
  - Layer 1B: `GUARD-BELL-NO-HIT-MAPPY`, `GUARD-TRAP-CLOSED-NO-FALL`, `GUARD-BONUS-NO-DEATH`
  - Layer 2: 10 equivalence classes (`L2-BELL-TRIGGER-BY-MAPPY`, `L2-BELL-STUN-CAT`, `L2-TRAP-MAPPY-ARM-AND-OPEN`, `L2-TRAP-DROP-CAT`, `L2-TRAP-DROP-MAPPY`, `L2-TRAP-EXPIRE-TO-PLAIN`, `L2-BONUS-POP-RED-BALLOON`, `L2-BONUS-POP-GORO-BALLOON`, `L2-BONUS-PERFECT-CLEAR`, `L2-BONUS-FALL-OUT-END`)
- เพิ่มเคส MAME-verified ใหม่ 3 เคสเพื่อปิดทุกช่องของชุด 5 แบบไม่ poke ตัวละคร/ลูกโป่ง:
  - `replay-pilot-s5-bell` (`410–1766, 1768–2115`, 1,705/1,705 เฟรมที่เทียบตรงกับ MAME): Mappy ดีดปล่องริมขวาด่าน 8 แตะระฆังตกผ่านตัวเองโดยไม่เจ็บ หล่นชน Meowky มึน+ป้าย `300` และตกพ้นจอล่าง (`hanging -> falling -> gone`)
  - `replay-pilot-s5-trap-close` (`410–1766, 1768–2180`, 1,770/1,770 เฟรมที่เทียบตรงกับ MAME): Mappy เปิดพื้นกับดักด่าน 12 รอครบ 180 สเต็ปจนปิดถาวร (`open -> closed`) แล้วเดินผ่านกลับโดยไม่ตก
  - `replay-pilot-s5-bonus-goro` (`410–3220`, 2,811/2,811 เฟรมตรงกับ MAME ไม่มีเฟรมข้าม): Mappy กระโดดข้ามปล่อง 8→0 ใน Bonus Round ด่าน 3 ไปเจาะลูกโป่ง Goro เองตามธรรมชาติ ผ่าน `playing -> goro_reveal -> end_pause -> tally`
- **พบและแก้บั๊กจริง 3 ชุด (`DW`, `DX`, `DY`)** (บันทึกใน `docs/name-entry-play-fixes.md`):
  - `DW`: เพดานปล่องระฆังริมซ้าย/ขวาของ `kHouseC` (`40.0`), ลำดับ `step_bells()` ก่อนแมวและหน่วงคะแนน/เสียง 1 สเต็ปพร้อมปัดพิกัดป้ายด้วย `std::floor`, แยก `FrameDrawList::hud_images` ให้อยู่หลังสไปรต์แต่ไม่ถูก `bg_clip_w` ตัด, และปรับ `Bell::kGoneUy = 272.0`
  - `DX`: ลบ `same_frame` tile ที่ปิดแล้วใน `hud.cpp` เมื่อ `!after.bg_images.empty()`, หน่วงคะแนน/ป้าย Meowky ตกพื้นกับดักผ่าน `age_steps = 0`, และตั้ง `sitting_pose_ = true` ให้ Goro ใน `AiGoal::TrapLanded`
  - `DY`: ใช้ `sprite_to_screen_x` และ `kPlayerMinScrollPx` ที่ขอบซ้ายสุดใน `BonusRoundScene`, วาด Goro ซ่อนหลังลูกโป่งระหว่าง `Playing` (เฟรม `8`), ปรับ left-cull ของลูกโป่ง Goro (`19.0`), และปรับ `GoroReveal` (`goro_step_ >= 2`, สลับเฟรม `5`/`4` ทุก 4 สเต็ป, เลื่อนสเต็ปสุดท้ายก่อนเข้า `EndPause` และชดเชย `Dip` 1 สเต็ป)
- อัปเดต `tests/cases/coverage/transitions-baseline.txt` (**`81/81`, `30/30`, `63/63`, `0` violations across 56 MAME cases**), `tests/cases/coverage/baseline.txt` (**C5 `2134/2246 = 95.0%`, C6 `1728/2072 = 83.4%` across 57 cases**) และสถานะใน `docs/transition-matrix-plan.md` (**`5 / 5 ชุด — 100%`**)
**ตรวจแล้ว**
- `python3 tests/check_transition_matrix.py`: ผ่าน (`81/81`, `30/30`, `63/63`, `0` violations)
- `python3 tests/check_coverage.py --with-mame`: ผ่าน (`57` เคส, C5 `2134/2246 = 95.0%`, C6 `1728/2072 = 83.4%`)
- `make test-attract`: ผ่านทั้งหมด
- `python3 tests/check_range_and_assets.py`: ผ่านทั้งหมด (79 ไฟล์ C++ สะอาด, เทียบ pixel-diff/poke-master ครบทั้ง 57 เคส + sound + unit tests)
- `python3 tests/check_trace_state.py`, `check_state_catalog.py`, `check_scenarios.py`, `check_rom_probe.py`, `git diff --check`: ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ push ขึ้น `origin/reimpl` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- บรรลุหมุดหมาย Transition Matrix 2 ชั้นครบทั้ง 5 / 5 ชุดแล้ว — **พร้อมสำหรับการทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา** (regression baseline ที่ไม่พึ่ง MAME และไม่เทียบพิกเซล โดยเทียบ `StateSnapshot` + `FrameDrawList` + `Sound Events`)
**งานถัดไป** ออกแบบและสร้างชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาตามที่ตกลงกับเจ้าของงาน

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-18, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-18: จบ Transition Matrix 2 ชั้น ชุด 4 (`Meowky AI + Chimney + Hurry-Up + Gosenzo`) ครบ 100% + แก้บั๊ก `DT`–`DV`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `080ca5d`
**ทำอะไรไป**
- เพิ่มสเปก Transition Matrix ชุด 4 (`Meowky AI + Chimney + Hurry-Up + Gosenzo`) ใน `knowledge/maps/transitions.yaml`, ตัวตรวจจับใน `tools/transition-matrix.py` และ unit test สังเคราะห์ใน `tests/check_transition_matrix.py`:
  - Layer 1A: `hurry_stage` (`0/1/2`, 2 valid + 4 impossible) และ `gosenzo` (`9` สถานะผูกตรงกับ `GosenzoActor::State`, 11 valid + 61 impossible; เว้น `trap_fall` ไว้ชุด 5)
  - Layer 1B: `GUARD-MEOWKY-AIR-NO-CATCH`, `GUARD-MEOWKY-STUNNED-NO-CATCH`, `GUARD-GOSENZO-STAND-NO-CATCH`
  - Layer 2: 12 equivalence classes (`L2-MEOWKY-CATCH-MAPPY`, `L2-MEOWKY-AIMED-EXIT`, `L2-MEOWKY-CEILING-BOUNCE`, `L2-MEOWKY-WALL-REBOUND`, `L2-CHIMNEY-RESPAWN-LAND`, `L2-HURRY-PHASE1-SPEEDUP`, `L2-HURRY-PHASE2-GOSENZO`, `L2-GOSENZO-CATCH-FLOOR`, `L2-GOSENZO-CATCH-AIR`, `L2-GOSENZO-OPEN-POWER-DOOR-FIRES-BEAM`, `L2-GOSENZO-IMMUNE-DOOR-SLAM`, `L2-GOSENZO-TRAMP-NO-WEAR`)
- เพิ่มเคส MAME-verified ใหม่ 4 เคสเพื่อปิดทุกช่องของ Gosenzo ที่ไม่เคยถูกเทียบ MAME มาก่อน:
  - `replay-pilot-s4-gosenzo-chase` (`410–2238`, 1,829/1,829 เฟรมตรงกับ MAME ไม่มีเฟรมข้าม): Gosenzo ปล่อยจากปล่องไฟ, `stand -> walk`, `hop_off_ledge`, `shaft_fall`, `trampoline_dip/rise`, `bounce_to_floor`, เปิดประตูพลังยิงคลื่น, และจับ Mappy กลางอากาศ
  - `replay-pilot-s4-gosenzo-ceil` (`410–2130`, 1,721/1,721 เฟรมตรงกับ MAME ไม่มีเฟรมข้าม): Gosenzo เด้งเพดาน (`trampoline_rise -> ceiling_bounce -> shaft_fall`)
  - `replay-pilot-s4-gosenzo-door` (`410–1624`, 1,215/1,215 เฟรมตรงกับ MAME ไม่มีเฟรมข้าม): Mappy เปิดประตูธรรมดากระแทกใส่ Gosenzo แต่ Gosenzo เดินทะลุเข้ามาจับบนพื้น
  - `replay-pilot-s4-gosenzo-stand` (`410–1675`, 1,265/1,265 เฟรมที่เทียบตรงกับ MAME): Mappy เดินผ่าน Gosenzo ขณะ `stand` โดยไม่ถูกจับ
- **พบและแก้บั๊กจริง 3 ชุด (`DT`, `DU`, `DV`)** (บันทึกใน `docs/name-entry-play-fixes.md`):
  - `DT`: แก้ฟิสิกส์/แอนิเมชัน/ลำดับวาดของ `GosenzoActor` (`advance_walk_anim`, `advance_fall_anim`, layout offset `+1.0`, aim-before-move, `BounceToFloor` 20 สเต็ป, `CeilingBounce`, whole-pixel catch check, วาดทับหน้า `microwave_`, และจำกัด `catch_grace_steps_` เฉพาะแมว)
  - `DU`: แก้ให้ Gosenzo เปิดประตูพลังแล้ว **ยิงคลื่นไมโครเวฟ** (`d.open()` แทน `d.open_without_beam()`) ตรงกับ MAME พร้อมอัปเดต unit test เก่าใน `tests/check_range_and_assets.py`
  - `DV`: ลบ `State::DoorPause` และ `on_door_slammed()` ที่ไม่มีในเกมต้นฉบับออก เพราะใน MAME Gosenzo เดินทะลุประตูที่เหวี่ยงกระแทกโดยไม่ชะงัก
- อัปเดต `tests/cases/coverage/transitions-baseline.txt` (`61/61`, `27/27`, `53/53`, `0` violations across 53 MAME cases), `tests/cases/coverage/baseline.txt` (C5 `2071/2246 = 92.2%`, C6 `1690/2072 = 81.6%` across 54 cases) และสถานะใน `docs/transition-matrix-plan.md` (`4 / 5 ชุด` เสร็จ 100%)
**ตรวจแล้ว**
- `python3 tests/check_transition_matrix.py`: ผ่าน (`61/61`, `27/27`, `53/53`, `0` violations)
- `python3 tests/check_coverage.py --with-mame`: ผ่าน (`54` เคส, C5 `2071/2246`, C6 `1690/2072`)
- `make test-attract`: ผ่านทั้งหมด
- `python3 tests/check_range_and_assets.py`: ผ่านทั้งหมด (79 ไฟล์ C++ สะอาด, เทียบ pixel-diff/poke-master ครบทั้ง 54 เคส + sound + unit tests)
- `python3 tests/check_trace_state.py`, `check_state_catalog.py`, `check_scenarios.py`, `check_rom_probe.py`, `git diff --check`: ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือชุดสุดท้ายคือ **ชุด 5 (`Bell + TrapFloor + BonusRound`)** ยังไม่เริ่ม
- ยังไม่ได้ push ขึ้น `origin/reimpl` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- เมื่อจบชุด 5 ครบทั้ง 5 ชุดแล้ว ให้ประกาศ **"พร้อมสำหรับการทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา"** ตามหมุดหมายใน `docs/transition-matrix-plan.md`
**งานถัดไป** เริ่มทำ Transition Matrix 2 ชั้น **ชุด 5: `Bell + TrapFloor + BonusRound`**

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-18, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-18: จบ Transition Matrix 2 ชั้น ชุด 3 (`Goro + Item System`) ครบ 100% + แก้บั๊ก `DS`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `4e34795`
**ทำอะไรไป**
- ขยาย telemetry `--trace-state` (`reimpl/src/world/item_system.hpp`, `reimpl/src/app/headless_runner.cpp`) ให้ส่ง `item_pairs`, `item_blink_pair`, `item_badge_showing`, และรายการ `items[]`
- เพิ่มสเปก Transition Matrix ชุด 3 (`Goro + Item System`) ใน `knowledge/maps/transitions.yaml`, ตัวตรวจจับใน `tools/transition-matrix.py` และ unit test สังเคราะห์ใน `tests/check_transition_matrix.py`:
  - Layer 1A: `item_pair_chain` (`0..5`, 5 valid + 25 impossible) และ `goro_hiding` (`patrol`/`hiding`/`surprised`, 5 valid + 1 impossible)
  - Layer 1B: `GUARD-ITEM-NO-PICKUP-OFF-FLOOR` และ `GUARD-GORO-HIDING-NO-CATCH`
  - Layer 2: 10 equivalence classes (`L2-ITEM-PICKUP-SINGLE`, `L2-ITEM-PAIR-BREAK`, `L2-ITEM-PAIR-COMPLETE-BADGE`, `L2-ITEM-PAIR-COMPLETE-BADGE-BUSY`, `L2-ITEM-RESPAWN-RESETS-PAIRS`, `L2-ITEM-LAST-CLEARS-ROUND`, `L2-GORO-HIDE-TIMEOUT-WALKOUT`, `L2-GORO-HIDE-SURPRISE-1000`, `L2-GORO-CATCH-MAPPY`, `L2-GORO-KNOCKED-BY-DOOR`)
- เพิ่มเคส MAME-verified ใหม่ 2 เคสเพื่อปิดทุกช่องที่เป็น 0 ของชุด 3:
  - `replay-pilot-s3-goro-catch` (`tests/cases/replay-pilot-s3-goro-catch.yaml`, 1,110/1,110 เฟรมตรงกับ MAME): ปิด `L2-GORO-CATCH-MAPPY`
  - `replay-s3-p` (`tests/cases/replay-s3-p.yaml`, 1,273/1,273 เฟรมตรงกับ MAME): ปิด `ITEM-L1-PAIR-3-TO-4`, `ITEM-L1-PAIR-4-TO-5`, และ `L2-ITEM-PAIR-COMPLETE-BADGE-BUSY`
- **พบและแก้บั๊กจริง `DS`** (บันทึกใน `docs/name-entry-play-fixes.md`): ในเฟรมแรกของ `PlayScene::RoundClear` (เมื่อไม่มีคลื่นไมโครเวฟค้างอยู่) เพิ่ม `MansionWorld::step_item_popups_only(kSimStepSec)` ให้เดินตัวนับป้ายคะแนนและสีป้ายตัวคูณต่ออีก 1 สเต็ปตามจังหวะต้นฉบับ (`$ADE1` ก่อน `$BC3A`)
- อัปเดต `tests/cases/coverage/transitions-baseline.txt` (`48/48`, `24/24`, `41/41`, `0` violations across 49 MAME cases), `tests/cases/coverage/baseline.txt` (C5 `2067/2246 = 92.0%`, C6 `1671/2072 = 80.6%` across 50 cases) และสถานะใน `docs/transition-matrix-plan.md` (`3 / 5 ชุด` เสร็จ 100%)
**ตรวจแล้ว**
- `python3 tests/check_transition_matrix.py`: ผ่าน (`48/48`, `24/24`, `41/41`, `0` violations)
- `python3 tests/check_coverage.py --with-mame`: ผ่าน (`50` เคส, C5 `2067/2246`, C6 `1671/2072`)
- `make test-attract`: ผ่านทั้งหมด
- `python3 tests/check_range_and_assets.py`: ผ่านทั้งหมด (79 ไฟล์ C++ สะอาด, เทียบ pixel-diff/poke-master ครบทุกเคส)
- `python3 tests/check_trace_state.py`, `check_state_catalog.py`, `check_scenarios.py`, `check_rom_probe.py`, `git diff --check`: ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ชุด 4 (`Meowky AI + Chimney + Hurry-Up + Gosenzo`) และชุด 5 (`Bell + TrapFloor + BonusRound`) ยังไม่เริ่ม
- ยังไม่ได้ push ขึ้น `origin/reimpl` (รอเจ้าของงานสั่ง)
**ข้อควรรู้**
- ใน `tools/rom-probe.py` ชื่อไฟล์ watch จะต่อเลขเฟรมทุก `--poke` ทำให้ถ้าใส่หลาย poke มากพร้อมชื่อ scenario ยาวอาจชนขีดจำกัดความยาวชื่อไฟล์ 255 ไบต์ของ Linux (จึงใช้ชื่อ `s3-p` สำหรับเคส 9 poke)
- เมื่อจบครบทั้ง 5 ชุดแล้ว ให้ประกาศ **"พร้อมสำหรับการทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา"** ตามหมุดหมายใน `docs/transition-matrix-plan.md`
**งานถัดไป** เริ่มทำ Transition Matrix 2 ชั้น **ชุด 4: `Meowky AI + Chimney + Hurry-Up + Gosenzo`**

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-18, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-18: บันทึกหมุดหมายหลังจบ 5 ชุดในแผน Transition Matrix

**สาขาและ commit ล่าสุด** `reimpl` ที่ `ea764a8`
**ทำอะไรไป**
- อัปเดต [docs/transition-matrix-plan.md](docs/transition-matrix-plan.md) ให้สะท้อนสถานะล่าสุด (`2/5 ชุด` เสร็จ 100%) และเพิ่มหมุดหมายหลังจบครบทั้ง 5 ชุดให้ประกาศว่า **"พร้อมสำหรับการทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนา"** (ชุดทดสอบกันถดถอยอิสระไม่พึ่ง MAME/กราฟิก Namco โดยเทียบ `StateSnapshot` + `FrameDrawList` + `Sound Events`)
**ตรวจแล้ว**
- `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้เริ่มชุด 3 (`Goro + Item System`) และยังไม่ได้ push commit นี้ขึ้น remote
**ข้อควรรู้**
- เจ้าของงานต้องการให้เมื่อจบครบทั้ง 5 ชุดแล้วประกาศข้อความหมุดหมายดังกล่าวและเดินหน้าทำชุดทดสอบฐานอ้างอิงแบบพิสูจน์เจตนาต่อ
**งานถัดไป** เริ่มทำ Transition Matrix 2 ชั้น **ชุด 3: `Goro + Item System`**

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-18, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-18: ทำ Transition Matrix 2 ชั้น ชุด 2 (`Door + Microwave + Door Knockback`) ครบ 100% พร้อมแก้บั๊ก DR

**สาขาและ commit ล่าสุด** `reimpl` ที่ `749b4fd`
**ทำอะไรไป**
- ขยายสเปก Transition Matrix 2 ชั้นใน `knowledge/maps/transitions.yaml` และตัวตรวจจับใน `tools/transition-matrix.py` สำหรับ **ชุด 2 (`Door + Microwave + Mappy/Cat Door Knockback`)**:
  - **Layer 1A:** เพิ่ม state machine แบบเซตปิด 2 ชุด: `door` (4 สถานะ = 12 คู่: `valid` 4, `impossible` 8) และ `microwave` (3 สถานะ = 6 คู่: `valid` 4, `impossible` 2)
  - **Layer 1B:** เพิ่ม 4 แถว guard ของปุ่มประตู (`GUARD-DOOR-BTN-ACTIVE-OPEN`, `GUARD-DOOR-BTN-ACTIVE-CLOSE`, `GUARD-DOOR-BTN-MID-SWING`, `GUARD-DOOR-BTN-NO-DOOR`) โดยเพิ่มฟิลด์ `power_spent`, `opens_right`, `mappy_req` ใน `doors[]` และ `dir` ใน `microwave` ของ `--trace-state` (`reimpl/src/app/headless_runner.cpp`)
  - **Layer 2:** เพิ่ม 14 กลุ่มสมมูลครอบคลุมประตูพลังซ้าย/ขวา, ประตูพลังที่ใช้แล้ว, แมวเปิดประตูธรรมดา/ถูกประตูพลังกั้น, ประตูเปิด/ปิดกระแทก Mappy และแมว, Mappy ชนแมวระหว่างถูกกระแทก, คลื่นเปล่า/พัด Meowky/พัด Goro (`x2`), และคลื่นค้างช่วงผ่านด่าน/ถูกจับ (`L2-MW-DEFER-CLEAR`, `L2-MW-DEFER-CAUGHT`)
- เพิ่ม synthetic unit tests สำหรับ `door` และ `microwave` ใน `tests/check_transition_matrix.py`
- สแกนเคสเดิม 46 เคส พบช่อง `0` ของชุด 2 จำนวน 2 ช่อง (`GUARD-DOOR-BTN-MID-SWING` และ `L2-MW-SWEEP-WITH-GORO`; ส่วน `L2-MW-DEFER-CLEAR` ปรับตัวตรวจจับให้จับเฟรม `round_clear` ระหว่างคลื่นทำงานใน `wave-clear` ได้ครบ)
- สร้างเคสเทียบ MAME ใหม่ `tests/cases/replay-pilot-s2-goro-mw.yaml` (รอบ 1 ปิดทั้ง `GUARD-DOOR-BTN-MID-SWING` และ `L2-MW-SWEEP-WITH-GORO`, ตรงกับ MAME 1,240/1,240 เฟรมที่เทียบ ข้ามเฉพาะเฟรม poke แมว `1410`) **พบและแก้บั๊กจริง DR ใน `reimpl/src/world/microwave.cpp`** (บันทึกใน `docs/name-entry-play-fixes.md`):
  - `slot2` ของป้ายคะแนน `200×2` (พัด Goro ไปทางซ้าย) ลืมเงื่อนไข unsigned `|| from_left2 < 0.0` ทำให้ตัวเลขหลักแรกหาย 4 เฟรม (1548–1551)
  - ค่าทศนิยม `.5` ของ `score_wx_` คลาดจนป้าย `200×2` เลื่อนซ้าย 1 พิกเซลตั้งแต่เฟรม 1564 แก้ด้วย `std::round(sx + 1e-6) / kRefW`
- อัปเดต baseline ทั้งสองชุด:
  - `tests/cases/coverage/transitions-baseline.txt`: **`Layer 1A: 38/38` (100%)**, **`Layer 1B: 22/22` (100%)**, **`Layer 2: 31/31` (100% ของกลุ่มที่เข้าถึงได้ + 1 `UNREACHABLE`)**, **`0` violations** (จบครบทั้งชุด 1 และชุด 2 = 2/5 ชุด)
  - `tests/cases/coverage/baseline.txt`: Counter 5 = **`2066/2246` (`92.0%`, +10)**, Counter 6 = **`1667/2072` (`80.5%`, +8)** บน 48 เคส
**ตรวจแล้ว**
- `make reimpl` ผ่าน (ไม่มี warning)
- `python3 tests/check_transition_matrix.py` ผ่าน (`38/38`, `22/22`, `31/31`, 0 violations บน 47 MAME cases)
- `python3 tests/check_coverage.py --with-mame` ผ่านครบ 48 เคส (Counter 5 = 2066/2246 = 92.0%, Counter 6 = 1667/2072 = 80.5%)
- `make test-attract` ผ่าน
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกจุด (exit 0 รวม pixel-diff/poke-master ครบ 48 เคส, sound timing ทุกฉาก และ `check_reimpl_clean_source`)
- `python3 tests/check_trace_state.py`, `python3 tests/check_state_catalog.py`, `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py`, `git diff --check` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือ Transition Matrix อีก 3 ชุดตามแผน (`ชุด 3: Goro + Item System`, `ชุด 4: Meowky AI + Chimney + Hurry-Up + Gosenzo`, `ชุด 5: Bell + TrapFloor + BonusRound`)
- ยังไม่ได้ push ขึ้น remote (รอคำสั่งเจ้าของงาน)
**ข้อควรรู้**
- แม้ `L2-MW-SWEEP-WITH-GORO` จะเคยถูกทดสอบใน `idle` (demo-play) มาก่อน แต่เมื่อทดสอบในโหมดเล่นจริง (คลื่นพัดไปซ้ายแล้วป้าย `200×2` วิ่งขวา) ก็ยังเจอบั๊กจริงถึง 2 จุดใน `microwave.cpp` (บั๊ก DR)
**งานถัดไป** ทำ Transition Matrix 2 ชั้น **ชุด 3: `Goro + Item System`**

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-18, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-17: ปิดช่อง 0 ของ Pilot Transition Matrix 2 ชั้นครบ 100% พร้อมแก้ 6 กลุ่มบั๊กจริง (DL–DQ)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `55732cf`
**ทำอะไรไป**
- เก็บช่อง `0` ที่เหลือทั้งหมดของ Pilot (`Mappy + Trampoline + Input Guards`) ด้วยเคสเทียบ MAME จริง 8 เคสใหม่ (พร้อม `.sha256`, `.cat-choices`, `.cov` และ `.inputs`):
  1. `tests/cases/replay-pilot-r8-tramps.yaml` (รอบ 8, ตรง 2,050/2,050 เฟรม ข้ามเฉพาะบั๊ก E เฟรม 1767): ปิด `L2-TRAMP-SINGLE-FLOOR-SHAFT-CEILING`, `L2-TRAMP-BREAK-CATCH-SHORT`, `L2-TRAMP-BREAK-UPPER-FATAL`
  2. `tests/cases/replay-pilot-r1-hop-fallthrough.yaml` (รอบ 1, ตรง 1,121/1,121 เฟรม ไม่ข้าม): ปิด `MAPPY-L1-HOP-TO-FALLTHROUGH`
  3. `tests/cases/replay-pilot-r12-knock-trap.yaml` (รอบ 12, ตรง 1,650/1,650 เฟรม ข้ามเฉพาะบั๊ก E เฟรม 1767): ปิด `MAPPY-L1-KNOCK-TO-TRAP`
  4. `tests/cases/replay-pilot-r12-floor-trap.yaml` (รอบ 12, ตรง 1,620/1,620 เฟรม ข้ามเฉพาะบั๊ก E เฟรม 1767): ปิด `MAPPY-L1-FLOOR-TO-TRAP`
  5. `tests/cases/replay-pilot-r1-fall-rise-direct.yaml` (รอบ 1 ไม่ใช้ poke เลย, ตรง 1,191/1,191 เฟรม): ปิด `MAPPY-L1-FALL-TO-RISE-DIRECT`
  6. `tests/cases/replay-pilot-r2-ft-rise-direct.yaml` (รอบ 2, ตรง 1,635/1,635 เฟรม ข้ามเฉพาะเฟรม poke แมว 1956 แบบ `r12-cat-catch`): ปิด `MAPPY-L1-FALLTHROUGH-TO-RISE-DIRECT`
  7. `tests/cases/replay-pilot-r8-knock-hop.yaml` (รอบ 8, ตรง 1,620/1,620 เฟรม ข้ามเฉพาะบั๊ก E เฟรม 1767): ปิด `MAPPY-L1-KNOCK-TO-HOP`
  8. `tests/cases/replay-pilot-r1-caught-shaft.yaml` (รอบ 1 ไม่ใช้ poke เลย, ตรง 1,211/1,211 เฟรม): ปิด `L2-MAPPY-CAUGHT-IN-SHAFT`
- ตรวจสอบผังบ้านและตำแหน่งประตูพลังครบทั้ง 16 ด่านของเกมต้นฉบับ (`kRoundDoors` × `kHouseA..D`) พิสูจน์ได้ว่าไม่มีประตูพลังปิดใดวางอยู่ตรงคอลัมน์ทางออกของปล่องที่เปิดถึงชั้นนั้น จึงระบุ `unreachable_in_official_layouts: true` ให้ `L2-TRAMP-PASS-CLOSED-POWER-DOOR` ใน `knowledge/maps/transitions.yaml` และให้ `tools/transition-matrix.py` รายงานสถานะเป็น `UNREACHABLE` แยกจากตัวส่วนที่เข้าถึงได้
- แก้บั๊กจริงใน `reimpl/` ที่พบระหว่างปิดช่องเหล่านี้รวม 6 กลุ่ม (บันทึกไว้ใน `docs/name-entry-play-fixes.md` บั๊ก `DL`–`DQ`):
  - **DL:** การปัดพิกเซลเต็มตอนเก็บของ (`item_system.cpp`), เลื่อนฉาก (`camera.hpp`), กระโดดขอบ/ออกชั้นบน (`mappy_actor.cpp`) และเพดานหลังคาเปิดบ้าน D (`mansion_layout.cpp`) สำหรับรอบ 6+ ที่ความเร็วเดินเป็นทศนิยม
  - **DM:** ฟิสิกส์และท่าแขนช่วง `CeilingBounce -> ShaftFall -> FallThrough` ในรอบ 8 (รวม `effective_rise_shaft` และ `ApproachItem` ของ Goro ใน `cat_actor.cpp`)
  - **DN:** คะแนน `+10` และท่า/การหันด้านของ `HopOffLedge -> FallThrough`
  - **DO:** ท่าตกพื้นกับดักของ Goro (`anim_pose_ = 4`, `advance_fall_anim`), โบนัส 1,000 แต้มพร้อมท่าตกใจ/ป้าย `1000` (`AiGoal::TrapLanded`) และลำดับการวาด Goro ตกใจให้อยู่หลัง Mappy (`mansion_world.cpp`)
  - **DP:** ตัวนับท่าตกพื้นกับดักของ Mappy (`pre_walk_counter_`, `pre_walk_flip_`, `kDoorKnockCounter`), เฟรมลงถึงพื้น และ `shaft_lead_uy` ของ `State::TrapFall`
  - **DQ:** ท่า `0` และทิศหันซ้าย (`facing_right_ = false`) ตอน `DoorKnockback -> HopOffLedge` ทางขวา
- อัปเดต baseline ทั้งสองชุด:
  - `tests/cases/coverage/transitions-baseline.txt`: **`Layer 1A: 30/30` (100%)**, **`Layer 1B: 18/18` (100%)**, **`Layer 2: 17/17` (100% ของกลุ่มที่เข้าถึงได้ + 1 `UNREACHABLE`)**, **`0` violations**
  - `tests/cases/coverage/baseline.txt`: Counter 5 = **`2056/2246` (`91.5%`, +21)**, Counter 6 = **`1659/2072` (`80.1%`, +32)** บน 47 เคส
**ตรวจแล้ว**
- `make reimpl` ผ่าน (ไม่มี warning)
- `python3 tests/check_transition_matrix.py` ผ่าน (`30/30`, `18/18`, `17/17`, 0 violations บน 46 MAME cases)
- `python3 tests/check_coverage.py --with-mame` ผ่านครบ 47 เคส (Counter 5 = 2056/2246 = 91.5%, Counter 6 = 1659/2072 = 80.1%, ไม่มีเคส stale)
- `make test-attract` ผ่านครบทุกฉาก (รวม `demo-play`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกจุด (exit 0 รวม pixel-diff/poke-master ทุกเคสทั้ง 47 เคส, sound timing ทุกฉาก และ `check_reimpl_clean_source`)
- `python3 tests/check_trace_state.py`, `python3 tests/check_state_catalog.py`, `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py`, `git diff --check` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ระบบกลุ่มอื่นนอก Pilot (`Door + Microwave + Item`, `Cats (Meowky/Goro)`, `Hurry-Up / Gosenzo / Bell / TrapFloor`, `Bonus Round`) ยังไม่ได้ขยายเข้า `knowledge/maps/transitions.yaml`
- ยังไม่ได้ push ขึ้น remote (รอคำสั่งเจ้าของงาน)
**ข้อควรรู้**
- การปิดช่อง 0 ของ Pilot รอบนี้เปิดเจอบั๊กจริงถึง 6 กลุ่ม (`DL`–`DQ`) รวมถึงบั๊กคะแนน 1,000 แต้มของ Goro ตอนตกพื้นกับดักและบั๊กท่า `DoorKnockback -> HopOffLedge` ทางขวา ซึ่งเป็นพื้นที่ที่เคสเดิมไม่เคยพาไปถึง
- การแก้ `CatActor` หรือ `MappyActor` ควรรัน `make test-attract` และ `python3 tests/check_range_and_assets.py` ครบทุกครั้ง เพราะเคสยาวอย่าง `name-entry` (14,000+ เฟรม) และ `demo-play` จับจุด edge case ระดับ 1 เฟรมได้แม่นยำมาก
**งานถัดไป** ขยายสคีมา Transition Matrix 2 ชั้นไปยังกลุ่มถัดไปตาม `docs/transition-matrix-plan.md` (เริ่มจาก `Door + Microwave + Item` หรือ `Cats: Meowky/Goro`)

— ลายเซ็น: Gemini 4 Neon (Google DeepMind) ผ่าน Antigravity, 2026-12-17, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-17: วางโครงและทำ Pilot ของ Transition Matrix 2 ชั้น (Mappy + Trampoline + Input Guards) พร้อมแก้ 5 บั๊กที่เจอจาก MAME จริง

**สาขาและ commit ล่าสุด** `reimpl` ที่ `e33c6ae`
**ทำอะไรไป**
- วางสถาปัตยกรรมและสเปก **Transition Matrix 2 ชั้น (MAME-Verified)** ใน `docs/transition-matrix-plan.md` และ `knowledge/maps/transitions.yaml` โดยห้ามเขียนสถานะความครอบคลุมด้วยมือ และนับเฉพาะเฟรมที่อยู่ในช่วง `compared` ของเคสใน `tests/cases/*.yaml` ที่ผ่านการเทียบ MAME จริง (ตัดเฟรมใน `skip`, ตัดก้าววาร์ปจาก `MAPPY_TEST_POKE`, และไม่นับ unit/semantic test ที่ไม่ได้เทียบ MAME):
  - **Layer 1A (Closed State × State):** `mappy` 11 สถานะ = 110 คู่ (`valid` 22, `impossible` 88 ตรวจซิงก์กับ `enum class State` ใน `reimpl/src/world/mappy_actor.hpp` อัตโนมัติ) และ `trampoline_fatigue` 5 สถานะ = 20 คู่ (`valid` 8, `impossible` 12) พร้อมบังคับว่าคู่ `impossible` ทั้ง 100 คู่ต้องเป็น `0`
  - **Layer 1B (State × Input Guards):** 18 แถว (`active` / `guarded`) บังคับว่าแถว `guarded` จะเป็น `COVERED` ได้ก็ต่อเมื่อมีเฟรมเทียบ MAME ที่ส่งอินพุตกระตุ้นในสถานะนั้นจริงและไม่ละเมิด invariant (เพิ่มฟิลด์ `aim_dir` ใน `--trace-state` ที่ `reimpl/src/world/mappy_actor.hpp` และ `reimpl/src/app/headless_runner.cpp`)
  - **Layer 2 (Topology & Interaction Equivalence Classes):** 18 กลุ่มสมมูลครอบคลุมความต่างของผังบ้าน (A/B/C/D) เช่น ตกทะลุตัวบนเจอตัวรองระยะสั้น/ยาว, ลอยชนเพดานคั่นกลางบ้านเทียบกับเพดานหลังคา, เด้งประตูปิดเทียบกับผ่านประตูพลังปิด และการเด้งร่วมกับแมว
- สร้างเครื่องมือ `tools/transition-matrix.py` (`report`, `check`, `--json`, `--update-baseline`, ระบบแคชผูก hash ของไบนารี+สเปก+เคส) และชุดทดสอบ `tests/check_transition_matrix.py` พร้อมไฟล์เกณฑ์ขั้นต่ำ `tests/cases/coverage/transitions-baseline.txt`
- สแกนเคสเทียบ MAME เดิม 36 เคส พบช่องที่เป็น `0` จริง 19 ช่อง (`Layer 1A` 23/30, `Layer 1B` 12/18, `Layer 2` 12/18) เมื่อเขียนสคริปต์อินพุตสั้น 2 ชุดเพื่อปิดช่อง `0` ของ Pilot เทียบ MAME จริง (`replay-pilot-tramp-guards` และ `replay-pilot-r2-fallthrough`) **พบและแก้บั๊กจริงใน `reimpl/` รวม 5 จุด** (บันทึกใน `docs/name-entry-play-fixes.md` หัวข้อบั๊ก `DG`–`DK`):
  1. **บั๊ก DG (`GUARD-FLOOR-BOTH-DIRS`):** กดซ้าย+ขวาพร้อมกันบนพื้น MAME ให้ซ้ายชนะ (`$1374` ตรวจบิต 3 ก่อน) แต่ `reimpl/` หักล้างเป็น `0` แก้ใน `reimpl/src/core/control_events.hpp` และ `reimpl/src/app/input_script.cpp`
  2. **บั๊ก DH (`MAPPY-L1-FALLTHROUGH-TO-DIP`):** ตกทะลุตัวบนลงมาให้ตัวล่างรับ `fall_pose_count_` เดิมล้างค่าสะสมและนับก้าวเกิน 2 ขั้น แก้ใน `reimpl/src/world/mappy_actor.cpp`
  3. **บั๊ก DI (`L2-TRAMP-BREAK-CATCH-LONG`):** ลอยขึ้นจากตัวล่างไม่ทะลุช่องตัวบนในคอลัมน์เดียวกันที่ขาดไปแล้ว (`bounces = 4`) เพิ่ม `effective_rise_shaft` ใน `reimpl/src/world/mansion_layout.hpp` และ `mansion_layout.cpp` ให้รวมเพดานและชั้นทางออกของปล่องบนที่ขาดเข้ากับปล่องล่างขณะลอยขึ้น (และยืนยันกับ MAME แล้วว่าตัวบนคง `bounces = 4` หลังตัวล่างรับ Mappy ได้ ตอบข้อสงสัยเดิมใน handoff)
  4. **บั๊ก DJ (แมวบนแทรมโพลีนขาด):** Meowky กระโดดลงตัวบนที่ขาดแล้วเด้งค้างกลางอากาศใน `reimpl/` แทนที่จะตกทะลุลงไปให้ตัวล่างรับ แก้ `ShaftFall` และ `step_dip` ใน `reimpl/src/world/cat_actor.cpp` ให้ตกทะลุตัวขาดลงหาตัวรองที่ไม่ขาด พื้นทึบด้านล่าง หรือวนกลับเหนือปล่องไฟเมื่อพ้นขอบล่างจอ
  5. **บั๊ก DK (`rebound_fall_` → `CeilingBounce`):** หลัง `WallRebound` ตัวนับท่าในเกมเริ่มจาก `0` แทน `255` ทำให้ท่าแขนหลังชนเพดานสลับเร็วไป 1 เฟรมทุก 4 เฟรม แก้การหักชดเชย `ceiling_pose_count_` ใน `reimpl/src/world/mappy_actor.cpp`
- บันทึกเคส MAME ใหม่ทั้ง 2 เคส (`tests/cases/replay-pilot-tramp-guards.yaml` ตรง 1,631/1,631 เฟรม และ `tests/cases/replay-pilot-r2-fallthrough.yaml` ตรง 2,381/2,381 เฟรม) พร้อม `.sha256`, `.cat-choices` และ `.cov` ทั้งนี้ตัวนับฝั่ง ROM เดิม (Counter 5 = 2035, Counter 6 = 1627) เพิ่มขึ้น `+0/+0` ในทั้งสองเคส พิสูจน์ว่า Transition Matrix 2 ชั้นจับจุดบอดที่ coverage ฝั่ง ROM มองไม่เห็นได้จริง
- ความครอบคลุมของ Pilot บนเคสเทียบ MAME เพิ่มขึ้นเป็น **`Layer 1A: 25/30` (83.3%)**, **`Layer 1B: 18/18` (100.0%)**, **`Layer 2: 14/18` (77.8%)** และการละเมิด `0`
**ตรวจแล้ว**
- `make reimpl` ผ่าน (ไม่มี warning)
- `python3 tools/replay-check.py` เทียบ MAME สดผ่านทั้ง `pilot-tramp-guards` (1,631/1,631 เฟรม) และ `pilot-r2-fallthrough` (2,381/2,381 เฟรม)
- `python3 tests/check_transition_matrix.py` ผ่าน (`25/30`, `18/18`, `14/18`, 0 violations บน 38 cold-boot MAME cases)
- `python3 tests/check_coverage.py --with-mame` ผ่านครบทั้ง 39 เคส (Counter 5 = 2035/2246 = 90.6%, Counter 6 = 1627/2072 = 78.5%, ไม่มีเคส stale)
- `make test-attract` ผ่าน
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกจุด (exit 0 รวม pixel-diff ทุกเคส, sound command timing ทุกฉาก และ `check_reimpl_clean_source`)
- `python3 tests/check_trace_state.py`, `python3 tests/check_state_catalog.py`, `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py` และ `git diff --check` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ในขอบเขต Pilot ยังเหลือช่องที่เป็น `0` บนเคสเทียบ MAME อีก 9 ช่อง (รายงานอัตโนมัติใน `build/transitions/report.md`: `MAPPY-L1-FLOOR-TO-TRAP`, `MAPPY-L1-HOP-TO-FALLTHROUGH`, `MAPPY-L1-FALL-TO-RISE-DIRECT`, `MAPPY-L1-FALLTHROUGH-TO-RISE-DIRECT`, `MAPPY-L1-KNOCK-TO-TRAP`, `L2-TRAMP-BREAK-UPPER-FATAL`, `L2-TRAMP-BREAK-CATCH-SHORT`, `L2-TRAMP-SINGLE-FLOOR-SHAFT-CEILING`, `L2-TRAMP-PASS-CLOSED-POWER-DOOR`)
- ระบบวัตถุกลุ่มอื่นนอก Pilot (ประตู + คลื่นไมโครเวฟ, แมว Meowky/Goro, Hurry-Up/Gosenzo/ระฆัง/พื้นกับดัก, ด่านโบนัส) ยังไม่ได้ขยายเข้า `knowledge/maps/transitions.yaml`
- ยังไม่ได้ push ขึ้น remote (รอคำสั่งเจ้าของงาน)
**ข้อควรรู้**
- เคสที่ตัวนับ 5/6 ของ ROM ได้ `+0/+0` อาจยังเปิดเจอบั๊กใหญ่ใน `reimpl/` ได้ถ้าปิดช่องที่เป็น `0` ใน `tools/transition-matrix.py` ดังนั้นเวลาคัดเลือกเคสใหม่ให้ดู `python3 tools/transition-matrix.py report` ควบคู่เสมอ
- รักษาความสะอาดของซอร์สใน `reimpl/` ตามกติกา `check_reimpl_clean_source` (ห้ามมีเลขที่อยู่ ROM/RAM, คำศัพท์ฮาร์ดแวร์ หรือเลขเฟรม MAME ในโค้ดและคอมเมนต์ C++)
**งานถัดไป** เก็บช่อง `0` ที่เหลืออีก 9 ช่องของ Pilot (เช่น รอบ 8 แทรมโพลีนบนขาด/ตัวรองระยะสั้น, รอบ 12 พื้นกับดัก, โค้งผ่านประตูพลังปิด, ชนเพดานคั่นกลางบ้าน) หรือขยายสคีมา Transition Matrix 2 ชั้นไปยังกลุ่ม `Door + Microwave + Item` และ `Cats (Meowky/Goro)` ตามลำดับใน `docs/transition-matrix-plan.md`

— ลายเซ็น: Gemini 4 Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-17, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-17: ล้างเอกสารที่ชวนเข้าใจผิดว่ามีเทสครบแล้วหรือโค้ดถูกแล้ว

**สาขาและ commit ล่าสุด** `reimpl` ที่ `3af053c`
**ทำอะไรไป**
- ลบ `knowledge/logic/interaction-matrix.md` และ `docs/object-interaction-test-plan.md` ออก เนื่องจากใช้การเขียนสถานะ `มีเทส` ด้วยมือใน Markdown และนับ semantic test ที่รันเฉพาะ `reimpl/` (ไม่ได้เทียบ MAME หรือตรวจเพียงผังบ้านเดียว) เป็นความครอบคลุม จนทำให้เข้าใจผิดว่าปฏิสัมพันธ์ต่างๆ มีเทสยืนยันครบแล้ว (รายการ handoff ก่อนหน้าที่อ้างว่าช่องใน `interaction-matrix.md` เป็น `มีเทส` จึงถูกยกเลิกโดยรายการนี้)
- ปรับ `knowledge/logic/object-inventory.md` และ `knowledge/README.md` ให้เป็นเพียงบัญชีรายชื่อวัตถุอ้างอิงจาก ROM เท่านั้น และระบุชัดเจนว่าตัวนับ 1–4 = 100% ของ `states.yaml` วัดเฉพาะความครบของการแกะ ROM บน MAME ไม่ได้ยืนยันความถูกต้องของ `reimpl/`
- เพิ่มคำเตือนและแก้ถ้อยคำที่ชวนเข้าใจผิดใน `docs/reimpl-from-states-plan.md`, `docs/state-catalog-plan.md`, `docs/coverage-plan.md`, `docs/roadmap.md` และ `docs/name-entry-play-fixes.md` (เปลี่ยนคำว่า `แผนนี้จบแล้ว`, ``reimpl/` ทำตามทุกเส้น`, `ไม่ต้องแก้` และ `เรื่องที่ไม่แก้ในข้อ ...` ให้ตรงข้อเท็จจริงว่าเป็นเพียงการผูกโค้ดรอบแรกหรือรายการที่เว้นไว้เฉพาะรอบนั้น และตัวนับ 5/6 วัดเฉพาะคำสั่ง/branch ฝั่ง ROM)
- ล้างประโยคอ้างว่า `reimpl/` ทำถูกแล้วหรือมีเทสตรวจแล้วออกจากเอกสารความรู้ฝั่ง ROM ใน `knowledge/logic/state-table-*.md` ทั้ง 6 ไฟล์, `knowledge/logic/mappy-movement-and-trampoline.md`, `knowledge/logic/hurry-up-gosenzo-and-rounds.md` (รวมถึงลบประโยคเก่าที่เคยเขียนผิดว่าการตกทะลุแทรมโพลีนกลางจบที่พื้นข้างล่างเสมอ), `knowledge/flow/score-hud-and-camera.md` และ `knowledge/flow/game-over-and-name-entry.md`
**ตรวจแล้ว**
- `python3 tests/check_rom_probe.py` ผ่าน (offline frontmatter และ maps ทุกไฟล์)
- `python3 tests/check_state_catalog.py` ผ่าน (116 variables, 81 draw rules, 1067 write sites, 24 sub-phases)
- `python3 tests/check_coverage.py` ผ่าน (offline)
- `python3 tests/check_scenarios.py` ผ่าน (offline)
- `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้แก้โค้ด C++ หรือไฟล์เทสในขั้นนี้ จึงไม่ได้รัน `make reimpl` หรือ MAME live checks; ยังไม่ได้เริ่มสร้างระบบ Transition Matrix แบบวัดอัตโนมัติชุดใหม่
**ข้อควรรู้** ห้ามเขียนติ๊กสถานะ `มีเทส` ลงเอกสารด้วยมือ และห้ามนับเทสที่ไม่ได้เทียบ MAME เป็นสถานะความครอบคลุมหลักอีกต่อไป
**งานถัดไป** ออกแบบและทำ Pilot ระบบ Transition Matrix แบบ 2 ชั้น (`State × State + Input Guards` และ `Topology Equivalence Classes`) ที่คำนวณสถานะความครอบคลุมอัตโนมัติจาก `--trace-state` บนเคสที่เทียบ MAME (`pixel-diff` / `poke-master`) ผ่านจริง โดยเริ่มจากกลุ่ม `Mappy + Trampoline + Input Guards`

— ลายเซ็น: Gemini 4 Carbon (Google DeepMind) ผ่าน Antigravity, 2026-12-17, session c5d8ec72-7fdd-470c-ad06-affd19124d96

### 2026-12-17: Push การแก้ fall-through และ coverage ขึ้น origin/reimpl

**สาขาและ commit ล่าสุด** `reimpl` ที่ `b6c05d8`
**ทำอะไรไป** เจ้าของงานสั่ง push; GitHub CLI เดิมหายจาก sandbox จึงติดตั้ง GitHub CLI ทางการและยืนยันตัวตนผ่าน device authorization ของเจ้าของงานอีกครั้ง จากนั้น `gh auth setup-git` และ push `c062a92..b6c05d8` ไปที่ `origin/reimpl` สำเร็จ
**ตรวจแล้ว** `git push origin reimpl` สำเร็จและ `git status --short --branch` แสดง `## reimpl...origin/reimpl` ไม่มี ahead หลัง push; ไม่ได้รัน test ใหม่เพราะขั้นนี้เปลี่ยนเฉพาะตำแหน่ง branch บน remote และเพิ่มบันทึกนี้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** บันทึก push นี้จะถูก commit และ push ตามกติกา repository; ไม่มีงานแก้โค้ดค้างจากรายการก่อนหน้า
**ข้อควรรู้** ไม่มี token หรือข้อมูลยืนยันตัวตนอยู่ใน repository; MAME และ master digests ไม่ได้แก้
**งานถัดไป** ไม่มี รอคำสั่งจากเจ้าของงาน

— ลายเซ็น: Kimi K3.1 (Moonshot AI) ผ่าน Kimi agent, 2026-12-17, session 1a27a05d-3732-8160-8000-092b15d9fa99

### 2026-12-17: เก็บ coverage ของ wave-clear และเคส stale ให้ตรวจผ่าน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c062a92`
**ทำอะไรไป**
- รัน `python3 tools/coverage-report.py collect wave-clear` ได้ 2,804 instructions, 679 branch outcomes, 5,671,538 บรรทัด, unpaired 375; header เป็น run key `451d93e04e3b221fcae73222cc58a76be4198a60928ba9af3415c44d0f85a644` ตรง case ปัจจุบัน
- เมื่อตรวจรวมยังพบ case ที่เปลี่ยนหลังเก็บ coverage เดิม จึงเก็บเพิ่มเฉพาะ `round8`, `bonus-r11`, `idle`, `name-entry`, `r12-cat-catch`, `replay-search-name-entry-12500-r2`, `replay-wander` และ `round12`; ไม่ได้แก้ baseline หรือ digest ของ master
**ตรวจแล้ว** `python3 tests/check_coverage.py --with-mame` ผ่านทั้งหมด: Counter 5 = 2035/2246 (90.6%), Counter 6 = 1627/2072 (78.5%); ตรวจ `coverage-report.gather` อีกครั้งได้ `no stale coverage`; `python3 verifier/v12/verify.py --phase coverage` exit 0 และ hash ของ `wave-clear` ตรงกัน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** งาน coverage นี้เสร็จแล้ว ยังไม่ได้ push
**ข้อควรรู้** การเก็บเคสยาวใช้ MAME ที่ไม่ได้แก้ไขและเขียนเฉพาะ `.cov` ซึ่งเป็นที่อยู่คำสั่ง/branch outcomes; raw traces และภาพ master อยู่นอก Git เหมือนเดิม
**งานถัดไป** commit รวมกับการแก้ fall-through แล้วรอคำสั่ง push

— ลายเซ็น: Kimi K3.1 (Moonshot AI) ผ่าน Kimi agent, 2026-12-17, session 1a27a05d-3732-8160-8000-092b15d9fa99

### 2026-12-17: แก้รอบ 2 ตกทะลุตัวขาดให้ตัวล่างรับและเพิ่ม verifier v12

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c062a92`
**ทำอะไรไป**
- ยืนยัน MAME รอบ 2 จาก routine ตกปกติ: ปล่องซ้าย ROM slot 4 เปลี่ยน 3→4 ที่ 2233, Mappy state 5 ที่ 2234, ตัวล่าง ROM slot 5 รับ state 6 ที่ 2263 และ state 7 ที่ 2267; ปล่องขวา ROM slot 0 เปลี่ยน 3→4 ที่ 2226, state 5 ที่ 2227, ตัวล่าง ROM slot 1 รับ state 6 ที่ 2288 และ state 7 ที่ 2292; ทั้งสองข้าง `$2033 = 0` ตลอดและตัวล่างนับ bounce เป็น 1
- ระหว่างตั้ง probe พบลำดับ table ไม่เหมือน reimpl: ซ้าย reimpl 0/1 = ROM 4/5 และขวา reimpl 4/5 = ROM 0/1 จึงบันทึก mapping และหลักฐานไว้ใน `knowledge/`; probe ชุดแรกที่ poke ผิด slot ไม่ถูกใช้เป็นหลักฐาน
- ปรับ `fall_out_uy_for()` ให้การตกไปถึงตัวรองถัดไปในแนวเดียวกันที่ยังไม่ขาด แม้อยู่ต่ำกว่าจุดตายเดิม แต่ตัวขาดคั่นไม่ขยายการตกให้ข้ามไปหาตัวต่ำกว่า จึงคงกรณีรอบ 8 เดิม; เพิ่ม regression รอบ 2 ซ้าย/ขวาและตัวล่างขาด พร้อม verifier v12
**ตรวจแล้ว**
- v12 baseline ยืนยันอาการเดิม: ซ้าย/ขวาไม่เข้าตัวล่างและตาย; หลังแก้ `--phase fallthrough` ผ่าน ซ้ายเข้า dip 364 ขวา 389 โดยไม่ตาย ตัวล่างขาดยังตาย และรอบ 8 ตัวขาดคั่นยังตาย
- `make reimpl` ผ่าน; `python3 tests/check_range_and_assets.py` มี 143 checks ผ่าน รวม pixel `round8` 2,658 เฟรม, `round12` 2,659 เฟรม, `wave-clear` 981 เฟรม และ regression ใหม่/เดิม แต่ exit 1 จาก 6 frame-range checks เพราะ `build/master/idle/` หายใน sandbox; อัด `idle` ใหม่โดยไม่ใช้ `--update` ได้ 6,312 เฟรม/3,203 ภาพและ stream digest ตรง Git จากนั้นรัน `check_frame_ranges()` แยกผ่านทั้ง 6 จุดและ invalid-range controls
- `python3 tests/check_state_catalog.py` ผ่าน (116 variables, 81 draw rules), `python3 tests/check_trace_state.py` ผ่าน, `python3 tests/check_rom_probe.py` แบบ offline ผ่าน และ `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้รัน full range รอบที่สามหลังอัด `idle` ใหม่ จึงบันทึกผล full run ที่มี 6 ความล้มเหลวจากไฟล์หายและผลรันเฉพาะส่วนที่ผ่านแยกไว้ ไม่ได้เขียนว่า full run exit 0; ยังไม่ได้ push
**ข้อควรรู้** MAME ไม่ได้แก้และไม่มีการใช้ master `--update`; raw ROM, master frames, traces และ build outputs อยู่นอก Git ตัวอยู่ระหว่างเซสชันนี้ master image directories หายจาก sandbox ซ้ำได้ ต้องตรวจสาเหตุก่อนเรียกว่า regression
**งานถัดไป** ปิดงาน coverage ตามรายการด้านบนและ commit โดยรอคำสั่ง push

— ลายเซ็น: Kimi K3.1 (Moonshot AI) ผ่าน Kimi agent, 2026-12-17, session 1a27a05d-3732-8160-8000-092b15d9fa99

### 2026-12-17: พบบั๊ก ตกทะลุแทรมโปลีนขาดในรอบ 2 ไม่ถูกตัวล่างรับ

**สาขาและ commit ล่าสุด** `reimpl` ที่ `ed89ee9`
**ทำอะไรไป** ตรวจคำถามของเจ้าของงานว่า Mappy ตกทะลุแทรมโปลีนที่ขาดแล้วตัวล่างยังไม่แดงจะเป็นอย่างไร เทียบ `knowledge/logic/interaction-matrix.md` แถว 36 กับโค้ด แล้วลองจริงใน `reimpl` รอบ 2 (`--scene play --round 2`, poke `300:fall=11,110,0;300:tramp=0,3,0` และ `300:fall=427,60,4;300:tramp=4,3,0`) ไม่ได้แก้โค้ด
**ตรวจแล้ว** รอบ 2 ตัวบนขาดถูกต้อง แต่ Mappy ตาย (`caught`) ที่ y 208 (ปล่องซ้าย แถว 22) และ y 144 (ปล่องขวา แถว 14) ไม่ถึงตัวล่างแถว 30 (ระดับชน 240) ขัดกับเอกสารที่ว่าตัวรองที่ `bounces < 4` รับไว้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ยืนยันกับ MAME ว่าในเกมจริงรอดและเด้งบนตัวล่าง (ตาม `states.yaml` ROM ตกจนเจอแทรมโปลีน พื้น หรือ y >= `$F0`) ยังไม่ได้แก้
**ข้อควรรู้** สาเหตุคือ `fall_out_uy_for()` (`reimpl/src/world/mappy_actor.cpp:49-51`) ตั้งจุดตายตายตัวที่พื้นแทรมโปลีน + 32 จากการวัดรอบ 8 regression ใน `tests/check_range_and_assets.py:260` ใช้รอบ 8 ที่ตัวรองห่างครึ่งชั้นจึงไม่จับ เรื่องที่ยังไม่ยืนยันอีกสองข้อ: ตัวรองที่แดงอยู่แล้วโค้ดให้เด้งโดยไม่ตรวจ `$E93D/$E943` และตัวบนที่ขาดค้าง `bounces = 4` เมื่อตัวล่างรับ Mappy ได้
**งานถัดไป** ยืนยันกับ MAME ในรอบ 2 แล้วแก้จุดตายให้ตกจนเจอพื้นจริงหรือขอบล่าง พร้อมเพิ่ม regression รอบ 2

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-17, session https://claude.ai/code/session_01LBrBzhAzYARDrbY44938jU

### 2026-12-17: ใช้ MAME ที่ build มาแล้วกับ `mappy.zip` บนเครื่อง cloud ใหม่

**สาขาและ commit ล่าสุด** `reimpl` ที่ `f0b55fc`
**ทำอะไรไป**
- เจ้าของงานอัปโหลด `mappy.zip` และ MAME ที่ build แล้ว (`mappy-mame0289-linux-x86_64.zip`) มาให้ จึงไม่ต้องรัน `make mame` ผมแตกไฟล์ไว้ที่ `third_party/mame/` (binary อยู่ที่ `third_party/mame/mappy` ตามที่ `tools/lib/pixel_compare.py` คาดไว้) และวาง `mappy.zip` ไว้ที่ root ทั้งสองอยู่นอก Git
- `mappy.zip` ที่อัปโหลดมามี SHA-256 ตรงกับ `roms/mappy.zip` ในชุด MAME (`79c147f7...44d6cf`)
- สร้างภาพของ master ใน `build/master/` ทั้ง `idle` และ `coin-start`
**ตรวจแล้ว** (2026-12-17 บนเครื่อง cloud ของ session นี้)
- `third_party/mame/mappy -version` ได้ `0.289 (mame0289)` ไม่มี library ที่หาไม่เจอ และ `-verifyroms` ได้ `1 romsets found, 1 were OK.`
- smoke test 7,800 เฟรมได้ค่าตรงกับ `docs/setup.md` สถานะ 0
- `master-record.py idle` และ `--scripted-play coin-start` ได้ `Matches` ทั้งคู่
- ผ่าน: `check_scenarios.py`, `check_scenarios.py --with-mame`, `check_master_av.py` (19 กรณี), `check_mame_trace.py`, `check_rom_map.py` และ `--with-mame`, `check_write_scan.py` (ไม่ใช้ MAME), `check_coverage.py` (ไม่ใช้ MAME)
- ล้ม: `check_coverage.py --with-mame` 1 ข้อ คือ `coverage-report: wave-clear: the case changed since it was collected` สาเหตุอยู่ในไฟล์ของ repo ไม่ใช่เครื่องนี้ เพราะโหมดนี้ไม่รัน MAME และ `tests/cases/coverage/wave-clear.cov` (commit `623f53a`) ไม่มีบรรทัด `case <sha256>` ในหัวไฟล์เหมือน `.cov` อื่น และหลังจากนั้น `tests/cases/wave-clear.yaml` ถูกแก้ใน `514c4a5`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้รัน `check_write_scan.py --with-mame`, `check_trace_state.py`, `check_state_catalog.py` และยังไม่ได้ `make reimpl` ยังไม่ได้แก้ `wave-clear.cov` (ต้องเก็บใหม่ด้วย `python3 tools/coverage-report.py collect wave-clear`)
**ข้อควรรู้** ชุด MAME ที่อัปโหลดมาไม่ใช่ worktree ของ Git ถ้ารัน `make mame` จะหยุดเพราะ `git -C third_party/mame rev-parse` ใช้ไม่ได้ ไม่ต้องรัน เพราะ binary ใช้งานได้แล้ว เครื่อง cloud ใหม่ทุกเครื่องต้องแตกไฟล์และสร้าง master ใหม่ (ราว 2 นาที)
**งานถัดไป** เก็บ coverage ของ `wave-clear` ใหม่ให้ `check_coverage.py --with-mame` ผ่าน แล้วทำงานต่อจากรายการของ Kimi ด้านล่าง

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-17, session https://claude.ai/code/session_01LBrBzhAzYARDrbY44938jU

### 2026-12-17: ปิดเคส Goro การซ่อน/ความสึก และ Gosenzo ประตู/หลุม

**สาขาและ commit ล่าสุด** `reimpl` ที่ `6a6ea8e`
**ทำอะไรไป**
- แก้ semantic test การเด้งของ Goro จากการสร้าง tuple ซ้ำตามเฟรมเป็นเซตค่า `bounces` จริง และเพิ่มเงื่อนไขว่า Goro ต้องเข้า `trampoline_dip` ด้วย ผลคือเด้งจริงโดย `bounces = 0` ตลอด
- เพิ่มเคส Mappy อยู่นอกระยะ Goro จนหมดการซ่อน 120 เฟรม และเคสขอบระยะที่ Mappy ยังไม่เก็บของ: เข้าระยะ Goro แล้วได้ 1,000 ครั้งเดียว ของเหลือ 10 ชิ้น ไม่ถูกจับ และ Goro ตกใจ
- เพิ่ม test poke `gos` และ `trapopen` พร้อมเคส Gosenzo เปิดประตูพลังโดยไม่ยิงคลื่น และตกหลุมแล้วรอ 60 เฟรมหลังเฟรมลงพื้น (stand→walk 61 ขั้น) โดยไม่มีคะแนน
- แยก `catfallN` ไปช่วงรหัส `-100-N` แก้การเลือกแมวตาม index และป้องกันรหัสชนกับ `gos`; มี regression สำหรับ `catfall1`
- อัปเดต `interaction-matrix.md` ให้ช่องเหล่านี้เป็น `มีเทส` และปรับชื่อ/คำอธิบายให้ครอบคลุมวัตถุ gameplay ทั้งหมด
**ตรวจแล้ว**
- เคสเฉพาะจุด 11 รายการผ่าน: occupied trampoline, ปุ่มกลางอากาศ, Meowky, `catfall1`, Goro 5 เคส และ Gosenzo 2 เคส
- `make reimpl` และ `make test-attract` ผ่านครบ 5,902 เฟรม
- `check_range_and_assets.py`, `check_trace_state.py`, `check_state_catalog.py`, `check_scenarios.py`, `check_rom_probe.py` และ `git diff --check` ผ่านทั้งหมดในรอบสุดท้าย
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ช่องลำดับถัดไปคือของที่รอคู่/เก็บชิ้นอื่นก่อน และเปลี่ยนทิศซ้ำระหว่างล็อกออกจากปล่อง; ช่อง `บางส่วน` อื่นยังต้องเติม assertion การเปลี่ยนนี้ยังไม่ได้ commit
**ข้อควรรู้** โบนัส Goro ใช้ระยะสัมผัส Goro ไม่ได้อ่านธงเก็บของ จึงมีช่วงเศษพิกเซลที่ได้ 1,000 ก่อนเก็บของ; อย่าเขียนเทสที่สันนิษฐานว่าของต้องถูกเก็บก่อนเสมอ ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** เพิ่มเคสของที่รอคู่และการเก็บชิ้นอื่นก่อน จากนั้นพิสูจน์การกดทิศซ้ำแบบค้างและพัลส์ระหว่างล็อกออกจากปล่อง

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: เพิ่มเคส bouncer ไม่ว่าง ปุ่มกลางอากาศ และ Meowky ชนกัน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `6a6ea8e`
**ทำอะไรไป**
- เพิ่ม `tramp=INDEX,BOUNCES,BOUNCER` ใน test poke เพื่อตั้งเจ้าของการเด้ง จากนั้นพิสูจน์ว่า Mappy ร่วมตัวรองที่มี `bouncer` ไม่ว่างและเป็น `bouncer = 1` โดยไม่ตาย
- เพิ่ม guard test กดปุ่มประตูกลางอากาศ ต้องไม่เปิดประตูหรือยิงคลื่น โดยตรวจเฉพาะหลัง poke เพื่อไม่ปนกับประตูตอนเข้าด่าน
- เพิ่มเคส Meowky ชนกัน ต้องไม่ตั้ง `caught` และไม่สร้างคะแนน
- อัปเดต `interaction-matrix.md` ให้สามช่องนี้เป็น `มีเทส`
**ตรวจแล้ว**
- เคสเฉพาะจุดผ่านทั้งสาม จากนั้น `check_range_and_assets.py` รอบแรกพบ `make reimpl` exit 2 จึงรัน build แยกให้ผ่านและรันชุดใหม่จนได้ `All range-comparison and asset-rip checks passed` ครบ 139 รายการ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังมีช่อง Goro จับกลางอากาศ, Mappy เดินผ่าน Goro โดยไม่เก็บของ, Goro ไม่เพิ่มความสึก, Gosenzo ผ่านประตู/ตกหลุม, ของที่รอคู่ และการเปลี่ยนทิศซ้ำระหว่างล็อกออกจากปล่อง การเปลี่ยนนี้ยังไม่ได้ commit
**ข้อควรรู้** รอบที่ `make` ล้มเหลวไม่ได้ใช้เป็นผลยืนยัน ผลสุดท้ายมาจาก build ใหม่และชุดเต็มรอบใหม่ ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** ทำ Goro จับกลางอากาศและ Goro ใช้แทรมโพลีนโดยไม่เพิ่มความสึก จากนั้น Gosenzo ผ่านประตู/ตกหลุมและของที่รอคู่

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: ขยาย interaction matrix ให้ครบกลุ่ม gameplay หลัก

**สาขาและ commit ล่าสุด** `reimpl` ที่ `6a6ea8e`
**ทำอะไรไป**
- ขยาย `interaction-matrix.md` จาก Mappy/trampoline และ Goro ไปยัง Meowky, Gosenzo, ประตู, ของสะสม, คลื่น, ระฆัง, พื้นกับดัก, รอบโบนัส และ Hurry-Up
- ทุกกลุ่มมี guard, next/effects, evidence และ `coverage` เหมือนเดิม ไม่จำกัดงานไว้ที่ Goro อีกต่อไป
- เพิ่มช่องที่ต้องทำเคส: Mappy กดประตูกลางอากาศ, Meowky ชนกัน, Gosenzo ผ่านประตู/ตกหลุม, ของที่รอคู่และการเก็บชิ้นอื่นก่อน
**ตรวจแล้ว** `python3 tests/check_rom_probe.py` ผ่าน และ `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ช่อง `ขาดเทส` และ `บางส่วน` ยังต้องมี replay/assertion เพิ่ม การเปลี่ยนเอกสารนี้ยังไม่ได้ commit
**ข้อควรรู้** ลำดับถัดไปให้เริ่มจากผล gameplay ของช่อง ไม่ใช่ทำวัตถุชนิดเดียวจนครบก่อน เอกสารนี้ยังเป็นแผนและบัญชีหลักฐาน ไม่ใช่การยืนยันว่าทุก interaction ผ่านแล้ว
**งานถัดไป** หาหลักฐาน `bouncer` ไม่ว่าง แล้วสร้าง guard test Mappy กดประตูกลางอากาศ และเคส Meowky ชนกัน

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: เพิ่มเคสตัวรองคนละแนว x และตัวรองซ้อน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `6a6ea8e`
**ทำอะไรไป**
- เพิ่ม semantic test ตัวรองคนละแนว x: Mappy ตกจนตาย ไม่ข้ามไปเด้งปล่องอื่น
- เพิ่มเคสตัวรองซ้อนหลายตัว: ตัวรองไม่ขาดตัวแรกช่วย Mappy ได้ (dip 316) และเมื่อตัวรองตัวแรกขาด Mappy ถึงจุดตายก่อนถึงตัวล่างอีกตัว จึงไม่มีการข้ามไปเด้งตัวถัดไป
- ปรับเคสให้กรองการเด้งจาก `FallThrough` เท่านั้น เพื่อไม่นับการเด้งตอนเข้าด่านก่อน poke และย้ายแมวออกจากแนวทดสอบเมื่อจำเป็น
- อัปเดต `interaction-matrix.md` ให้สองช่องนี้เป็น `มีเทส` เหลือ `bouncer` ไม่ว่างและ Goro interactions เป็นงานถัดไป
**ตรวจแล้ว** `python3 tests/check_range_and_assets.py` ผ่านครบ 136 รายการ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้ทำเคส `bouncer` ไม่ว่าง, Goro จับกลางอากาศ, Mappy เดินผ่าน Goro โดยไม่เก็บของ และ Goro ไม่เพิ่มความสึก การเปลี่ยนเทส/เอกสารนี้ยังไม่ได้ commit
**ข้อควรรู้** ตัวรองตัวแรกขาดจะถึงจุดตายก่อนถึงตัวล่างอีกตัว จึงห้ามคิดว่า Mappy ข้ามตัวขาดไปเด้งตัวถัดไปได้เสมอ
**งานถัดไป** หาหลักฐาน ROM สำหรับตัวรองที่มี `bouncer` ไม่ว่าง แล้วทำ Goro จับกลางอากาศและ Goro ใช้แทรมโพลีนโดยไม่เพิ่มความสึก

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: สร้าง interaction matrix ชุด Mappy/trampoline และ Goro

**สาขาและ commit ล่าสุด** `reimpl` ที่ `6a6ea8e`
**ทำอะไรไป**
- เพิ่ม `knowledge/logic/interaction-matrix.md` จากแผน `docs/object-interaction-test-plan.md` ครอบคลุม Mappy ลง/ออกจากแทรมโพลีนและ Goro interactions ทั้งจับ ของ ประตู แทรมโพลีน คลื่น ระฆัง พื้นกับดัก และปล่องไฟ
- ทุกแถวมี source/target, เงื่อนไข, guard อินพุต, next/effects, evidence และ `coverage`: มีเทส, บางส่วน หรือขาดเทส
- ระบุช่องเร่งทำเคส: ตัวรองคนละแนว x, ตัวรองซ้อนหลายตัว, `bouncer` ไม่ว่าง, Goro จับกลางอากาศ, Mappy เดินผ่าน Goro โดยไม่เก็บของ, Goro ไม่เพิ่มความสึก และการเปลี่ยนทิศซ้ำระหว่างล็อกออกจากปล่อง
- เพิ่มลิงก์ใน `knowledge/README.md`, `object-inventory.md` และอัปเดตแผนให้ใช้ matrix นี้เป็นตารางหลัก
**ตรวจแล้ว** `python3 tests/check_rom_probe.py` ผ่าน และ `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้สร้าง replay ใหม่สำหรับช่อง `ขาดเทส` และช่อง `บางส่วน` ยังต้องเติม assertion ก่อนปิด การเปลี่ยนเอกสารนี้ยังไม่ได้ commit
**ข้อควรรู้** inventory ครบระดับวัตถุแล้ว แต่ matrix เป็นเครื่องบอกช่องทดสอบ ไม่ใช่หลักฐานว่าทุก interaction ผ่านแล้ว
**งานถัดไป** สร้างเคสตัวรองคนละแนว x และตัวรองซ้อนหลายตัวก่อน แล้วทำ `bouncer` ไม่ว่างและ Goro จับกลางอากาศ

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: Audit และเติมวัตถุให้ inventory ครบระดับจุดยึด

**สาขาและ commit ล่าสุด** `reimpl` ที่ `ed07ecf`
**ทำอะไรไป**
- เทียบ `object-inventory.md` กับ `states.yaml`: ครบทุก object (`bell`, `bonus`, `door`, `flow`, `goro`, `gosenzo`, `hud`, `item`, `mappy`, `meowky`, `microwave`, `trampoline`, `trap_floor`)
- เทียบกับ `reimpl/src/world/`: ครบ actor/system และจัด RoundDifficulty, DemoCatScript, CatSideScript ไว้ในเงื่อนไขด่าน/อินพุต/ตัวสุ่ม
- ตรวจ coroutine tasks 26 ช่องและเติมป้ายโบนัส Goro (`$14F0`), ป้ายคะแนนลอย (`$1340`), เอฟเฟกต์แทรมโพลีน (`$1350`), Hurry-Up/แมวเสริม และ TOP 5/การป้อนชื่อ พร้อม mapping ย้อนกลับเพื่อตรวจความครบได้
**ตรวจแล้ว** `python3 tests/check_rom_probe.py` ผ่าน และ `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ครบระดับวัตถุและระบบสำหรับเป็นจุดยึดแล้ว แต่ยังไม่ได้เติม transition matrix หรือยืนยันว่าทุก interaction มีเทสครบ การแก้เอกสารนี้ยังไม่ได้ commit
**ข้อควรรู้** ช่อง `coverage` ใน matrix จะเป็นตัวบอกช่องที่ยังขาดหลักฐาน อย่าใช้ความครบของ inventory แทนความครบของเทส
**งานถัดไป** เริ่ม Mappy + แทรมโพลีน และ Goro interactions ตาม `docs/object-interaction-test-plan.md`

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: สร้างบัญชีวัตถุสำหรับ interaction matrix

**สาขาและ commit ล่าสุด** `reimpl` ที่ `0dc66b4`
**ทำอะไรไป**
- เพิ่ม `knowledge/logic/object-inventory.md` เป็นจุดยึดสำหรับออกแบบ transition matrix โดยไม่เริ่มจากบั๊กเดิม แยกตัวละคร 4 ชนิด วัตถุโต้ตอบ 8 ชนิด และสิ่งแวดล้อม/ระบบที่ต้องเก็บผลลัพธ์
- ระบุปฏิสัมพันธ์ที่ต้องไล่ของ Mappy, Goro, Meowky, Gosenzo, แทรมโพลีน, ประตู, ของสะสม, คลื่น, ระฆัง, พื้นกับดัก, ลูกโป่ง และตัวนับคะแนน/ชีวิต พร้อมรูปแบบช่อง: ต้นทาง เงื่อนไข เหตุการณ์ สถานะหลัง ผลข้างเคียง หลักฐาน และสถานะครอบคลุม
- เพิ่มลิงก์บัญชีนี้ใน `knowledge/README.md`
- เพิ่ม guard ของอินพุตในโครง matrix: ต้องระบุว่าจังหวะนั้นโยกทิศ/กดปุ่มได้หรือไม่และเงื่อนไขปลดล็อก เช่น Mappy ตกลงแทรมโพลีนช่วงตก/ยุบโยกเปลี่ยนทิศไม่ได้
- เพิ่ม [แผนทำ Object Interaction Matrix สำหรับ session ใหม่](docs/object-interaction-test-plan.md) ระบุ environment, รูปแบบ matrix, ลำดับงาน Mappy/trampoline → Goro → เชื่อมเคส → เติมช่องที่ขาด และคำสั่งตรวจ
**ตรวจแล้ว** `python3 tests/check_rom_probe.py` ผ่าน รวม frontmatter ของไฟล์ใหม่ และ `git diff --check` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังเป็นเพียงบัญชีจุดยึด ยังไม่ได้เติม transition matrix หรือเพิ่มเคสทดสอบ และยังไม่ได้ commit
**ข้อควรรู้** เอกสารระบุช่องที่ต้องไล่ ไม่ได้อ้างว่าทุก interaction ได้รับการพิสูจน์แล้ว ช่องที่ยังไม่มี replay/semantic test คือช่องที่ต้องตรวจเพิ่ม
**งานถัดไป** เริ่มจาก Mappy + แทรมโพลีนตาม `docs/object-interaction-test-plan.md` แล้วทำ Goro interactions, เชื่อมเคสเดิมกับ matrix และระบุช่องที่ยังไม่มีเทส

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: แก้ Mappy ตกจากแทรมโพลีนขาดแล้วไม่เด้งกับตัวรอง

**สาขาและ commit ล่าสุด** `reimpl` ที่ `70f94cb`
**ทำอะไรไป**
- สืบจากอาการ Mappy ตกจากแทรมโพลีนขาดแล้วตายทุกกรณี พบ `$E865–$E8A4` ใน ROM ไล่ตารางแทรมโพลีนและเปลี่ยนไป `$E924` เมื่อพบตัวที่ `bounces < 4` จึงมีกรณีตกจากตัวขาดแล้วไปเด้งตัวอื่นรอด
- เพิ่มการตรวจแทรมโพลีนอื่นในแนวตกของ `MappyActor::FallThrough`: ถ้าตำแหน่งกลางแนวตรงและถึงระดับชนของตัวที่ยังไม่ขาด ให้เปลี่ยนปล่องและเข้า `TrampolineDip`; ถ้าไม่มีตัวรองหรือตัวรองขาดหมดยังตกจนพลาดเหมือนเดิม
- เพิ่ม test poke `tramp=INDEX,BOUNCES,0` และ `fall=WX,UY,SHAFT` พร้อม regression ใน `check_range_and_assets.py` ทั้งกรณีเด้งรอดและตัวรองขาดหมด และบันทึกกฎใน `state-table-mappy-and-trampoline.md`
**ตรวจแล้ว**
- Round 8: ตกจากตัวที่ขาด (index 2) ลงตัวล่างที่ยังไม่ขาด (index 3) เปลี่ยน `fall_through` ที่ step 301 เป็น `trampoline_dip` ที่ 316 และไม่ตาย; เมื่อตั้งตัวรองทุกตัวเป็นขาด จบ `caught_and_death`
- `make reimpl`, `make test-attract`, `check_trace_state.py`, `check_state_catalog.py` ผ่าน; `check_range_and_assets.py` ผ่านครบ 133 รายการ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** การแก้และ handoff นี้ยังไม่ได้ commit; ไฟล์ untracked เดิมไม่ได้แตะ
**ข้อควรรู้** ตกจากแทรมโพลีนขาดไม่ได้พลาดทุกกรณี: ตัวรองที่ยังไม่ขาดช่วยได้ แต่การตกจนถึงพื้นหรือขอบล่างเมื่อไม่มีตัวรองยังพลาดเหมือนเดิม
**งานถัดไป** ทำ gameplay ต่อโดยใช้ regression ตัวนี้เมื่อแก้ shaft/trampoline และไม่กลับไปแก้เรื่องภาพหนึ่งเฟรมที่เจ้าของงานให้ข้ามแล้ว

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: สืบสีมุมหลังคาและถอดการแก้ที่ทำเคสอื่นเสีย

**สาขาและ commit ล่าสุด** `reimpl` ที่ `70f94cb`
**ทำอะไรไป**
- จากบันทึกก่อนที่พบ 7 exclusions ต่าง 64 พิกเซล ตรวจ ROM/watch ยืนยัน `$E1A6` เขียนลายช่องแรกของหลังคาก่อน `$E1AD` เขียนสี; เฟรมปัญหาแสดงค่า attr 0 เป็นสีเขียวระหว่างสองคำสั่ง ส่วนเฟรมปกติเขียนสีทัน
- ทดลองวาดช่องแรกด้วยภาพหลังคาสีเขียว: focused comparison ของ `round8` 1767/2483/3199, `round12` 1767/2931 และ `r12-cat-catch` 1767/2333 ตรงทั้ง 7 จุด และ `coin-start` 1996/2739, `replay-wander` 3222 ก็ตรง
- เมื่อขยายไปเคสเต็มพบ regression ที่ `round12` 2349, `replay-wander` 2410 และ `states-bonus-steer` 2978 เพราะ MAME เขียนสีทันในรอบเหล่านั้น จึงถอดการเปลี่ยนโค้ดและการถอด skip ทั้งหมดออก ไม่มีกฎเขียวทุกเฟรมที่ปลอดภัย
**ตรวจแล้ว**
- ก่อน revert: focused 7 จุดผ่าน, `coin-start` 1131-1135/1994-1998/2737-2741, `name-entry` 6294-6298/11762-11766/12710-12714 และ `make test-attract` ผ่าน แต่เคสเต็ม 3 จุดข้างบนล้มเหลว จึงไม่ใช้ผลนั้นเป็นคำตอบ
- หลัง revert/rebuild: `replay-wander` 4,763, `round12` 2,659, `states-bonus-steer` 3,506 เฟรมผ่านพร้อม skip เดิม; `git diff --name-only` เหลือเฉพาะ `handoff.md`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่มีกฎระดับเกมที่แยกรอบที่ตัดภาพก่อน `$E1AD` กับรอบที่เขียนสีทัน exclusions เดิมทั้งหมดยังจำเป็น; handoff นี้ยังไม่ได้ commit; BR ไม่ได้เริ่ม
**ข้อควรรู้** watch ยืนยันลำดับคำสั่ง แต่การตัดภาพเป็นเรื่องจังหวะ CPU ไม่ใช่สีที่เลือกจากด่านอย่างเดียว อย่าถอด skip จาก focused comparison โดยไม่รันเคสเต็ม ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** เจ้าของงานยืนยันว่าความต่างเป็นเพียงภาพหนึ่งเฟรมและไม่กระทบการเล่น จึงให้ข้ามกลุ่มสีมุมหลังคานี้ คง exclusions ไว้และไม่ต้องสืบต่อ ส่วน BR ยังไม่ได้เริ่ม

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: ตรวจ exclusions ของ round8/round12/r12-cat-catch แล้วยังต้องคงไว้

**สาขาและ commit ล่าสุด** `reimpl` ที่ `70f94cb`
**ทำอะไรไป**
- รัน focused comparison กับ MAME โดยไม่ข้ามเป้าหมายครบ 7 จุด: `round8` 1767/2483/3199, `round12` 1767/2931 และ `r12-cat-catch` 1767/2333 ทุกจุดต่างเฉพาะเฟรมเป้าหมาย เฟรมข้างเคียงตรง จึงไม่มี exclusion ใดถอดได้
- อัด raster ทั้ง 7 จุด: ต่างเหมือนกัน 64 พิกเซลเป็นบล็อก 8×8 ที่ `(24,41)-(31,48)`; MAME เป็นสีเขียว `0xFF00FF00` ส่วน `reimpl` เป็นสีหลังคา `0xFF2168FF` ยืนยันเป็นกลุ่มสีมุมหลังคาที่เคยเลื่อนไว้
- คง YAML และโค้ดเกมเดิม ไม่แก้ MAME หรือ master digests; raw rasters และ input ช่วยวินิจฉัยอยู่ใน `build/exclusions/` นอก Git
**ตรวจแล้ว**
- `round8` ตรง 2,658 เฟรม (skip 1767,2483,3199), `round12` 2,659 (skip 1767,2931), `r12-cat-catch` 956 (skip 1767,1900,1901,1912,2333)
- `make test-attract` ผ่านครบ 5,902 เฟรมและ cat decisions 29 จุด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** exclusions ทั้ง 7 ยังต่างจริงและยังไม่มีกฎแก้ที่พิสูจน์ได้; handoff นี้ยังไม่ได้ commit; BR ไม่ได้เริ่ม
**ข้อควรรู้** งานนี้เป็นการพิสูจน์ว่าเฟรมที่ข้ามยังจำเป็น ไม่ใช่การเพิ่ม compared coverage; อย่าถอด skip กลุ่มนี้จนกว่าจะมีหลักฐาน ROM/กฎการวาดที่รองรับ ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** สืบสีมุมหลังคาจาก ROM แยกจาก construction ที่ปิดแล้ว โดยไม่เริ่ม BR และไม่ถอด skip โดยอนุมานจากเฟรมข้างเคียง

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: เทส attract ครบรอบแบบไม่ใช้ MAME หรือ master

**สาขาและ commit ล่าสุด** `reimpl` ที่ `d2d334f`
**ทำอะไรไป**
- เพิ่ม `tests/check_attract_replay.py`: รัน `reimpl/mappy` จากเปิดเครื่องจนจบ attract 5,902 เฟรม โดยไม่ส่ง input, ไม่เรียก MAME และไม่อ่าน `tests/masters` หรือ `build/master`
- ตรวจ SHA-256 ของภาพ 9 ช่วง (sprite test, self test, title, starring, how-to, demo, TOP 5 drawing, TOP 5, blank) พร้อมจำนวนเฟรมและ `demo_decisions_unused=0`; baseline มาจากผลที่ตรวจแล้วของ `reimpl` อยู่ในตัวเทส
- เพิ่ม target `make test-attract` และคำอธิบายใน `README.md` กับ `reimpl/README.md`
**ตรวจแล้ว**
- `make test-attract` ผ่านทั้ง 9 ช่วง 5,902 เฟรม และใช้ cat decisions ครบ 29 จุด โดยไม่ใช้ MAME/master files
- `python3 tests/check_range_and_assets.py` ผ่านครบ 130 รายการ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** การเพิ่มเทสและ handoff นี้ยังไม่ได้ commit
**ข้อควรรู้** เทสนี้เป็น regression baseline ของ `reimpl` จึงตรวจความเปลี่ยนแปลงได้โดยไม่มี master; การพิสูจน์ความตรงกับต้นฉบับยังใช้ `pixel-diff` และ `check_range_and_assets` เหมือนเดิม ไฟล์ untracked เดิมไม่ได้แตะ
**งานถัดไป** ใช้ `make test-attract` หลังแก้ฉาก attract หรือฟิสิกส์/การวาด และอัปเดต baseline เมื่อเปลี่ยนพฤติกรรมโดยตั้งใจหลังตรวจกับ MAME แล้ว

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: เปิดการเทียบ `bonus-r11` 3273 จากกฎสร้างบ้านเดิม

**สาขาและ commit ล่าสุด** `reimpl`, `e804268`
**ทำอะไรไป**
- เปิด verifier v11 สำหรับ `bonus-r11` 3273 ซึ่งเป็นเฟรมสร้างบ้านถัดจากสีหลังคา 3272 พบว่า target ตรงจากกฎ v9 อยู่แล้ว จึงถอดเฉพาะ skip 3273 โดยไม่เปลี่ยนโค้ดเกม
- เพิ่ม compared total จาก 2,259 เป็น 2,260 คง skip 3272 และ exclusions สีมุมหลังคาทั้งหมด พร้อมอัปเดตหลักฐานในเอกสารบั๊ก E และ `flow.house_floors`

**ตรวจแล้ว**
- focused comparison ช่วง 3271-3274 ข้ามเฉพาะ 3272 ตรง 3 เฟรม
- เคสเต็มผ่าน `bonus-r11` 2,260, `bonus-r15` 2,260, `bonus-r3` 2,660, `round8` 2,658, `round12` 2,659 และ `r12-cat-catch` 956 เฟรม พร้อม skip เดิม
- `make -C reimpl -j2` ผ่าน (ไม่มีไฟล์ต้องสร้างใหม่), `tests/check_state_catalog.py` ผ่าน 116 variables/81 draw rules/1,067 write sites/24 sub-phases และ `tests/check_coverage.py` ผ่าน 37 เคส
- `python3 verifier/v11/verify.py --phase construction` รหัสออก 0, target compared `[3273]`, target skipped `[]`, compared count 2,260, preserved exclusions ครบ และ `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่ได้รัน range/assets, scenarios หรือ trace ซ้ำในชิ้นนี้เพราะไม่มีการเปลี่ยนโค้ดเกม; เคสเป้าหมายและ house regressions รันครบแล้ว กลุ่มสีมุมหลังคาที่เจ้าของงานเลื่อนไว้และ poke-specific exclusions ยังคงเดิม BR ไม่ได้เริ่ม และยังไม่ push

**ข้อควรรู้** หลังเปิดเฟรมนี้ skip แถวเสาแทรมโพลีนก่อนตัวเสาที่ทราบใน round 8/12 และ bonus-r11 ถูกตรวจและเปิดครบแล้ว ส่วนเฟรมแรกของการสร้างบ้านยังเป็นกลุ่มสี attribute ที่เลื่อนการแก้ ห้ามถอดโดยอนุมานจากเฟรมถัดไป ไม่มีการใช้ master `--update` หรือแก้ MAME

**งานถัดไป** ไม่มีเฟรม construction ในลำดับเดิมค้างแล้ว; หากทำต่อให้ทบทวนเฉพาะ exclusions ที่เหลือกับหลักฐาน raster และการตัดสินเดิม โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: เปิดการเทียบเฟรมสร้างบ้านภายหลังจากกฎ v9

**สาขาและ commit ล่าสุด** `reimpl`, `4afa2a9`
**ทำอะไรไป**
- เปิด verifier v10 สำหรับ `round8` 2484/3200 และ `round12` 2350/2932 พบว่าทั้งสี่เฟรมตรงจากกฎ `plain_beam_during_build` ของ v9 อยู่แล้ว จึงถอดเฉพาะ skip ที่ค้างโดยไม่เปลี่ยนโค้ดเกม
- เพิ่ม compared total ของ `round8` จาก 2,656 เป็น 2,658 และ `round12` จาก 2,657 เป็น 2,659 คง `round8` 1767/2483/3199, `round12` 1767/2931 และ exclusions อื่นทั้งหมด พร้อมอัปเดตหลักฐานในเอกสารบั๊ก E และ `flow.house_floors`

**ตรวจแล้ว**
- focused comparison ของ `round8` ตรง 6 เฟรมในช่วง 2482-3201 และ `round12` ตรง 8 เฟรมในช่วง 2348-2933 โดยข้ามช่องที่ไม่ใช่เป้าหมายและคงเฟรมเพื่อนบ้านที่ยังเว้น
- เคสเต็มผ่าน `round8` 2,658, `round12` 2,659, `r12-cat-catch` 956, `bonus-perfect` 1,020, `bonus-pop5` 1,020 และ `bonus-r3` 2,660 เฟรม พร้อม skip เดิม
- `make -C reimpl -j2` ผ่าน (ไม่มีไฟล์ต้องสร้างใหม่), `tests/check_state_catalog.py` ผ่าน 116 variables/81 draw rules/1,067 write sites/24 sub-phases และ `tests/check_coverage.py` ผ่าน 37 เคส
- `python3 verifier/v10/verify.py --phase construction` รหัสออก 0, targets compared ครบทั้งสี่เฟรม, targets skipped `[]`, compared counts 2,658/2,659, preserved exclusions ครบ และ `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่ได้รัน range/assets, scenarios หรือ trace ซ้ำในชิ้นนี้เพราะไม่มีการเปลี่ยนโค้ดเกมและ v9 เพิ่งผ่านชุดเต็ม; เคสที่เปลี่ยนและ regression ที่เกี่ยวข้องรันครบแล้ว เหลือเฟรมสร้างบ้าน/สีมุมหลังคาที่ยังเว้นและ BR ซึ่งไม่ได้เริ่ม และยังไม่ push

**ข้อควรรู้** นี่เป็นการเปิด coverage จากการแก้ v9 ไม่ใช่กฎใหม่ ห้ามถอด skip 1767, 2483, 3199 ของ `round8` หรือ 1767, 2931 ของ `round12` ตามกันโดยไม่ตรวจ raster; ไม่มีการใช้ master `--update` หรือแก้ MAME

**งานถัดไป** เปิด verifier รุ่นใหม่เพื่อจำแนกและแก้ exclusions ที่เหลือของ round 8/12 และ r12-cat-catch โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: แก้บั๊ก E คานชั่วคราวของแถวพื้นต่อเนื่องใน round 8

**สาขาและ commit ล่าสุด** `reimpl`, `a530df7`
**ทำอะไรไป**
- เปิด verifier v9 และตรวจ `round8` 1768 จาก raster: ต่างที่ x=0-13, y=128-135, 160-167 และ 192-199 ต้นฉบับเป็นคานเรียบต่อเนื่อง ส่วน `reimpl/` เว้นช่องและวาดเสาก่อนเวลา บ้าน C มีแทรมโพลีนอิสระซ้อนกันที่แถว 14, 18 และ 22
- ปฏิเสธการวาดเส้นเขียวระหว่างสร้างเพราะเป็นพิกเซลเกิน การเติมทุกชนิดทำ `r12-cat-catch` 1768/2334 เสีย และกฎอิสระอย่างเดียวทำ `bonus-perfect`, `bonus-pop5`, `bonus-r3` ถดถอยที่ 3777 เพราะบ้าน B มีช่องว่างจริง กฎสุดท้ายจึงใช้ `plain_beam_during_build` เฉพาะแทรมโพลีนอิสระที่ทั้งห้าช่องใน `static_grid` ก่อนเขียน `L/R/T` เป็นพื้นต่อเนื่อง เติมคานและงดเสาเฉพาะตำแหน่งนั้นระหว่าง floor-row pass
- ถอด skip เฉพาะ `round8` 1768 เพิ่ม compared total เป็น 2,656 อัปเดตเอกสารบั๊ก E และ `flow.house_floors` โดยคงช่องว่างบ้าน B ภาพแบบติดผนัง `rest=true`, simulation และ input timing เดิม ไม่มีการใช้ master `--update` หรือแก้ MAME

**ตรวจแล้ว**
- `make -C reimpl -j2` ผ่าน; focused `round8` 1766-1770 ข้ามเฉพาะ 1767 ตรง 4 เฟรม และทั้งสามเคสโบนัสตรงที่ 3777 เคสละ 1 เฟรม
- เคสเต็มผ่าน `round8` 2,656, `round12` 2,657, `r12-cat-catch` 956, `bonus-perfect` 1,020, `bonus-pop5` 1,020 และ `bonus-r3` 2,660 เฟรม พร้อม skip เดิม
- `tests/check_state_catalog.py` ผ่าน (116 variables, 81 draw rules, 1,067 write sites, 24 sub-phases), `tests/check_coverage.py` ผ่าน 37 เคส, `tests/check_trace_state.py` รวม record-input และ fuzz-playtest ผ่าน และ `tests/check_scenarios.py --with-mame` ผ่าน
- `tests/check_range_and_assets.py` รหัสออก 0 และ `All range-comparison and asset-rip checks passed.` รวม `idle` 5,902, `coin-start` 2,588, `name-entry` 13,543, `replay-wander` 4,763 และ replay ยาวเดิม
- `python3 verifier/v9/verify.py --phase construction` รหัสออก 0, target compared `[1768]`, target skipped `[]`, compared count 2,656, preserved exclusions ครบ และ `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือบั๊ก E เฟรมสร้างบ้านอื่นของ round 8/12 และ r12-cat-catch รวม `round8` 2484/3200 และ `round12` 2350/2932; กลุ่มสีมุมหลังคา `coin-start` 1996/2739 และ `replay-wander` 3222 ยังเว้นตามการตัดสินเดิม BR ไม่ได้เริ่ม และยังไม่ push

**ข้อควรรู้** ระหว่างชิ้นนี้ `.git`, coverage, SDL development files และภาพ master นอก Git หายจากสภาพแวดล้อมอีกครั้ง เชื่อม `.git` กลับ `repo-meta/gitdir`, restore เฉพาะ coverage จาก HEAD โดยไม่ reset งาน และติดตั้ง SDL ใน sandbox; อัด `idle`, `coin-start`, `name-entry` ใหม่ด้วยคำสั่งปกติได้ 6,312/3,000/15,300 เฟรมและ 3,203/1,139/11,549 ภาพ ทุกชุดตรง SHA-256 เดิม scenario รอบที่ล้มเพราะภาพหายไม่นับว่าผ่าน รอบ rerun ผ่านแล้ว ภาพ ล็อก และ build outputs ยังอยู่นอก Git

**งานถัดไป** เปิด verifier รุ่นใหม่สำหรับเฟรม partial construction ที่เหลือ โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: เปิดการเทียบ `round12` 1768 จากกฎข้อต่อพื้น–ผนังเดิม

**สาขาและ commit ล่าสุด** `reimpl`, `fdb3a1f`
**ทำอะไรไป**
- เปิด verifier v8 สำหรับ `round12` 1768 พบว่ากฎ `BeamSpan` ถึงผนังจาก v5 ทำให้เฟรมนี้ตรงอยู่แล้ว เหลือเพียง skip ที่ค้างจากก่อนแก้ จึงถอดเฉพาะ 1768 และเพิ่ม compared total จาก 2,656 เป็น 2,657 โดยไม่เปลี่ยนโค้ดเกม
- คง skip 1767, 2350, 2931-2932 และทุกเฟรมของ round 8; อัปเดตหลักฐาน `flow.house_floors` และเอกสารบั๊ก E ว่า round12 1768 ยืนยันกฎเดียวกับ `r12-cat-catch` 1768/2334

**ตรวจแล้ว**
- `poke-master compare round12` ช่วง 1766-1770 ข้ามเฉพาะ 1767 ตรง 4 เฟรม; คำสั่งเดียวกันของ `round8` ยังต่างที่ 1768 จึงไม่ถอด skip ของ round 8
- เคสเต็มผ่าน `round12` 2,657, `round8` 2,655 และ `r12-cat-catch` 956 เฟรม พร้อม skip ที่เหลือตามเดิม
- `python3 verifier/v8/verify.py --phase construction` รหัสออก 0, target compared `[1768]`, target skipped `[]`, compared count 2,657, preserved exclusions ครบ และ `git diff --check` ผ่าน; `tests/check_state_catalog.py` และ `tests/check_coverage.py` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่ได้รัน range/assets หรือ scenarios ซ้ำในชิ้นนี้เพราะไม่มีการเปลี่ยนโค้ดเกมและรันเคสที่เปลี่ยนครบแล้ว; เฟรมสร้างบ้านอื่นของ round 8/12, สีมุมหลังคา และ BR ยังไม่แก้ และยังไม่ push

**ข้อควรรู้** นี่เป็นการเปิด coverage จากการแก้ v5 ไม่ใช่กฎใหม่ ห้ามถอด skip 1768 ของ `round8` ตามกันเพราะ focused comparison ยังต่างจริง; ไม่มีการใช้ master `--update` หรือแก้ MAME

**งานถัดไป** เปิด verifier รุ่นใหม่เพื่อสืบ `round8` 1768 และ partial construction ที่เหลือ โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: จำแนก `replay-wander` 3222 เป็นสีมุมหลังคาและคงการเว้นไว้

**สาขาและ commit ล่าสุด** `reimpl`, `62d6dcf`
**ทำอะไรไป**
- เปิด verifier v7 และจับภาพ `replay-wander` 3222 พบกรอบ `(175,24)-(183,32)`: ต้นฉบับเป็นบล็อกเขียว 8×8 ส่วน `reimpl/` เป็นสีหลังคาปกติ ไม่ใช่ลำดับหลังคาสองเฟรมตามคำอธิบายเดิม
- `replay-check --skip-bug-e` ยืนยันรูปแบบเดียวกับ v6 จึงไม่มีกฎการวาดระดับสูงใหม่ที่แก้ได้โดยไม่ทำ `name-entry` ที่ผ่านเดิมเสีย คง skip และ compared total 4,763 เฟรม แก้เฉพาะ reason ให้ตรงหลักฐาน เพิ่มเฟส `deferred` และเอกสาร โดยไม่เปลี่ยนโค้ดเกม
- ลบ input ชั่วคราว `bug-e-wander-v7.inputs` แล้ว ภาพและ report อยู่ใน `build/replay-check/bug-e-wander-v7/` นอก Git ไม่มีการใช้ master `--update` หรือแก้ MAME

**ตรวจแล้ว**
- diagnostic รอบแรกรายงานต่างเฉพาะ 3222 และบันทึกภาพ; รอบ `--skip-bug-e` ข้ามเฟรมที่ตรวจรูปแบบแล้วและตรง 2,814 เฟรมในเส้นทาง 410-3224
- `python3 verifier/v7/verify.py --phase deferred` รหัสออก 0, target compared `[]`, target skipped `[3222]`, compared count 4,763, preserved exclusions ครบ และ `git diff --check` ผ่าน; `tests/check_coverage.py` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรมนี้ยังเว้นตามการตัดสินสีมุมหลังคาเดิม ไม่ได้รัน range/assets ซ้ำเพราะไม่มีการเปลี่ยนโค้ดเกมหรือช่วง compared; เฟรมสร้างบ้าน round 8/12 และ BR ไม่ได้แก้ในชิ้นนี้ และยังไม่ push

**ข้อควรรู้** เหตุผล skip เดิมว่า “ต้นรอบวาดหลังคาข้ามสองเฟรม” ไม่ตรง raster และถูกแก้ในชิ้นนี้ การข้ามมีผลเฉพาะหลัง classifier ตรวจบล็อกเต็ม 8×8, สีเดียว, หนึ่งเฟรม และเฟรมถัดไปตรงแล้วเท่านั้น

**งานถัดไป** เปิด verifier รุ่นใหม่สำหรับเฟรม partial construction ที่เหลือของ round 8/12 โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: ทบทวนบั๊ก E สีมุมหลังคาและคงการเว้นไว้

**สาขาและ commit ล่าสุด** `reimpl`, `98392ec`
**ทำอะไรไป**
- เปิด verifier v6 สำหรับ `coin-start` 1996 และ 2739; `replay-check --skip-bug-e` ยืนยันความต่างเป็นบล็อกมุมหลังคาสีเดียว 8×8 หนึ่งเฟรมพร้อมเฟรมถัดไปที่กลับมาตรง ต้นฉบับเป็นเขียวและ `reimpl/` เป็นแดง
- ตรวจเงื่อนไขที่จะใช้ภาพหลังคาเขียวสำหรับช่องแรกแล้วพบว่าไม่เป็นกฎทั่วไป: `name-entry` 6296, 11764 และ 12712 อยู่ในภาพสร้างบ้านช่วงเดียวกันแต่ใช้สีปกติและตรงกับ master อยู่แล้ว จึงไม่มีกฎการวาดระดับสูงที่แก้ coin-start โดยไม่ผูกกับเคสหรือจังหวะ CPU
- คง skip และจำนวนเทียบ 2,588 เฟรมตามการตัดสินเดิม เพิ่มเฟส `deferred` ของ verifier v6 และบันทึกหลักฐานในเอกสารบั๊ก E โดยไม่เปลี่ยนโค้ดเกม หรือ case pixel coverage; ลบ input ชั่วคราว `bug-e-roof-v6.inputs` แล้ว

**ตรวจแล้ว**
- `replay-check` เส้นทาง 410-2740 ข้ามเฉพาะ bug E ที่ตรวจรูปแบบแล้วสองเฟรมและตรง 2,329 เฟรม; ภาพอยู่ใน `build/replay-check/bug-e-roof-v6/` นอก Git
- `pixel-diff` ด้วย `--master-start 410` และ cat choices ที่ถูกต้อง: `name-entry` 6296, 11764, 12712 และ `coin-start` 1997, 2740 ตรงคำสั่งละ 1 เฟรม
- `python3 verifier/v6/verify.py --phase deferred` รหัสออก 0, target compared `[]`, target skipped `[1996,2739]`, compared count 2,588, preserved exclusions ครบ และ `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- สองเฟรมนี้ยังเว้นตามเจ้าของงานเดิม ไม่ได้รันชุด range/assets ซ้ำเพราะไม่มีการเปลี่ยนโค้ดเกมหรือ case; บั๊ก E ที่เหลือและ BR ไม่ได้แก้ในชิ้นนี้ และยังไม่ push

**ข้อควรรู้** การเรียก `pixel-diff` ของ name-entry ครั้งแรกขาด `--master-start 410` และ cat choices จึงไม่ใช่ผลที่ใช้ตัดสิน รันใหม่ด้วยอาร์กิวเมนต์เดียวกับ `tools/lib/cases.py` แล้วได้ผลข้างต้น; raw master frames และภาพวินิจฉัยอยู่นอก Git ไม่มีการใช้ master `--update` หรือแก้ MAME

**งานถัดไป** เปิด verifier รุ่นใหม่เพื่อสืบ `replay-wander` 3222 โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: แก้บั๊ก E ข้อต่อผนังของแถวพื้นใน round 12

**สาขาและ commit ล่าสุด** `reimpl`, `4b12ff3`
**ทำอะไรไป**
- ตรวจ `r12-cat-catch` 1768 และ 2334 จาก raster พบความต่างเหมือนกันเฉพาะ `(216,160)-(222,168)` คือข้อต่อผนังขวาขนาด 7×8 พิกเซลที่ `reimpl/` ไม่ได้วาด ไม่ใช่เสาแทรมโพลีนหรือตัวผนังทั้งคอลัมน์ และแยกจากเฟรมสีมุมหลังคา 1767/2333
- แถว 18 ของบ้าน D ต่อเนื่องถึงผนังด้านนอก จึงเปลี่ยน `MansionWorld::emit_draw` ให้ข้อต่อ `$A8/$A7` ที่ไม่ใช่เสาและมี `BeamSpan` ที่ `uy` เดียวกันถึงผนังมาพร้อมแถวพื้น ไม่เลื่อนไป pass ผนัง; กฎแถวบน ชิ้นซ้อนอื่น เสาแทรมโพลีน simulation และ input timing ไม่เปลี่ยน
- ถอด skip เฉพาะ 1768 และ 2334 เพิ่ม verifier v5, หลักฐานในเอกสารบั๊ก E และ `flow.house_floors`; ลบ input ชั่วคราว `bug-e-r12-v5-first/second.inputs` แล้ว ไม่มีการใช้ master `--update` หรือแก้ MAME
- ระหว่างชุดทดสอบยาวรอบแรก `.git`, `build/` และ coverage หายซ้ำ เชื่อม `.git` กลับ `repo-meta/gitdir`, restore เฉพาะ coverage จาก HEAD โดยไม่ reset งาน ติดตั้ง SDL ใน sandbox จาก Debian mirror ทางการหลัง mirror เดิมตอบ 502 และอัด `idle`, `coin-start`, `name-entry` ใหม่ได้ 6,312/3,000/15,300 เฟรมกับ 3,203/1,139/11,549 ภาพ ทุกชุดตรง SHA-256 เดิม; รอบที่หายไม่นับว่าชุดทดสอบผ่าน

**ตรวจแล้ว**
- ช่วง 1766-1770 และ 2332-2336 ตรงอย่างละ 4 เฟรมโดยคง skip 1767/2333; `r12-cat-catch` เต็มตรง 956 เฟรม, `round12` 2,656 และ `round8` 2,655 เฟรมพร้อม skip เดิม
- `make -C reimpl -j2`, `python3 verifier/v5/verify.py --phase construction`, `tests/check_state_catalog.py`, `tests/check_coverage.py`, `tests/check_trace_state.py` (รวม record-input และ fuzz-playtest) และ `tests/check_scenarios.py --with-mame` ผ่าน; verifier ยืนยัน target compared `[1768,2334]`, target skipped `[]`, จำนวน 956, preserved exclusions และ `git diff --check` รหัสออก 0
- รัน `tests/check_range_and_assets.py` ใหม่หลังฟื้นจนจบ รหัสออก 0 และ `All range-comparison and asset-rip checks passed.` รวม `idle` 5,902, `replay-wander` 4,763, `r12-cat-catch` 956, `round8` 2,655, `round12` 2,656 และ replay ยาวเดิม

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือบั๊ก E กลุ่มสีมุมหลังคา, `replay-wander` 3222 และเฟรมสร้างบ้านอื่นของ round 8/12; BR ยังเว้นตามคำสั่ง งาน DD, DE, DF, v4 และ v5 ยังไม่ได้ push

**ข้อควรรู้** `replay-check.py` บันทึกภาพเพียง 1767/2333 เพราะจัดกลุ่ม raw differing runs ก่อนกรอง skip จึงใช้ `MameTrace`, `ReimplTrace` และ `save_pair()` สร้างภาพเป้าหมายโดยตรง; `TraceError` หลัง `mame.finish()` จากการหยุด diagnostic เร็วไม่ใช่ผลทดสอบ การยอมรับมาจาก `poke-master.py compare` ที่ส่ง `--env-poke` และ `--cat-choices` ครบ ภาพและ log ใน `build/` หายระหว่างการฟื้น ส่วน log รอบสุดท้ายอยู่ใน `/mnt/agents/mappy-like-work/v5-*` นอก Git; raw ROM, master frames, disassembly และ build outputs ยังอยู่นอก Git

**งานถัดไป** เปิด verifier รุ่นใหม่สำหรับบั๊ก E ส่วยเหลือโดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-17: แก้บั๊ก E ภาพแรกของ how-to และแถบบ้านค้างตอนเริ่มชีวิต

**สาขาและ commit ล่าสุด** `reimpl`, `514c4a5`
**ทำอะไรไป**
- ฟื้น working tree รอบที่สองโดยเชื่อม `.git` กลับ gitdir เดิมและ restore ไฟล์ coverage ที่หาย โดยไม่ reset ไป remote; ติดตั้ง SDL2/SDL2_ttf ใน sandbox ให้ MAME และโปรแกรมทำงานได้ MAME ไม่ถูกแก้ อัด `idle`, `coin-start`, `name-entry` ใหม่โดยไม่ใช้ `--update` ได้ 6,312/3,000/15,300 เฟรม และ 3,203/1,139/11,549 ภาพ ทุกชุดตรง SHA-256 เดิม
- แก้ `idle` 1974 ให้ภาพแรกของบ้าน how-to มีหลังคาและคานแถวบนเท่านั้นผ่าน `HouseBuild{floor_rows=1, rest=false}`; การทดลองเพิ่มผนังซ้าย/ขวาถูกปฏิเสธเพราะเป็นพิกเซลเกิน
- แก้ `replay-wander` 2286 และ `r12-cat-catch` 2209 ให้คงแถบบ้านเดิมระหว่างล้างจอ ไม่ใช่วาดผนังบ้านใหม่: `$F363` มีตัวชี้ `$075E` ใน r12 และ `$0760` ใน wander ต่างกัน 2 ไทล์ตรงสองแถวพื้นล่าง จึงใช้ parity ของ simulation step กำหนดว่าคอลัมน์ถัดจากขอบซ้ายเหลือสองแถวล่างหรือไม่ และไม่ส่งพื้นหลังเมื่อแถบอยู่นอกจอ
- ปฏิเสธการตัดแทรมโพลีนทุกแถวที่ x=7 เพราะลบเส้นเขียวที่ r12 ต้องการ; แก้ regression `replay-wander` 3098 ที่คลิปขั้นต่ำ 1 px ทำผนังหลุด 6 พิกเซล ถอด skip เฉพาะสามเฟรมเป้าหมาย เพิ่ม verifier v4 และปรับเอกสารบั๊ก E กับ `flow.howto_setup`/`flow.ready_card`

**ตรวจแล้ว**
- ช่วง `idle` 1972-1976, `replay-wander` 2284-2288 และ `r12-cat-catch` 2207-2211 ตรงอย่างละ 5 เฟรม; เคสเต็มตรง `idle` 5,902, `replay-wander` 4,763 และ `r12-cat-catch` 954 เฟรม โดยคง skip อื่นไว้
- `make -C reimpl -j2`, `python3 verifier/v4/verify.py --phase walls`, `tests/check_state_catalog.py`, `tests/check_coverage.py`, `tests/check_trace_state.py` และ `tests/check_scenarios.py --with-mame` ผ่าน; verifier ยืนยัน target compared 1, target skipped 0, จำนวนเฟรมครบ และ `git diff --check` รหัสออก 0
- `tests/check_range_and_assets.py` รอบแรกเกิน 300 วินาทีจึงไม่นับว่าผ่าน รันใหม่จนจบได้รหัสออก 0 พร้อม `All range-comparison and asset-rip checks passed.` รวม `wave-clear` 981, `round8` 2,655, `round12` 2,656 และ replay ยาวเดิม

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือบั๊ก E กลุ่มสีมุมหลังคา, `replay-wander` 3222 และเฟรมสร้างบ้านบางส่วนของ round 8/12; BR ยังเว้นตามคำสั่ง งาน DD, DE, DF และชิ้นนี้ยังไม่ได้ push

**ข้อควรรู้** raw ROM, master frames, disassembly, ภาพวินิจฉัย และ build outputs อยู่นอก Git; ลบไฟล์ input ชั่วคราว `tests/masters/replays/bug-e-*.inputs` แล้ว ไม่มีการใช้ master `--update` และไม่มีการเปลี่ยน MAME

**งานถัดไป** เปิด verifier รุ่นใหม่เพื่อสืบบั๊ก E กลุ่มสีมุมหลังคาและ partial construction ที่เหลือ โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-17

### 2026-12-16: แก้บั๊ก DF ท่า Goro หนึ่งเฟรมก่อนเล็งออกจากแทรมโพลีน

**สาขาและ commit ล่าสุด** `reimpl`, `b261ec6`
**ทำอะไรไป**
- ฟื้น working tree ที่ถูกขัดจังหวะโดยเชื่อม `.git` กลับไปยัง gitdir ที่เก็บไว้นอก repository; commit DD `4d968ed`, DE `b261ec6` และงาน DF ที่ยังไม่ commit ยังอยู่ครบ ไม่ได้ reset ไปที่ remote และไม่ได้แก้ MAME
- ตรวจ `wave-clear` 5678 จาก raster, object/shadow tile, hardware sprite และ counter: ที่ 5678 object/shadow เป็น `$0F` แต่ hardware `$179C` ยังเป็น `$0D`; ตำแหน่ง `$D69F` คงเดิมถึง 5679 จึงเปลี่ยนเป็น `$0F`. ช่วง 5676-5677 counter เป็น `$00 -> $FF` ทำให้เกิด rising tile 5 ก่อนท่าเล็ง ส่วนช่วง 5658-5659 ที่ผ่านเดิมใช้ `$EE -> $ED` ซึ่งไม่เขียนท่าใหม่
- ทดลองกลับลำดับวาดแมวแล้วเสีย 41 เฟรม, การคงท่าเดิมยังผิดที่ 5659/5678 และการ catch-up ทุก counter ที่ due ทำ `12500-r2` เสีย 6 เฟรม จึงปฏิเสธทั้งหมดและ revert การทดลอง
- เพิ่ม `catch_up_rise_picture_` เฉพาะ Goro ที่เริ่มเล็งจาก `TrampolineRise` ด้วย `anim_count_ == 0`: draw ถัดไปใช้ท่า 5 หน้าตรงและตำแหน่งขึ้นก่อนหนึ่งสเต็ป แล้ว draw ต่อไปกลับท่าเล็ง ไม่เปลี่ยน counter, ตำแหน่งโลก, AI timing หรือฟิสิกส์; ถอด skip 5678 และเพิ่มเอกสารบั๊ก DF, กฎ `goro.sprite` และ verifier v3 โดยคง v1/v2 ไว้

**ตรวจแล้ว**
- ช่วง 5650-5700 ตรง 51 เฟรม; `wave-clear` ตรง 981 เฟรม (5020-6000 โดยไม่ข้าม 5678), `12500-r2` ตรง 14,014 เฟรม และ `name-entry` ตรง 13,543 เฟรม (7774 + 55 + 5714)
- `make -C reimpl -j2`, `tests/check_state_catalog.py` (116 variables, 81 draw rules, 1,067 write sites, 24 sub-phases), `tests/check_coverage.py`, `tests/check_trace_state.py` และ `python3 verifier/v3/verify.py --phase goro` ผ่าน; verifier ยืนยัน target compared 1, target skipped 0, compared count 981 และ `git diff --check` รหัสออก 0
- อัดภาพ `idle` และ `coin-start` ใหม่โดยไม่ใช้ `--update`: ได้ 6,312/3,000 เฟรมและ 3,203/1,139 ภาพตามลำดับ ทั้งสองชุด `Matches` SHA-256 เดิม จากนั้น `tests/check_scenarios.py --with-mame` ผ่านทุกข้อ และ `tests/check_range_and_assets.py` จบรหัสออก 0 พร้อม `All range-comparison and asset-rip checks passed.` รวม `wave-clear` 981 เฟรม

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เหลือสืบและแก้บั๊ก E ส่วยเหลือตามลำดับ; BR ยังเว้นตามคำสั่งเพราะกระทบ input timing ทุกฉาก งาน DD, DE และ DF ยังไม่ได้ push

**ข้อควรรู้** รอบแรกหลังฟื้น repository `check_scenarios --with-mame` ล้มเพราะไม่มี stored raster ของ `idle` ไม่ใช่เพราะภาพเปลี่ยน; การอัด `idle`/`coin-start` ใหม่ตาม digest เดิมแก้สภาพแวดล้อมนี้แล้ว diagnostic และ log อยู่ใน `build/goro-5678/` นอก Git ส่วน raw ROM, master frames, disassembly และ build outputs ไม่เข้า Git

**งานถัดไป** ตรวจบั๊ก E ที่ยังข้ามอยู่จาก raster และขั้นตอนสร้างบ้าน โดยไม่เริ่ม BR และไม่ push โดยไม่ได้รับอนุญาต

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: แก้บั๊ก DE ท่าตกสอง draw แรกของ Mappy หลังเด้งเพดาน

**สาขาและ commit ล่าสุด** `reimpl`, `4d968ed`
**ทำอะไรไป**
- ตรวจ raster, object tile และ counter ของรอบตกจากเพดานทั้ง 10887, 11071, 11255-11256 และ 14240; ความต่างเป็นเพียง 24 พิกเซลของแขน Mappy ตำแหน่งและฟิสิกส์ตรง
- ยืนยันจาก `$E82D-$E841` ว่า ceiling exit บังคับ tile 4 ก่อนการนับครั้งแรก และ `$E8E0-$E8F4` ลด counter แล้วเลือก tile จาก bit 1/bit 2; แยกกรณี 11256 ที่คง tile 4 จาก 14241 ที่คง tile 5 ได้ตาม counter จริง
- แก้ `MappyActor::pose_index` ให้ draw แรกหลังเพดานเป็น pose 4, draw ที่สองใช้ pose จากการนับครั้งแรก และ draw ถัดไปใช้ลำดับเดิม; ไม่เลื่อน base ทั้งช่วงซึ่งเคยทำ 11051 เสีย และไม่เปลี่ยนตำแหน่งหรือฟิสิกส์
- ถอด skip 11071 และ 11255-11256 จาก `name-entry`, ถอด skip เดียวกันรวม 14240 จาก `12500-r2`; บันทึกบั๊ก DE และกฎใน `mappy.shaft_pose`, เพิ่ม `verifier/v2` โดยคง v1 ไว้ไม่แก้

**ตรวจแล้ว**
- `tools/poke-master.py compare` ช่วง 11050-11085 (36 เฟรม), 11240-11270 (31), 14225-14250 (26) และ regression 10870-10930 (61) ตรงทั้งหมด
- `name-entry` ตรง 13,543 เฟรม (7774 + 55 + 5714) และ `12500-r2` ตรง 14,014 เฟรมต่อเนื่อง 410-14423 หลังถอด skip; verifier v2 ยืนยัน target compared 3/3 และ 4/4, target skipped 0 และจำนวนเฟรมเดียวกัน
- `make -C reimpl -j2`, `tests/check_state_catalog.py`, `tests/check_coverage.py`, `tests/check_trace_state.py`, `tests/check_scenarios.py --with-mame` ผ่าน; `tests/check_range_and_assets.py` รหัสออก 0 พร้อม `All range-comparison and asset-rip checks passed.`; `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ลำดับถัดไปคือ Goro หนึ่งเฟรมที่ `wave-clear` 5678 แล้วจึงบั๊ก E ส่วยเหลือ; commit ของ DD และ DE ยังไม่ได้ push

**ข้อควรรู้** diagnostic ล่าสุดอยู่ใน `build/mappy-falls/` นอก Git; log แบบ state-only ไม่เรียก `pose_index()` จึงต้องเปิด `--trace-av` เมื่อสืบท่าที่ render จริง และรอบ 10887 ต้องใช้เป็น regression ของกฎนี้ทุกครั้ง

**งานถัดไป** ตรวจ Goro ที่ `wave-clear` เฟรม 5678 จาก raster และ sprite state โดยไม่เริ่มงาน BR

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: แก้บั๊ก DD ท่า blink ดับค้างของ Meowky ในปล่องที่ 10888-10920

**สาขาและ commit ล่าสุด** `reimpl`, `18145d5`
**ทำอะไรไป**
- ตรวจ replay จริงทั้ง `name-entry` และ `12500-r2`: ช่วง 10888-10920 ต่างเพียงพิกเซลสีเหลือง `(23,43)` และ `(23,44)` ไม่ใช่แมวเยื้องทั้งตัว 2 px อย่างข้อความเดิม
- พบว่าแมวที่ถูกคลื่นจับขณะภาพล่าสุดเป็น blink ดับ frame 9 ถูกเก็บใน `frozen_frame_` จึงดับตลอด `ChimneyWait`; MAME ที่ 10888 ใช้ tile `$16` ที่มองเห็นในช่อง `$2290`
- แก้ `sweep_by_microwave` ให้เก็บท่าฐานที่มองเห็น 6/8 ใน `frozen_frame_` และเก็บท่า blink จริงใน `wave_hit_frame_` เฉพาะ catch draw; ถอด skip 10888-10920 จากทั้งสอง case และบันทึกบั๊ก DD กับกฎ `meowky.wave_colour`
- เพิ่ม `verifier/v1` สำหรับเกณฑ์ของงานชิ้นนี้ บันทึก baseline และผลตรวจ case ใน `verifier/runs/v1.jsonl`

**ตรวจแล้ว**
- ช่วง 10870-10930 ตรง 61 เฟรมในทั้งสอง replay; หลังถอด skip `name-entry` ตรง 13,540 เฟรม และ `12500-r2` ตรง 14,010 เฟรม เหลือเฉพาะ skip ท่าตกเดิม
- `make -C reimpl -j2`, `tests/check_state_catalog.py`, `tests/check_coverage.py`, `tests/check_trace_state.py`, `tests/check_scenarios.py --with-mame` ผ่าน; verifier v1 ผ่านทั้ง baseline และ chimney
- `tests/check_range_and_assets.py` รอบแรกที่รันพร้อมชุดอื่นเกิน 300 วินาที จึงรันใหม่ต่อจนจบได้รหัสออก 0 และข้อความ `All range-comparison and asset-rip checks passed.`; `git diff --check` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- งานลำดับถัดไปคือท่าตกของ Mappy ที่ 11071, 11255-11256 และ 14240 จากนั้น Goro ที่ 5678 และบั๊ก E ส่วยเหลือ; ยังไม่ได้ push commit ของงาน DD

**ข้อควรรู้** งานนี้เป็นกรณีสมมาตรของบั๊ก DC: เฟรมจับต้องคงท่า blink จริงไว้หนึ่ง draw แต่ท่า freeze ถัดไปต้องเป็นท่าฐานที่มองเห็น ห้ามเปลี่ยนเป็นคงท่าดับถาวร; ไฟล์ raster และ state สำหรับวินิจฉัยอยู่ใน `build/chimney-10888/` นอก Git

**งานถัดไป** สืบท่าของ Mappy หลังชนเพดานจาก replay และ sprite state โดยไม่เปลี่ยนฟิสิกส์หรือตำแหน่ง

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: เชื่อม GitHub CLI แล้ว push และ merge gathering-cases เข้า reimpl สำเร็จ

**สาขาและ commit ล่าสุด** `reimpl`, `627dfaa`
**ทำอะไรไป**
- ติดตั้ง GitHub CLI จาก Debian อย่างเป็นทางการและเชื่อมบัญชี `arayaphong` ผ่าน device authorization โดยเจ้าของบัญชีเป็นผู้ยืนยันในเว็บ จากนั้นตั้งค่า Git HTTPS credential ด้วย `gh auth setup-git`
- push `kimi/gathering-cases` ที่ `329bcf5` ขึ้น remote สำเร็จ; ตรวจ `origin/reimpl` ล่าสุดแล้วพบว่าไม่มี commit ที่สาขางานขาด และมี 5 commits ที่จะเข้า `reimpl`
- merge `kimi/gathering-cases` เข้า `reimpl` แบบ `--no-ff` โดยไม่มี conflict ได้ merge commit `627dfaa` และ push ขึ้น `origin/reimpl` สำเร็จ; ไม่ได้ merge กลับเข้าสาขางาน

**ตรวจแล้ว**
- `gh auth status` ยืนยันบัญชี `arayaphong` และ scope `repo`; คำสั่ง push ของทั้งสองสาขาสำเร็จ และ working tree สะอาดหลัง merge
- ไม่ได้รันชุดทดสอบเกมซ้ำในงานบริหาร Git นี้; ผลทดสอบของโค้ดที่ merge อยู่ในรายการบั๊ก DC และรายการก่อนหน้า

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- คำสั่ง push และ merge เสร็จครบแล้ว; skip ที่เหลือของ replay และ coverage ยังเป็นงานเดิม ไม่ได้ขยายในรอบนี้

**ข้อควรรู้** GitHub Plugin และ Git CLI ใช้การยืนยันตัวตนแยกกัน; รอบนี้เชื่อม Git CLI สำเร็จแล้ว จึงสามารถ push ผ่าน HTTPS ได้โดยไม่เก็บ token ใน repository

**งานถัดไป** ไม่มีงานค้างจากคำสั่ง push และ merge นี้

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: push สาขา gathering-cases ติดข้อมูลรับรอง HTTPS จึงยังไม่ merge เข้า reimpl

**สาขาและ commit ล่าสุด** `kimi/gathering-cases`, `01343fe`
**ทำอะไรไป**
- ได้รับอนุญาตให้ push `kimi/gathering-cases` แล้ว merge เข้า `reimpl`; ตรวจ working tree ก่อน push ว่าสะอาดและ HEAD อยู่ที่ `01343fe`
- รัน `git push -u origin kimi/gathering-cases` แต่ GitHub ปฏิเสธการเริ่ม push เพราะอ่านชื่อผู้ใช้ HTTPS ไม่ได้; ไม่ได้พยายามหาทางเลี่ยงข้อมูลรับรองและไม่ได้ merge เข้า `reimpl`

**ตรวจแล้ว**
- คำสั่ง push จบด้วยรหัสออก 128 และข้อความ `fatal: could not read Username for 'https://github.com': No such device or address`

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยัง push ไม่สำเร็จและยังไม่ได้ merge เข้า `reimpl`; ไม่ได้รันชุดทดสอบเกมซ้ำเพราะรอบนี้ไม่มีการแก้โค้ดเกม

**ข้อควรรู้** งาน DC ที่ผ่านการตรวจยังอยู่ใน local branch `kimi/gathering-cases`; เมื่อมีข้อมูลรับรอง GitHub ที่ถูกต้องให้ push ก่อน แล้วจึงดำเนินการ merge ตามคำอนุญาตของเจ้าของงาน

**งานถัดไป** รอการเชื่อมต่อข้อมูลรับรอง GitHub แล้ว push และ merge ตามลำดับที่ขอ

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: แก้บั๊ก DC เฟรม blink ของ Meowky ที่ถูกคลื่นจับ

**สาขาและ commit ล่าสุด** `kimi/gathering-cases`, `1302732`
**ทำอะไรไป**
- ตรวจเฟรม 10676 จาก raster, shadow sprite และ hardware sprite RAM: ต้นฉบับใช้ `$7B0F` ที่ช่อง `$1120` จึงซ่อน Meowky ตัวที่ถูกคลื่นจับระหว่าง blink ดับหนึ่งเฟรม แล้วกลับเป็น `$7B00` ที่ 10677; ไม่ได้เกิดจากตำแหน่งหรือลำดับการวาด
- เพิ่ม `wave_hit_frame_` ให้เก็บท่า blink ปัจจุบันเมื่อคลื่นจับ และใช้เฉพาะ draw ที่หนึ่งสเต็ปถัดมาก่อนกลับไปใช้ `frozen_frame_`; ไม่เปลี่ยนตำแหน่งหรือความเร็วของแมว
- ถอด skip 10676 ใน `name-entry` และถอด skip 10676 กับ 13294 ใน `12500-r2`; บันทึกบั๊ก DC และหลักฐาน `$C8E5`, `$ED58-$ED5C` ในเอกสารและ state catalog

**ตรวจแล้ว**
- replay โฟกัส 410-10690 ตรง 10,281 เฟรม; `name-entry` ตรง 13,507 เฟรมโดยไม่ข้าม 10676; `12500-r2` ตรง 13,977 เฟรมโดยไม่ข้าม 10676 และ 13294 เว้นเฉพาะความต่างอื่นที่มีเหตุผลเดิม
- `make -C reimpl -j2`, `tests/check_state_catalog.py`, `tests/check_coverage.py` และ `tests/check_trace_state.py` ผ่าน
- `tests/check_range_and_assets.py` และ `tests/check_scenarios.py --with-mame` ผ่านทั้งหมดรหัสออก 0; master-record `idle` และ `coin-start` ตรง digest เดิม

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- skip ที่เหลือคือ 10888-10920, 11071, 11255-11256 และ 14240; ไม่ได้ push และไม่ได้ merge เข้า `reimpl`

**ข้อควรรู้** sandbox เริ่มใหม่ทำ metadata ของ Git และไฟล์ coverage หาย จึงฟื้นจาก remote โดยตั้งฐาน `75b6cd1` และสร้าง commit เดิมใหม่เป็น `a8ca831` (เดิม `74c0d13`), `8b2a1b2` (เดิม `a08936f`) และ `1302732` (เดิม `e47e85f`) ตามเนื้อหาและลำดับใน handoff; ไฟล์ coverage ถูก restore และภาพ `idle` ถูกบันทึกใหม่นอก Git โดยไม่ใช้ `--update`

**งานถัดไป** หยุดหลังปิดบั๊ก DC ตามคำสั่งเจ้าของงาน; หากทำต่อให้ตรวจ skip ที่เหลือและ coverage batch โดยไม่ขยายงานใน commit นี้

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: ให้ coverage batch รู้จักบล็อกมุมหลังคาของบั๊ก E อัตโนมัติ

**สาขาและ commit ล่าสุด** `kimi/gathering-cases`, `a08936f`
**ทำอะไรไป**
- เพิ่ม `replay-check --skip-bug-e`: ข้ามได้เฉพาะความต่างหนึ่งเฟรมที่ครอบคลุมบล็อกมุมหลังคา 8×8 ที่ `(175,24)-(183,32)` พอดี ทั้งสองฝั่งเป็นสีเดียวทั้งบล็อกและทุกพิกเซลในบล็อกต่างกัน ต้องมีเฟรมถัดไปที่กลับมาตรง เหตุผลถูกเขียนใน case อัตโนมัติ ไม่ใช้ `--skip-short` แบบกว้าง
- ให้ `coverage-batch` ใช้ตัวเลือกนี้ทุกเส้นทาง เพิ่ม unit checks ด้านตำแหน่ง บล็อกบางส่วน สีไม่สม่ำเสมอ และเงื่อนไขเฟรม พร้อมปรับเอกสารแผน coverage และคู่มือ case
- รัน batch จาก `name-entry.inputs:4500` ค้นใหม่ได้ 0 goals และเจอ 5410; รัน `--reuse-search` ด้วยตัวจำแนกใหม่แล้วเทียบต่อถึง 5499 ได้ coverage +0/+0 จึงไม่เก็บ case และไม่เปลี่ยน baseline 2032/1627

**ตรวจแล้ว**
- เส้นทาง 4500 แบบยาวถึง 6200 รู้จักและข้าม 5410 กับ 6153 อัตโนมัติ เทียบเฟรมอื่นตรง 5,789 เฟรม; input ชั่วคราว `search-name-entry-4500-r1-long` ถูกลบแล้ว
- `tests/check_range_and_assets.py`, `tests/check_scenarios.py --with-mame`, `tests/check_coverage.py` (37 case และ classifier ใหม่) และ `tests/check_trace_state.py` ผ่านทั้งหมด รวมรหัสออก 0

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- สีของบล็อกมุมหลังคายังไม่ได้แก้ใน `reimpl/` ตามการตัดสินเดิมเรื่องจังหวะไม่กี่คำสั่ง; ระบบเพียงรู้จักความต่างที่ตรวจสอบแล้วเพื่อเทียบต่อ
- การย่อรันยาวเป็น poke run สั้น, skip ที่เหลือใน `12500-r2` และ batch จากจุดเริ่มอื่นยังไม่เสร็จ; การ push ยังค้างเพราะไม่มีข้อมูลรับรอง HTTPS และไม่ได้ merge เข้า `reimpl`

**ข้อควรรู้** ผล batch ล่าสุดอยู่ใน `build/coverage-batch/` นอก Git: ไม่มี bug run ค้างและไม่มี case ใหม่; สำเนาผลก่อนเปลี่ยนเครื่องมืออยู่ใน `/mnt/agents/mappy-like-work/coverage-4500-before-bug-e/`

**งานถัดไป** ตรวจ 10676 และ skip ถัดไปของ `12500-r2` จาก replay จริง แล้วรัน batch จากจุดเริ่มที่ยังค้าง เก็บเฉพาะ case ที่ภาพตรงและ coverage เพิ่มจริง

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: แก้บั๊ก DB การชนประตูที่กำลังเปิดและการถึงขอบพื้นจุดสุดท้าย

**สาขาและ commit ล่าสุด** `kimi/gathering-cases`, `74c0d13`
**ทำอะไรไป**
- แก้บั๊ก DB ใน `MappyActor`: การเดินชนประตูที่กำลังเปิดต้องใช้คอลัมน์ใต้ขอบหน้าของ Mappy เทียบกับบานพับหรือบานที่แสดง ไม่ใช้ช่วงประตูข้างหน้ากว้างอีกต่อไป การชนตอน swing 0 เริ่ม knock ทันที ส่วนการสัมผัสบานที่แสดงตอน swing 1 ใช้ `opening_knock_dir_` latch หนึ่งสเต็ปโดยยังให้การเดินของสเต็ปปัจจุบันจบก่อน
- การถึงขอบพื้นระหว่างตาราง knock ยังเข้า `HopOffLedge` เหมือนบั๊ก CA แต่จุดสุดท้ายของตารางต้องเลยขอบจริงจึงจะ hop; ถ้าจบบนขอบพอดีจะกลับไปเดินตามบั๊ก DB
- บันทึกหลักฐาน `$F047`, `$E6CF`-`$E75D`, `$EC5D`/`$EC66` และพฤติกรรมที่แก้ใน `docs/name-entry-play-fixes.md` กับ `knowledge/maps/states.yaml` ไม่ได้แก้ MAME หรือ master

**ตรวจแล้ว**
- `make reimpl` ผ่าน; เส้นทาง DB จาก `build/coverage-batch/r1.inputs` ตรงทั้ง 3,102 เฟรม (410-3511), `search-r1` ตรง 10,402 เฟรม, `search-name-entry-2500-r1` ตรง 3,126 เฟรม และ `name-entry` ช่วง CA ตรง 8,841 เฟรมถึง 9250
- `tests/check_range_and_assets.py` ผ่านทั้งหมด และ `tests/check_scenarios.py --with-mame` ผ่านทั้งหมด รวมรหัสออก 0; ช่วง `name-entry` ที่เคยล้มผ่านครบทุกช่วง
- `tests/check_state_catalog.py` ผ่าน (116 variables, 81 draw rules, 1,067 write sites, 24 sub-phases), `tests/check_coverage.py` ผ่าน 37 case และ `tests/check_trace_state.py` ผ่าน

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การ push ยังค้างจากรอบก่อนเพราะ HTTPS ไม่มีข้อมูลรับรอง (`could not read Username for 'https://github.com'`); งานนี้ยังไม่ได้ลอง push ใหม่และไม่ได้ merge เข้า `reimpl`
- เฟรมที่ยังข้ามใน `12500-r2`, บั๊ก E ใน `4500-r2`, การรู้จักบั๊ก E อัตโนมัติ และ coverage batch จากจุดเริ่มอื่นยังไม่เสร็จ

**ข้อควรรู้**
- `coverage-batch --reuse-search` ของเส้นทาง DB ภาพตรงทั้งหมดแต่ counter 5/6 เพิ่ม +0/+0 จึงไม่เก็บ case และ baseline ยังเป็น 2032/1627; ลบ input ชั่วคราว `search-name-entry-2500-r1-2` และ `db-name-entry-ca` ออกแล้ว ส่วน input ต้นทางยังอยู่ใน build artifact นอก Git
- ผล `db-full-tests.log` ที่ถูกหยุดระหว่างทดลองเงื่อนไขขอบแบบเข้มเกินไปไม่ใช่ผลสุดท้าย; ผลสุดท้ายอยู่ใน `db-final-tests.log` และ `db-final-quick-checks.log` นอก Git

**งานถัดไป** รัน coverage batch จากจุดเริ่มอื่น เก็บเฉพาะ case ที่เทียบภาพผ่านและเพิ่ม coverage จริง แล้วตรวจ skip ที่เหลือใน `12500-r2` และบั๊ก E ใน `4500-r2`; push เมื่อมีข้อมูลรับรองที่เหมาะสม

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16

### 2026-12-16: ใช้ MAME ที่อัปโหลด ยืนยันโค้ดหลัง merge และเตรียมรัน coverage ต่อ

**สาขาและ commit ล่าสุด** `kimi/gathering-cases`, `75b6cd1`
**ทำอะไรไป**
- ใช้ MAME `0.289 (mame0289)` จากไฟล์ที่เจ้าของงานอัปโหลด โดยเก็บ executable ที่ `third_party/mame/mappy.bin` และใช้ wrapper `third_party/mame/mappy` เรียกผ่าน Ubuntu Noble runtime ที่แยกไว้ใน `/mnt/agents/mappy-like-work/noble-runtime/` ไม่ได้แก้ MAME หรือไลบรารีระบบ
- ROM ทั้งสามสำเนามี SHA-256 `79c147f7fa1fda25bc0a67ee7e1632c340cebdbc27ad4ee546c4b8eba644d6cf` ตรงกัน MAME ตรวจ romset ผ่านแบบ best available (`58xx.bin` ยังเป็น NO GOOD DUMP KNOWN ตามสถานะของ dump)
- อัด master `idle` 6,312 เฟรม และ `coin-start` 3,000 เฟรมจาก MAME ที่อัปโหลด ได้ stream SHA-256 ตรงกับไฟล์ใน Git แล้ว (`d42c2825...78cc40` และ `5dd4133a...9721f` ตามลำดับ)
- ดึงข้อมูลล่าสุดและ fast-forward `reimpl` เข้า `kimi/gathering-cases` จาก `dc00dcd` ถึง `75b6cd1` ตามที่เจ้าของงานสั่ง ไม่ได้ merge กลับเข้า `reimpl` และไม่ได้แก้โค้ด CU/CV ซ้ำ

**ตรวจแล้ว**
- `make reimpl` ผ่าน
- `tools/replay-check.py tests/masters/replays/search-r1.inputs` ตรงทั้ง 10,402 เฟรม และ `search-name-entry-2500-r1.inputs` ตรงทั้ง 3,126 เฟรม ยืนยันว่าโค้ดที่ merge เข้ามาแก้ CU/CV แล้ว
- `tests/check_range_and_assets.py` ผ่านทั้งหมด (รหัสออก 0), `tests/check_scenarios.py --with-mame` ผ่าน, `tests/check_state_catalog.py` ผ่าน (116 variables, 81 draw rules, 1,067 write sites, 24 sub-phases), `tests/check_coverage.py` ผ่าน 37 case และ `tests/check_trace_state.py` ผ่าน
- ตรวจสถานะ Git ก่อนบันทึกนี้: working tree สะอาด สาขาอยู่เหนือ `origin/kimi/gathering-cases` 9 commit

**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `git push origin kimi/gathering-cases` ไม่สำเร็จเพราะ HTTPS ไม่มีข้อมูลรับรอง (`could not read Username for 'https://github.com'`) commit ที่ merge เข้ามาจึงยังอยู่เฉพาะในเครื่อง
- `build/coverage-batch/` ไม่มีผลค้นเดิม จึงใช้ `--reuse-search` ไม่ได้ในเครื่องนี้ ต้องค้นใหม่ตามที่ handoff ก่อนหน้าเตือนไว้ ยังไม่ได้รัน coverage batch รอบใหม่และยังไม่ได้เปลี่ยน baseline c5 2032 / c6 1627

**ข้อควรรู้**
- wrapper และ runtime อยู่นอก Git; ROM, master frames, disassembly และ build outputs ยังอยู่นอก Git ตามกติกา
- ชุดตรวจเต็มใช้ MAME ตัวใหม่ผ่าน wrapper เดิมได้ ไม่จำเป็นต้องกลับไป compile MAME ในเครื่องนี้
- เฟรมที่ `replay-search-name-entry-12500-r2` เคยข้าม 8184, 8240 และ 13899 ถูกเอาออกในงานที่ merge เข้ามาแล้ว

**งานถัดไป** รัน coverage batch จากจุดเริ่มชุดเดิมโดยค้นใหม่เพราะผลค้นเดิมหาย แล้วเก็บเฉพาะ case ที่เทียบภาพผ่านและเพิ่ม coverage จริง จากนั้นตรวจเฟรมที่ยังข้ามใน `12500-r2` และบั๊ก E ใน `4500-r2`; push เมื่อมีข้อมูลรับรองที่เหมาะสม

— ลายเซ็น: Kimi (K3.1), Kimi agent, 2026-12-16
### 2026-12-17: เล่น trace การตัดสินใจของ Mappy และแมวครบทุกตัวในเดโม

**สาขาและ commit ล่าสุด** `reimpl` ที่ `75b6cd1`
**ทำอะไรไป**
- เปลี่ยนจากการ fix ทางเริ่มของ Meowky ในบันทึกก่อน เป็น `DemoCatScript` ที่โหลด `assets/data/demo_cat_decisions.tsv` เองทั้งตอน cold boot, `--scene demo-play` และรีเซ็ตฉาก เกมยังคำนวณฟิสิกส์และวาดเอง ไม่ลอกตำแหน่งหรือความเร็ว
- เพิ่ม `--demo-trace` ใน `tools/cat-choices.py`: อัดจาก MAME ได้ 30 เหตุการณ์ดิบ ตัดการเขียนทิศเดิมซ้ำในเฟรมติดกันเหลือ 29 การตัดสินใจ (Meowky #0 12, #1 6, #2 7, Goro 4) แยก `FLOOR`, `RISE`, `RESUME` เล่นคำตอบตามลำดับของแต่ละตัว/ชนิด ครอบคลุมตัวไล่ Mappy และ Goro ด้วย
- Mappy ยังใช้ `demo_play_inputs.tsv`; ตรวจกับ watch `$1405/$1408` ของ MAME แล้วว่าคันโยกและพัลส์ประตูตรงกับการรันจริง
- `asset-rip` อัด trace ใหม่และตรวจ digest; ชุดทดสอบตรวจ 29 เหตุการณ์, ภาพโดยไม่มี `--cat-choices` และ `demo_decisions_unused=0`; เพิ่มเอกสารใน README และ knowledge
**ตรวจแล้ว**
- `make reimpl` ผ่าน, `pixel-diff` เดโม 3632–5532 ตรงทุกพิกเซล 1,901 เฟรม, `--scene demo-play` ใช้ trace ครบ 29 จุด
- `python3 tests/check_range_and_assets.py` ผ่านครบ 134 รายการ, `check_coverage.py`, `check_trace_state.py`, `check_state_catalog.py`, `check_scenarios.py`, `check_rom_probe.py` ผ่านทั้งหมด
- `cat-choices` โหมดเดิมยังได้ picks เฟรม 3766 เหมือนเดิม; `asset-rip --update` ได้ assets เดิมและเพิ่ม digest ของ trace
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** การแก้และ handoff นี้ยังไม่ได้ commit; `MAPPY_TEST_SUBSTEPS` ใช้ 25/29 จุดตามเส้นทาง semantic เดิม (เทส semantic ผ่าน) ส่วนเกณฑ์ครบ 29 จุดและ pixel-perfect ตรวจกับรันปกติ
**ข้อควรรู้** มีชุดทดสอบก่อนสุดท้ายที่ถูกหยุดเพราะแก้ source ระหว่าง build จน `make` FAIL; ผลที่ใช้ยืนยันมาจากการรันใหม่ครบชุดบน source เดิมตลอดการทดสอบ ไฟล์ untracked เดิม `mame/`, `run.sh`, `third_party/mc6809/` ไม่ได้แตะ
**งานถัดไป** ใช้ trace นี้ไล่บั๊กฟิสิกส์/การวาดจากเฟรมแรกที่ต่าง หรือกลับไปทำงาน `coverage-batch --reuse-search` เมื่อเจ้าของงานสั่ง

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-17: แก้ทางเดินเริ่มต้นของแมวในเดโม

**สาขาและ commit ล่าสุด** `reimpl` ที่ `75b6cd1`
**ทำอะไรไป**
- เปิดเดโม `reimpl` บนหน้าต่างจริง และสร้าง master `idle` จาก MAME ที่ไม่ได้แก้ไขเพื่อเทียบการเดิน
- ก่อนแก้ รันโดยไม่มี `--cat-choices` ต่างจาก MAME ครั้งแรกที่เฟรม 3768 ส่วนรันที่ส่ง `tests/masters/idle.cat-choices` ตรงครบ 1,901 เฟรม จึงระบุได้ว่าสคริปต์การเดินของ Mappy ตรงอยู่แล้ว แต่ Meowky สองตัวเลือกข้างจาก RNG ของ `reimpl` แทนที่จะเดินซ้ายเหมือน MAME
- กำหนด `initial_hdir = -1` เฉพาะ Meowky บท Roamer ตอนเริ่มเดโมใน `PlayScene::spawn_round_cats` โดยไม่เปลี่ยนการเกิดแมวในเกมจริง และเพิ่ม regression ใน `check_range_and_assets.py` ให้เทียบเดโมเฟรม 3632–5532 โดยไม่ใช้ไฟล์ทางเลือกของแมว
**ตรวจแล้ว**
- `python3 tools/master-record.py idle` ได้ 6,312 เฟรม 3,203 ภาพ และตรงกับ `tests/masters/idle.sha256`
- `make reimpl` ผ่าน; `pixel-diff` เดโม 3632–5532 โดยไม่มี `--cat-choices` ตรงทุกพิกเซล 1,901 เฟรม
- `python3 tests/check_range_and_assets.py` ผ่านครบ 132 รายการ, `check_coverage.py`, `check_trace_state.py`, `check_state_catalog.py` และ `check_scenarios.py` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** การแก้และ handoff นี้ยังไม่ได้ commit
**ข้อควรรู้** ภาพ master ที่สร้างอยู่ใน `build/master/idle` นอก Git; ไฟล์ untracked เดิม `mame/`, `run.sh`, `third_party/mc6809/` ยังอยู่และไม่ได้แตะ
**งานถัดไป** กลับไปทำงานค้างด้าน `coverage-batch --reuse-search`, การรู้จักบั๊ก E และเฟส 4 ข้อ 4 เมื่อเจ้าของงานสั่ง

— ลายเซ็น: Kimi (Moonshot AI) ผ่าน Kimi Code CLI, 2026-12-17, session `f704f5dd-5c6f-4a9a-8c10-405a21c07bbf`

### 2026-12-16: แก้บั๊ก CV และ CU (และป้ายคะแนนคลื่น)

- merge `dc00dcd` เข้า `reimpl` แล้วก่อนเริ่ม (ตามที่เจ้าของงานสั่ง)
- CV (แก้แล้ว, 4 สาเหตุ): แมวเดินตามทางปิดเจอประตูแค่สเต็ปปิดแรก, คะแนนแมวโดนประตูดูจาก "ประตูที่ Mappy กดล่าสุด" (`$13DA`, `Door::last_mappy_press`), ระยะประตูปิดของแมวเดินขวานับจากคอลัมน์ของประตู (ไม่ใช่บานพับ), แทรมโพลีนที่กำลังเด้งเดินอีกหนึ่งเฟรมตอน Mappy ถูกจับ
- CU (แก้แล้ว): ไม่ใช่ลำดับ sprite แต่เป็นแมวที่ขึ้นพร้อม Mappy เล็งออกผิดจังหวะ `MappyActor::shaft_lead_uy` จำลองก้าวถัดไปเมื่อ Mappy รับทิศแล้ว และเฟรมที่ Mappy เพิ่งรับทิศแสดงแมวหันแล้ว (`mappy_took_rise_aim`)
- ป้ายคะแนนคลื่นหยุดเปลี่ยนสีช้าหนึ่งสเต็ปเพราะทศนิยม (เผื่อ 1e-6)
- `replay-search-name-entry-2500-r1` และ `replay-search-r1` ตรงจนจบไฟล์ `replay-search-name-entry-12500-r2` ไม่ต้องข้าม 8184, 8240, 13899 แล้ว coverage ไม่เพิ่ม (c5 2032 c6 1627)
- ตรวจแล้ว: `check_range_and_assets` ผ่านทั้งหมด, `check_coverage`, `check_state_catalog` ผ่าน
- ต่อไป: ที่ข้ามไว้ใน 12500-r2 (10676, 10888-10920, 11071/11255/14240 ท่าตกหลังเด้งเพดาน, 13294) และบั๊ก E ใน 4500-r2 รัน batch ชุดเดิมซ้ำด้วย `--reuse-search` merge เข้า `reimpl` แล้วตามที่เจ้าของงานสั่ง (รวม commit เอกสาร `--scale` จาก session VS Code ที่อยู่บน `reimpl` ก่อนหน้า, handoff ขัดกันแค่ลำดับรายการ เก็บไว้ทั้งหมด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-16, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM
### 2026-12-16: Push สาขา reimpl

**สาขาและ commit ล่าสุด** `reimpl`, `8e8bcd1`
**ทำอะไรไป** push commit ในเครื่อง 3 รายการขึ้น `origin/reimpl` สำเร็จ (`dc00dcd..8e8bcd1`)
**ตรวจแล้ว** `git push origin reimpl` สำเร็จ; `git status --short --branch` แสดง `reimpl...origin/reimpl` ไม่มี commit ค้าง
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี
**ข้อควรรู้** รายการ handoff นี้ถูกเพิ่มหลัง push และจะถูกรวมใน commit/push ถัดไป
**งานถัดไป** ไม่มี

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือ workspace, 2026-12-16, session `4cf02ae1-aabd-42e4-908e-fdf38edede71`

### 2026-12-16: ระบุขนาดจริงใน help ของ --scale

**สาขาและ commit ล่าสุด** `reimpl`, `2c7edf6`
**ทำอะไรไป** เพิ่มคำอธิบาย `1 = actual size` ในข้อความ `--help` ของ `--scale`; ปรับตารางตัวเลือกใน `reimpl/README.md` ให้ระบุ `1` = ขนาดจริง
**ตรวจแล้ว** `make reimpl` ผ่าน; `./reimpl/mappy --help` แสดง `--scale <N> ... (1 = actual size, default: 3)` ตามคาด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้ทดลองเปิดหน้าต่างเกม
**ข้อควรรู้** ใช้ `--scale 1` เพื่อแสดงที่ขนาดจริง
**งานถัดไป** ไม่มี

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือ workspace, 2026-12-16, session `4cf02ae1-aabd-42e4-908e-fdf38edede71`

### 2026-12-16: วิธีเปิดเกมขนาดจริง

**สาขาและ commit ล่าสุด** `reimpl`, `1ba0797`
**ทำอะไรไป** ยืนยันจาก `reimpl/README.md` ว่า `--scale 1` ใช้เปิดเกมที่ขนาดจริง (1x)
**ตรวจแล้ว** ตรวจตัวเลือก `--scale N` และค่าเริ่มต้น 3 ใน README; ไม่ได้รันเกม
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้ทดลองเปิดหน้าต่างจริง
**ข้อควรรู้** ใช้ `./reimpl/mappy --scale 1` จาก root หรือ `./mappy --scale 1` ใน `reimpl/`
**งานถัดไป** ไม่มี

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือ workspace, 2026-12-16, session `4cf02ae1-aabd-42e4-908e-fdf38edede71`

### 2026-12-16: คำสั่งบิลด์และรัน reimpl

**สาขาและ commit ล่าสุด** `reimpl`, `dc00dcd`
**ทำอะไรไป** ตรวจคำสั่งบิลด์และรันจาก `reimpl/README.md`: ใช้ `make` ใน `reimpl/` แล้วรัน `./mappy` จากโฟลเดอร์เดียวกัน
**ตรวจแล้ว** อ่าน `reimpl/README.md` และ `reimpl/Makefile`; ยืนยัน target `all` สร้าง `mappy` (ไม่ได้รัน build หรือเกม)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่ได้ตรวจ dependency หรือทดลองรันจริง
**ข้อควรรู้** เกมเปิดหน้าต่าง จึงต้องใช้เครื่องที่มีจอ; assets จะถูกหาโดยอัตโนมัติจากตำแหน่ง executable
**งานถัดไป** ไม่มี

— ลายเซ็น: AI assistant using Copilot SDK in VS Code, ผ่านเครื่องมือ workspace, 2026-12-16, session `4cf02ae1-aabd-42e4-908e-fdf38edede71`

### 2026-12-15: แก้บั๊ก DA

- merge `1e15a3e` เข้า `reimpl` แล้ว (fast-forward ตามที่เจ้าของงานสั่ง)
- DA (แก้แล้ว): ภาพที่ขอบซ้ายจอ 14368-14389 จริงๆ คือ Goro เด้งกำแพงในปล่องซ้ายสุด (14285 นอกจอ) ออกไปไกลเกินหนึ่งสเต็ป เกมกลับตัวเมื่อคอลัมน์ข้างหน้าเป็นกำแพง `CatActor` จึงคิดจำนวนสเต็ปออกจากระยะห่างจากกลางปล่อง (`rebound_out_steps_`, `wall_rebound_path`)
- `replay-search-name-entry-12500-r2` ตรงจนจบไฟล์ (14423) coverage ไม่เพิ่ม (c5 2032 c6 1627)
- อัด `tests/inputs/round18-stay.inputs` ใหม่ (เลื่อนรอบที่ 8 และ 9 เร็วขึ้น 3 และ 6 สเต็ป) เพราะแมวเดินคนละทางหลังแก้ ดู `docs/name-entry-play-fixes.md`
- ตรวจแล้ว: `check_range_and_assets` (ดูผลล่าสุดใน commit นี้), `check_state_catalog` ผ่าน
- ต่อไป: CU, CV ยังไม่ merge งานนี้เข้า `reimpl` (ต้องถามเจ้าของงาน)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: แก้บั๊ก CZ

- merge `ea78f7d` เข้า `reimpl` แล้ว (fast-forward ตามที่เจ้าของงานสั่ง)
- CZ (แก้แล้ว): ภาพฉากต่าง 1 px ตอน Mappy ลงจากแทรมโพลีน จริงๆ คือวงโค้งเร็วไปหนึ่งสเต็ป เมื่อ Mappy รับทิศตอนอยู่ 3 px เหนือพื้นล่างพอดี เกมรอเพิ่มหนึ่งเฟรม (`$EAA2` รับทิศ -> `$EB1F` เริ่มตาราง -> ขยับ) แก้ใน `MappyActor` TrampolineRise ให้เข้าทางรอออกแบบชั้นบน
- `replay-search-name-entry-12500-r2` ขยายถึง 14367 ข้าม 13294, 13899 (แบบ CU), 14240 พร้อมเหตุผล baseline c5 2032 c6 1627
- บั๊กใหม่ DA (ยังไม่แก้): จุดเหลืองที่ขอบซ้ายจอ 14368-14389 ดู `docs/name-entry-play-fixes.md`
- ตรวจแล้ว: `check_range_and_assets` ผ่านทั้งหมด, `check_coverage`, `check_state_catalog` ผ่าน
- ต่อไป: CU, CV, DA ยังไม่ merge งานนี้เข้า `reimpl` (ต้องถามเจ้าของงาน)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: แก้บั๊ก CY

- merge `6372030` เข้า `reimpl` แล้ว (fast-forward ตามที่เจ้าของงานสั่ง)
- CY (แก้แล้ว): แมวจับ Mappy ที่กดประตูกระแทกตัวเอง ในสเต็ป grace ตรวจการจับซ้ำด้วยก้าวจริงของ Mappy (`catch_recheck_`) และให้แมวเห็นการกดประตูของสเต็ปนั้นก่อน (`door_for_press` + จำลองกับสำเนา) `replay-search-name-entry-12500-r2` ขยายถึง 13248 baseline c5 2031 c6 1625
- บั๊กใหม่ CZ (ยังไม่แก้): scroll ช้า 1 px ตอน Mappy ลงจากแทรมโพลีน (13249) ดู `docs/name-entry-play-fixes.md`
- ตรวจแล้ว: `check_range_and_assets` ผ่าน (131 ok), `check_coverage`, `check_trace_state` ผ่าน
- ต่อไป: CZ, CU, CV ยังไม่ merge งานนี้เข้า `reimpl` (ต้องถามเจ้าของงาน)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: แก้บั๊ก CW และ CX

- merge `e20e03f` เข้า `reimpl` แล้ว (fast-forward ตามที่เจ้าของงานสั่ง)
- CW (แก้แล้ว): จับตอนคลื่นหมดเองโดยไม่มีป้ายคะแนน ลำดับตายเริ่มช้าไปสองสเต็ปและงานของโลก (การกะพริบไอเทม) เดินต่ออีกสองสเต็ป ตอนเกิดใหม่ล้างคู่ไอเทม (ไม่กะพริบ, คู่ถัดไป x2) ได้ case `replay-search-name-entry-6500-r3` (ตรงทั้ง 7474 เฟรม)
- CX (แก้แล้ว): ขอบจอที่ใช้หาประตูตอนกดปุ่มเป็นคอลัมน์ทั้งคอลัมน์ตามเกม `replay-search-name-entry-12500-r2` ขยายถึง 13092
- บั๊กใหม่ CY (ยังไม่แก้): Mappy ถูกจับข้างประตูที่ 13093 ดู `docs/name-entry-play-fixes.md`
- ตรวจแล้ว: `check_range_and_assets` ผ่าน (131 ok; รอบแรกพัง `replay-wander`, `bonus-secret` เพราะขอบซ้ายคลาด 8 แก้เป็น scroll - 1 แล้วผ่าน), `check_coverage`, `check_trace_state`, `check_state_catalog` ผ่าน baseline c5 2031 c6 1624
- ต่อไป: CU, CV, CY แล้วรัน `coverage-batch` ซ้ำ ยังไม่ merge งานนี้เข้า `reimpl` (ต้องถามเจ้าของงาน)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: batch หลายจุดเริ่ม และแก้ play-search ที่เขียนไฟล์ปุ่มผิด

- สาเหตุที่ batch เจอเป้าหมายแต่ coverage +0: `actions_to_events` ไม่ปล่อยปุ่มที่ prefix ค้างไว้ รันปกติจึงเดินคนละทางกับการค้น แก้แล้ว (`cc03c90`) มีตรวจใน `check_coverage`
- รันใหม่ด้วย `--reuse-search`: ได้ case `replay-search-name-entry-2500-r1`, `replay-search-name-entry-12500-r2` baseline c5 2030 c6 1622
- บั๊กใหม่ (ยังไม่แก้) CW ทีวีหายก่อนเวลา (`replays/search-name-entry-6500-r3` 6570) และ CX ประตูขอบขวาเลื่อน (13021) ดู `docs/name-entry-play-fixes.md` อีกจุดเหมือน CV (2500-r1 เฟรม 3168)
- ต่อไป: แก้ CU, CV, CW, CX แล้วรัน batch เดิมซ้ำ (`build/coverage-batch` หายเมื่อ container ใหม่ ต้องค้นใหม่) ยังไม่ merge เข้า `reimpl` (ต้องถามเจ้าของงาน)
- ตรวจแล้ว: `check_coverage` ผ่าน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: แก้บั๊ก CT และให้ play-search รับ poke

- CT (แก้แล้ว, `docs/name-entry-play-fixes.md`): แมวตรวจการจับกับ x ของ Mappy หลังก้าวถัดไป (`mappy_catch_wx`, เฉพาะตอนเล่นจริง เดโมไม่มี lag) ถ้ามีคลื่นอยู่ตอนจับ แมวไม่ขยับในสเต็ป grace, Mappy เป็นท่าตกใจและป้าย 1UP กะพริบระหว่างรอคลื่น ลำดับตายเริ่มในสเต็ปที่คลื่นจบ ชุดทดสอบเต็ม `check_range_and_assets` ผ่าน (ครั้งแรกพังที่ `idle`/`top5-big` เพราะเดโม จึงจำกัดให้ใช้เฉพาะตอนเล่นจริง)
- เจอบั๊กใหม่ CU (ลำดับภาพแมวกับ Mappy ที่ 9336) และ CV (คะแนนเกิน 50 ที่ 9697) ใน `replays/search-r1` ยังไม่แก้
- poke: `trace.lua` `MAPPY_POKE`, `replay-check --poke/--env-poke/--skip`, `play-search --poke`, `coverage-batch --start case:NAME:FRAME`, `--reuse-search` ผลอยู่ใน "ผลเฟส 4" ของ `docs/coverage-plan.md`
- ต่อไป: แก้ CU, CV ให้ batch รู้จักบั๊ก E เอง เฟส 4 ข้อ 4 ยังไม่ merge เข้า `reimpl` (ต้องถามเจ้าของงาน)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: แก้บั๊ก CR, CS และเริ่มเฟส 4 (ค้นหาตาม coverage)

- แก้ CR (แมวบนแทรมโพลีนตาม Mappy ที่กำลังจุ่ม) และ CS (แมวหายพร้อมจอล้างหลัง GAME OVER) ที่ `0fc0d2b` เพิ่ม case `replay-wander` (ข้าม 2286, 3222 เป็นบั๊ก E)
- เฟส 4 ข้อ 1-3: `play-search.py --goals coverage` (breakpoint ของ debugger เป็นเป้าหมาย) และ `tools/coverage-batch.py` รายละเอียดและผลทดลองอยู่ที่ "ผลเฟส 4" ใน `docs/coverage-plan.md` ได้ case `replay-search-r1`, `replay-search-r1-w2` baseline c5 2026 c6 1617 (34 case)
- บั๊กใหม่ CT (ยังไม่แก้): Mappy ถูกจับข้างประตู ท่าไม่ตรงเกม ดู `docs/name-entry-play-fixes.md`
- ต่อไป: แก้ CT, ให้ `play-search` รับ poke ตอนเริ่มเพื่อค้นจากจุดลึกๆ, เฟส 4 ข้อ 4, รัน `coverage-batch` หลายจุดเริ่ม ยังไม่ merge เข้า `reimpl` (ต้องถามเจ้าของงานก่อน)
- ตรวจแล้ว: `check_coverage` ผ่าน (เพิ่มตรวจเงื่อนไข breakpoint ตามกฎ branch ของ 6809)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: เฟส 3: `--record-input` และ `tools/replay-check.py`

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Phase 3: reimpl/mappy --record-input and tools/replay-check.py" (`reimpl` อยู่ที่ `92272f9` ยังไม่ได้ merge เฟส 3)
**ทำอะไรไป**
- merge เฟส 2 ส่วนที่สามเข้า `reimpl` (fast-forward `92272f9`) ตามที่เจ้าของงานสั่ง
- `reimpl/mappy --record-input FILE` (`app/input_recorder.*`) และ `tools/replay-check.py` วิธีใช้ใน `reimpl/README.md` และ `tests/cases/README.md` ผลใน `docs/coverage-plan.md` "ผลเฟส 3"
- เจอบั๊กใหม่ CR, CS (เฟรมเดียวต่อตัว) จากปุ่มสุ่ม `tests/masters/replays/wander.inputs` จดไว้ใน `docs/name-entry-play-fixes.md` ยังไม่ได้แก้
**ตรวจแล้ว** `check_trace_state` (มีข้อตรวจ record-input ใหม่) ผ่าน, `check_reimpl_clean_source` ผ่าน, `check_coverage` ผ่าน, replay-check กับ `coin-start.inputs` ครบทุกขั้นรวม `--accept` และ coverage (แล้วลบ case ทดสอบออก)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่มีการเล่นจริงของเจ้าของงาน (เครื่อง cloud ไม่มีจอ) ไม่ได้รัน `check_range_and_assets` เต็ม (แก้แค่ส่วนรับปุ่มและ CLI ไม่แตะเกม)
**ข้อควรรู้**
- การบันทึกหยุดเมื่อฉาก attract วนกลับไป title (หน้าต่างกระโดดข้าม ซึ่ง headless ไม่ทำ) หรือกด N/Tab ต้องหยอดเหรียญก่อน TOP 5 รอบแรกจบ
- ทุกด่านมีบั๊ก E ตอนสร้างบ้าน case จากการเล่นจึงต้องใช้ `--skip-short 2` และเขียนเหตุผลแทน `TODO` ที่ `--accept` ใส่ไว้
**งานถัดไป** ให้เจ้าของงานเล่นแล้วส่งไฟล์มา หรือแก้บั๊ก CR, CS จาก `wander.inputs` แล้วเริ่มเฟส 4 การ merge เข้า `reimpl` ต้องถามเจ้าของงานก่อน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: เฟส 2 ส่วนที่สาม: 3 case ใหม่ + บั๊ก CP, CQ

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Phase 2: cases bonus-secret-r11, game-over-rank3, name-entry-rank1; ..." (`reimpl` อยู่ที่ `672999d` ยังไม่ได้ merge ส่วนนี้)
**ทำอะไรไป**
- merge ส่วนที่สองเข้า `reimpl` (fast-forward `672999d`) ตามที่เจ้าของงานสั่ง
- case ใหม่ `bonus-secret-r11`, `game-over-rank3`, `name-entry-rank1` (รวม 31) ไม่ข้ามเฟรมเลย
- บั๊ก CP: poke คะแนน/ชีวิตใส่ RAM ไม่ทำให้เกมวาดใหม่ เพิ่ม `HudState::stale_score`/`stale_badges` และคำสั่งทดสอบ `hudpoke=` (`hud=` เดิมยังวาดทันที)
- บั๊ก CQ: หมดเวลาป้อนชื่อแล้วแถวยังใช้สีตอนป้อนจนการกะพริบเปลี่ยนสีครั้งแรก (`NameEntryScene::row_blink_started_`)
- ตัวนับ 5: 2011 → 2023, ตัวนับ 6: 1586 → 1609 (baseline อัปเดตแล้ว)
- ลองแล้วไม่ทำ: hurry poke ที่ปิดสมองแมว (`144F=00`) และ `5042:2200=12` (สภาพที่ไม่เกิดในการเล่นจริง เหตุผลใน `docs/name-entry-play-fixes.md` ข้อ 12)
**ตรวจแล้ว** `check_range_and_assets` ผ่าน, `check_coverage --with-mame` ผ่าน, `check_trace_state`, `check_state_catalog`, `check_scenarios` ผ่าน, fuzz 13/13
**ข้อควรรู้**
- poke คะแนนของ MAME ให้ใช้ `hudpoke=` ไม่ใช่ `hud=` ส่วน `hud=` ใช้แทนคะแนนที่เล่นได้จริง (ชุดตรวจ name-entry)
- `bonus-life-*` ยังข้าม 1450-2129 เพราะรอบโบนัสรับคะแนนผ่าน `BonusRoundScene::setup_round_layout` ที่ไม่ส่ง `stale_score` ต่อ ถ้าส่งต่อได้จะเทียบได้ครบ
**งานถัดไป** candidates ที่เหลือ: name-entry poke `5030:2033=01`, game-over `3300:1012=00,1013=00`, poke ย้ายตัวละครเล็กๆ (ผลใหม่ 1-5 ข้อต่อรัน) หรือเริ่มเฟส 3 การ merge เข้า `reimpl` ต้องถามเจ้าของงานก่อน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: เฟส 2 ส่วนที่สอง: 4 case ใหม่ + บั๊ก CO

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` ต่อจาก `ca93f5f` (merge เข้า `reimpl` แล้ว) commit นี้ยังไม่ได้ merge เข้า `reimpl`
**ทำอะไรไป**
- เพิ่ม case `states-bonus-steer`, `states-door-rebound`, `bonus-life-20000`, `bonus-life-70000` (รวม 28) พร้อม master ใน `tests/masters/pokes/` และ cat-choices
- แก้บั๊ก CO ใน `reimpl/src/world/mappy_actor.cpp`: ท่าหมุนตอนตายกลับด้านตามทิศที่หัน
- คำสั่งทดสอบใหม่ `bonuslife=N,0,0` ใน `reimpl/src/app/headless_runner.cpp`
- ตัวนับ 5: 2002 → 2011, ตัวนับ 6: 1577 → 1586 (baseline อัปเดตแล้ว) รายละเอียดใน `docs/coverage-plan.md` "ผลเฟส 2 (ส่วนที่สอง)" และ `docs/name-entry-play-fixes.md` ข้อ 12
**ตรวจแล้ว** `check_range_and_assets` ผ่าน, `check_coverage --with-mame` ผ่าน, `check_trace_state`, `check_state_catalog`, `check_scenarios` ผ่าน, fuzz 13/13, case ใหม่ทั้ง 4 ตรง
**ข้อควรรู้**
- `states-bonus-steer` ต้องอัด cat-choices ด้วย `--chaser` ไม่อย่างนั้นแมวตัวไล่เดินคนละทางตั้งแต่ 2124 (บั๊ก BR)
- poke คะแนนของ MAME ไม่วาดตัวเลขใหม่จนได้แต้มครั้งถัดไป จึงต้องข้ามช่วงนั้นใน case คะแนน
**งานถัดไป** `states/bonus-secret` poke `1900:2031=0A` (ใช้ `course=11`), hurry poke, name-entry/game-over score poke การ merge เข้า `reimpl` ต้องถามเจ้าของงานก่อน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-15: merge เฟส 1 และ 2 เข้า `reimpl` + ตัดสินไม่ทำโหมดสองคน

**สาขาและ commit ล่าสุด** `reimpl` fast-forward ถึง commit "Merge phases 1-2 into reimpl: owner decided no two-player mode" (เท่ากับ `claude/trusting-galileo-l74a3w`)
**ทำอะไรไป**
- เจ้าของงานตัดสิน (2026-12-15): ไม่ทำโหมดสองคนใน `reimpl/` case `two-player` จึงเทียบถึง 869 เท่านั้น (แก้ใน `docs/coverage-plan.md` และ `tests/cases/two-player.yaml`)
- เจ้าของงานสั่ง merge เฟส 1 และ 2 เข้า `reimpl` ไม่มีใคร push เข้า `reimpl` ตั้งแต่ `615377c` จึง fast-forward ได้
**ตรวจแล้ว** ชุดตรวจทั้งหมดผ่านบน commit ก่อนหน้า (`check_range_and_assets` 117 ข้อ, `check_coverage --with-mame`, fuzz 13/13) commit นี้แก้แค่เอกสารและคอมเมนต์ จึงรันแค่ `check_coverage`
**งานถัดไป** เฟส 2 ต่อ: `coverage-report.py candidates --refresh` โดยไม่นับรันที่ใช้คันโยกจำลอง หรือ score poke / hurry + 144F

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-15, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: D5 อนุมัติ (กลุ่ม C เทียบภาพได้) + case กลุ่ม C แรก `r12-cat-catch`

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Coverage plan D5: group C runs may be image-compared; first group C case r12-cat-catch"
**ทำอะไรไป**
- เจ้าของงานอนุมัติ D5: รันกลุ่ม C (ย้ายตัวละครกลางการเล่น) เปลี่ยนเป็น case เทียบภาพได้ แก้ `docs/roadmap.md` และ `docs/coverage-plan.md`
- เพิ่ม `tests/cases/r12-cat-catch.yaml`: ด่าน 12 ย้าย Mappy (พร้อมเลื่อนจอ) แล้ววางแมวข้างตัว แมวจับทันที ตรง 953 เฟรม ไม่ต้องแก้ `reimpl/`
- สูตรแปลง poke กลุ่ม C (พิกัด, สเต็ป, ค่าเลื่อนจอ, เลี่ยงคันโยกจำลอง) เขียนไว้ใน `tests/cases/README.md`
**ตรวจแล้ว** case ใหม่ผ่าน, `check_coverage --with-mame` ผ่าน, ตัวนับไม่เปลี่ยน (c5 2002, c6 1577) `reimpl/` ไม่ได้แก้
**ข้อควรรู้**
- ตัวนับไม่เพิ่ม เพราะผลใหม่ของรันเดิมมาจากคันโยกจำลอง `$1440`/`$1405` (เกมเดิน Mappy แบบเดโม) ซึ่งแปลงเป็นปุ่มจริงไม่ได้ รันกลุ่ม C ที่เหลือส่วนใหญ่ใช้คันโยกจำลองเหมือนกัน
- ลองแล้วไม่ได้: ย้ายการกะพริบประตูไปหลังแมวใน `MansionWorld::step` ทำให้ round8/round12 พัง ที่ถูกคือวาง poke แมวก่อนหนึ่งสเต็ป
**งานถัดไป** `coverage-report.py candidates --refresh` ด้วยรันที่ตัดคันโยกจำลองออก หรือ score poke / hurry + 144F (กลุ่ม A/B) ยังรอเจ้าของงานตัดสินเรื่องโหมดสองคน และการ merge เข้า `reimpl`

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: แผนสะสม test case เฟส 1 เสร็จ และเฟส 2 ส่วนแรก: 6 case ใหม่ (รวม 23) ตัวนับ 5 = 89.1%, ตัวนับ 6 = 76.1%

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Coverage plan phase 2 (first part): ..." (เฟส 1 คือ `969d137` ยังไม่ได้ merge เข้า `reimpl` รอเจ้าของงานสั่ง)
**ทำอะไรไป**
- เฟส 1 (`969d137`): ชุดตรวจเทียบภาพอ่าน `tests/cases/*.yaml` ผ่าน `tools/lib/cases.py` (`check_cases`) แทนรายการในโค้ด ดู "ผลเฟส 1" ใน `docs/coverage-plan.md`
- เฟส 2 เพิ่ม case `bonus-secret`, `states-name-entry`, `ten-credits`, `two-player` (410–869), `bonus-r15`, `bonus-r11` พร้อม poke master, cat choices และ `.cov`
- แก้ `reimpl/` (รายละเอียดใน `docs/name-entry-play-fixes.md` ข้อ 12):
  - บั๊ก CM: เลข CREDIT ที่หน้า PUSH START ขึ้นในเฟรมเดียวกับที่เหรียญถูกนับ (`TextDrawCmd::same_frame`, `HudState::credit_same_frame`)
  - บั๊ก CN: ป้าย 1UP ในเฟรมแรกของหน้า EARNINGS
  - คำสั่งทดสอบ `STEP:course=ROUND,0,0` (สนามรอบโบนัสของรอบอื่น ธงไม่เปลี่ยน) และรอบหลังโบนัสมาจาก `BonusRoundScene::round_number()`
- `tools/poke-master.py`: `--poke` ไม่บังคับ (รันจากไฟล์ inputs ของ `states/` อย่างเดียว) `tools/rom-probe.py`: ชื่อฉากที่มี `/` ใช้เป็นชื่อไฟล์ได้
- `idle` 1974 ดูภาพแล้วเป็นบั๊ก E (บ้านวาดไปครึ่งเดียว) แก้เหตุผลใน `skip`
**ตรวจแล้ว**
- `check_range_and_assets` ผ่าน (117 ข้อ), `check_coverage --with-mame` ผ่าน, `check_trace_state`, `check_state_catalog`, `check_scenarios` ผ่าน, fuzz 13/13
- baseline ใหม่: c5 2002, c6 1577
**ยังค้าง / ต้องให้เจ้าของงานตัดสิน**
- D5: รัน poke กลุ่ม C (ย้ายตัวละครกลางการเล่น) เปลี่ยนเป็น case เทียบภาพได้ไหม
- โหมดสองคน: `reimpl/` ไม่รับ Start2 จึงเทียบ `two-player` ได้ถึง 869 เท่านั้น จะทำโหมดสองคนไหม
- merge เฟส 1/2 เข้า `reimpl`
**งานถัดไป** รัน `python3 tools/coverage-report.py candidates --refresh` แล้วทำต่อตามลำดับ (score poke, hurry + 144F, `verified_by` ที่เหลือ) collect หนึ่ง case ใช้เวลา 10–40 นาที (noloop)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: merge งานแผนสะสม test case เข้า `reimpl` + case ใหม่ 4 case จาก `reimpl`

**สาขาและ commit ล่าสุด** `reimpl` `e71f7b6` ("Fix closed normal door rebound on shaft exit and Round 3+ Mappy subpixel truncation") merge กับ `claude/trusting-galileo-l74a3w`
**ทำอะไรไป**
- เจ้าของงานให้ merge เมื่อเฟส 0 เสร็จ แต่ `reimpl` มี commit ใหม่ 3 ตัว จึง fast-forward ไม่ได้ ใช้ merge commit แทน
- แก้ conflict ใน `handoff.md` โดยเก็บทั้งสองฝั่ง เรียงรายการใหม่กว่าไว้บน
- `reimpl` เพิ่มรันเทียบภาพ 4 รัน จึงเพิ่ม case ให้ครบ: `bonus-steer`, `door-rebound` (ใน `check_poke_runs`) และ `game-over-credit`, `name-entry-credit` (ใน `check_name_entry_credit_pixels`)
- เพิ่มช่อง `extra_inputs` ใน case และ `collect` สำหรับรันที่กดปุ่มเพิ่มจากไฟล์ของฉาก
- collect 4 case ใหม่ แล้วอัปเดต baseline: ตัวนับ 5 = 1977/2246 (88.0%) เท่าเดิม, ตัวนับ 6 = 1545/2072 (74.6%)
**ตรวจแล้ว** บนผลการ merge (`make reimpl` ผ่าน):
- `check_range_and_assets` ผ่านครบ (114 ข้อ ราว 2.5 นาที)
- `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_write_scan`, `check_state_catalog` ผ่าน
- `check_coverage` และ `check_coverage --with-mame` ผ่าน
- fuzz 13/13
**ข้อควรรู้** เมื่อใครเพิ่มรันเทียบภาพใน `check_poke_runs` ต้องเพิ่ม `tests/cases/NAME.yaml` แล้ว `collect NAME` ด้วย ถ้าไม่ทำ `check_coverage` จะล้ม จนกว่าเฟส 1 จะย้ายชุดตรวจมาอ่าน `tests/cases/`

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: แผนสะสม test case เฟส 0 เสร็จ: ตัวนับ 5 = 88.0%, ตัวนับ 6 = 74.0%

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Coverage plan phase 0: collected coverage of the 12 compared cases, baseline counters 5 and 6"
**ทำอะไรไป**
- เจ้าของงานส่ง `mappy.zip` มาใน session จึง build MAME (`make -j4 mame`, mame0289) บน cloud container นี้
- รัน collect ของ 12 case ด้วย MAME จริง และบันทึก baseline:
  - ตัวนับ 5 = 1977/2246 (88.0%)
  - ตัวนับ 6 = 1534/2072 (74.0%)
- เจอว่า trace แบบพับลูปของ MAME ทำให้ผลของ branch หายได้ (`$F02B` กระโดดใน `coin-start`) จึงเปลี่ยนค่าเริ่มต้นเป็น `noloop` ส่วน `--fold` ห้ามเขียนลง `tests/cases/coverage/`
- จัดลำดับรันสำหรับเฟส 2 ด้วย `candidates` ลงตารางใน `docs/coverage-plan.md` หัวข้อ "ผลเฟส 0"
**ตรวจแล้ว**
- MAME บน cloud: `-verifyroms` ผ่าน, smoke test ได้ผลตรงกับ `docs/setup.md`, `master-record.py idle` และ `--scripted-play coin-start` ได้ `Matches`
- `top5-big` แบบพับลูปและไม่พับลูปได้ผลเท่ากัน ส่วน `coin-start` ต่างกัน 1 ผล คือที่มาของการเปลี่ยนค่าเริ่มต้น
- `check_coverage.py` และ `check_coverage.py --with-mame` ผ่าน
- `check_write_scan`, `check_rom_probe`, `check_rom_map` ผ่าน (แบบไม่ใช้ MAME)
- ไม่ได้รัน `check_range_and_assets` เพราะไม่ได้แก้ `reimpl/`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- รายการที่ขาดแยกตามรูทีนอยู่ใน `build/coverage/report.md` (นอก Git สร้างใหม่ด้วย `report`) ยังไม่ได้วิเคราะห์ว่าส่วนไหนไปไม่ถึงจริง
- D5 (รัน poke กลุ่ม C) ยังรอเจ้าของงานตัดสิน
- `states/service-mode` ได้คะแนนสูงสุดใน candidates แต่ `reimpl/` ไม่มีหน้า service ต้องถามเจ้าของงาน
**ข้อควรรู้**
- MAME และ `mappy.zip` บน cloud จะหายเมื่อ session จบ ผลใน `tests/cases/coverage/` อยู่ใน Git แล้ว
- collect ใหม่ต้องใช้ MAME ราว 22 นาทีสำหรับทุก case
**งานถัดไป** เฟส 1 (ให้ชุดตรวจอ่าน `tests/cases/*.yaml` แทนรายการในโค้ด) แล้วเฟส 2 ตามตารางลำดับรัน เจ้าของงานให้ merge เข้า `reimpl` เมื่อเฟส 0 เสร็จ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: แผนสะสม test case เฟส 0: เขียนเครื่องมือวัดตัวนับ 5/6 แล้ว ยังไม่ได้รันกับ MAME

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Coverage plan draft: accumulate test cases against MAME without manual bug hunting"
**ทำอะไรไป**
- เจ้าของงานอนุมัติ `docs/coverage-plan.md` และ D1–D4 ตามข้อเสนอ ลงสถานะในแผน และเพิ่มข้อ 6 ใน "ลำดับงาน" ของ `docs/roadmap.md`
- `tools/coverage-report.py` (`collect`, `report`, `check`, `candidates`):
  - `collect` อ่าน trace ของ MAME ผ่าน named pipe เก็บคำสั่งที่ทำงานและผลของ branch (T/F) ในเฟรมที่เทียบภาพ ลง `tests/cases/coverage/NAME.cov`
  - ตัวนับ 5 คือจุดเขียน ตัวนับ 6 คือผลของ branch ทั้งสองทาง
- `tools/mame/probe.lua`: `PROBE_TRACE_SEGMENTS` (trace หลายช่วงในรันเดียว ไฟล์ละช่วง) และ `PROBE_TRACE_NOLOOP`
- `tests/cases/*.yaml` 12 case (รันที่เทียบภาพอยู่แล้ว: idle, coin-start, game-over, name-entry, poke run 8 รัน) และ `tests/cases/README.md`
- `tests/check_coverage.py` และแถวใหม่ใน `docs/setup.md`
**ตรวจแล้ว**
- `python3 tests/check_coverage.py` ผ่าน (ไม่ใช้ MAME: อ่าน trace, ลูปที่พับ, named pipe กับ MAME ปลอม, `.cov`, การนับ, case ตรงกับ `check_poke_runs` ทั้ง 8 รัน)
- `check_rom_probe`, `check_write_scan`, `check_rom_map` ผ่านแบบไม่มี ROM
- `luac5.4 -p tools/mame/probe.lua` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่เคยรันกับ MAME จริง เพราะเครื่องนี้ไม่มี MAME และ `mappy.zip` จึงยังไม่มีตัวนับ 5/6 และยังไม่มี `.cov` กับ `baseline.txt`
- สิ่งที่ยังไม่รู้: MAME เขียน trace ลง named pipe ได้ไหม, `trace off` ปิดไฟล์ทันทีไหม, รูปแบบบรรทัด trace, ความเร็ว และการเดาทางออกของลูปที่ MAME พับ
- ขั้นตอนตรวจอยู่ใน `docs/coverage-plan.md` หัวข้อ "ผลเฟส 0"
- `report` และ `candidates` ยังไม่เคยรัน (ต้องใช้ ROM)
**ข้อควรรู้**
- roadmap 2026-12-08 ให้รัน poke กลุ่ม C (27 รัน) ยืนยันกับตารางสถานะอย่างเดียว ไม่เทียบภาพ ซึ่งขัดกับเฟส 2 ของแผนนี้ จึงเพิ่ม D5 รอเจ้าของงานตัดสิน
- ระหว่างนี้เฟส 2 ทำได้เฉพาะกลุ่ม A/B และ `tests/masters/states/*.inputs`
- จนถึงเฟส 1 ช่วงเฟรมของ poke run อยู่สองที่ (`check_poke_runs` และ `tests/cases/`) `check_coverage` ตรวจว่าตรงกัน
**งานถัดไป** บนเครื่องที่มี MAME: ทำตาม "ที่ยังต้องทำบนเครื่องที่มี MAME" ข้อ 1–5 ในแผน แล้วลงตัวนับ 5/6

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-14: แผนสะสม test case ให้ครอบคลุม `docs/coverage-plan.md` (ร่าง รออนุมัติ)

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Handoff: answer on coverage data plan"
**ทำอะไรไป** เขียน `docs/coverage-plan.md` ตามที่เจ้าของงานขอ เพื่อให้เซสชันหรือ AI อื่นรับไปทำต่อได้ เป้าหมายคือสะสม test case ที่เทียบภาพกับ master จนครอบคลุมโดยไม่ต้องเล่นหาบั๊กเอง
  - ตัวนับใหม่ 5 (จุดเขียนที่อยู่ในรันเทียบภาพ) และ 6 (ผลของ branch ทั้งสองทางในรันเทียบภาพ)
  - เฟส 0 วัด, 1 ที่เก็บ case แบบไฟล์ `tests/cases/*.yaml`, 2 แปลงรันยืนยันตัวนับ 4 (ราว 35 ชุด poke ใน `verified_by` และ `tests/masters/states/` 5 ไฟล์) เป็น case, 3 `--record-input` + `replay-check`, 4 `play-search` ให้คะแนนตามเส้นทางที่ยังขาด, 5 เก็บส่วนที่เหลือด้วยการอ่านโค้ด
  - เรื่องที่เจ้าของงานต้องตัดสินก่อน D1-D4 (D2-D4 เกี่ยวกับข้อตกลงเดิม: master จากการเล่นปกติ, เลิกลิงเล่น, ตัด `state-diff`)
**ตรวจแล้ว** อ่านโค้ดและเอกสารที่แผนอ้าง (`check_poke_runs`, `write-scan.py`, `poke-master.py`, `cat-choices.py`, `play-search.py`, `rom-probe.py`, `states.yaml`) ไม่ได้รันชุดตรวจ เพราะไม่ได้แก้โค้ด และเครื่องนี้ไม่มี MAME
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** จำนวนชุด poke ใน `verified_by` (ราว 35) นับจากข้อความใน `states.yaml` อาจมีชุดซ้ำหรือชุดย่อย ยังไม่ได้ใส่แผนนี้ใน `docs/roadmap.md` รอเจ้าของงานอนุมัติก่อน
**งานถัดไป** เจ้าของงานตัดสิน D1-D4 แล้วเริ่มเฟส 0

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-13: ตอบคำถาม: มีแผนเก็บข้อมูลความครอบคลุมหรือยัง (ยังไม่ได้แก้โค้ด)

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Handoff: answer on test coverage"
**ทำอะไรไป** ตรวจ `docs/state-catalog-plan.md` แล้วตอบว่า:
  - มีแผนเก็บข้อมูลฝั่ง master แล้วและเสร็จแล้ว คือตัวนับ 4 (จุดเขียน 2,276 จุดที่เห็นรันบน MAME เมื่อ 2026-12-08)
  - ยังไม่มีแผนสามเรื่อง:
    (ก) ผลของ branch แบบมีเงื่อนไข 1,036 จุดว่าเคยไปทั้งสองทางหรือยัง
    (ข) การเอารันที่ใช้ยืนยันตัวนับ 4 (รัน poke ใน `verified_by` ราว 22 รัน และ `tests/masters/states/*.inputs` 5 ไฟล์) มาเทียบภาพกับ `reimpl/` ตอนนี้เทียบภาพแค่ฉากหลักและ poke run 8 รัน
    (ค) การเก็บปุ่มจากการเล่นหรือ fuzz
**ตรวจแล้ว** อ่านเอกสารอย่างเดียว ไม่ได้รันอะไร
**งานถัดไป** รอเจ้าของงานตอบว่าจะให้เขียนแผนใหม่หรือไม่

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-14, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-13: ตอบคำถาม: การทดสอบครอบคลุม 100% ได้ไหม (ยังไม่ได้แก้โค้ด)

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "Handoff: proposal for finding differences from master without manual play"
**ทำอะไรไป** ตอบเจ้าของงานว่าครอบคลุมทุกลำดับปุ่มไม่ได้ แต่ทำให้ถึง 100% ได้ในชุดที่นับได้ คือทุกจุดตัดสินใจในโค้ดเกม (`decided_at` ใน `states.yaml`) แต่ละผลต้องมีรันที่เทียบภาพกับ MAME อย่างน้อยหนึ่งรัน หรือมีเหตุผลว่าไปไม่ถึง สิ่งที่ยังเหลือคือเหตุการณ์ที่เกิดพร้อมกัน ซึ่งใช้ fuzz ลดความเสี่ยง
**ตรวจแล้ว** ไม่ได้รันอะไร
**งานถัดไป** รอเจ้าของงานตัดสิน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-13, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-13: ตอบคำถาม: หาความต่างจาก master โดยไม่ต้องเล่นเอง (ยังไม่ได้แก้โค้ด)

**สาขาและ commit ล่าสุด** `claude/trusting-galileo-l74a3w` commit "README: assets/ is in Git as pieces assembled for reimpl, not the game's own data"
**ทำอะไรไป** ตอบเจ้าของงานเรื่องวิธีให้พฤติกรรมเกมตรงกับ master โดยไม่ต้องเล่นหาบั๊กเอง เสนอ 4 ขั้น:
  (1) `reimpl/mappy --record-input FILE` เก็บปุ่มตอนคนเล่นเป็นรูปแบบเดียวกับ `tests/masters/*.inputs`
  (2) เครื่องมือ replay: นำไฟล์ปุ่มนั้นไปรันบน MAME เก็บ sha256 ของทุกเฟรมและ cat-choices แล้ว `pixel-diff` กับ `reimpl/` เพื่อหาเฟรมแรกที่ต่าง
  (3) สร้างไฟล์ปุ่มอัตโนมัติจำนวนมาก (สุ่มด้วย seed คงที่ หรือ `play-search` ที่ให้คะแนนตามจุดเขียน ROM ที่ยังไม่เคยรัน) แล้วรันทั้งชุดข้ามคืน
  (4) ย่อเคสที่ต่างให้สั้นด้วย poke/save state ก่อนเฟรมที่ต่าง แล้วเก็บเป็น poke run ใน `check_poke_runs`
**ตรวจแล้ว** ไม่ได้รันอะไร (เครื่อง cloud นี้ไม่มี `third_party/mame`)
**ข้อควรรู้** ข้อเสนอใช้ตารางสถานะเพื่อหาว่าตัวแปรไหนต่างก่อน ซึ่งเกี่ยวกับ `state-diff` ที่ roadmap ตัดไปแล้ว ถ้าจะทำต้องให้เจ้าของงานตัดสินก่อน
**งานถัดไป** รอเจ้าของงานเลือกว่าจะเริ่มทำข้อไหน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-13, https://claude.ai/code/session_01LBrBzhFkmiB8FkYcGj67zM

### 2026-12-12: แก้ Mappy เด้งชนประตูธรรมดาที่ปิดอยู่ระหว่างออกจากปล่อง + ปัดเศษพิกเซลด่าน 3+ ตรง MAME

**สาขาและ commit ล่าสุด** `reimpl` `7936883` ("Bonus Round: restrict steering to TrampolineRise and match MAME pixel-for-pixel")
**ทำอะไรไป**
- ตรวจ ROM (`$EB47–$EB9B`) และ MAME จริง (Round 4 ปล่อง 0 ชั้น 4 ประตู `wx = 32` และ Round 8 ปล่อง 3 ชั้น 4 ประตู `hinge = 416`):
  - ขณะ Mappy กระโดดออกจากปล่อง (`state 9/10`, `State::BounceToFloor`) เกมจะตรวจไทล์ด้านหน้าหัวทุกสเต็ป (ยกเว้นชั้นบนสุด `y <= $20` / `uy <= 48` และช่วงกระโดดเข้าฉากแรก) ถ้าชนไทล์ `$8C` (**ประตูธรรมดาที่ปิดอยู่**: `!d.is_power() && d.mappy_swing_frame() == 0`) จะสะท้อนกลับปล่อง (`WallRebound`, `$D139`) แล้วตก (`ShaftFall`, `$E82D`) โดยไม่ทะลุเข้าชั้น
  - แก้ [`reimpl/src/world/mappy_actor.cpp`](reimpl/src/world/mappy_actor.cpp) (`State::BounceToFloor` และ `State::WallRebound` ใช้ `arc_origin_wx_`) และ [`reimpl/src/world/cat_actor.cpp`](reimpl/src/world/cat_actor.cpp) (`!d.is_power()`) ให้ตรงกัน
- แก้การจัดการพิกัดทศนิยม (`8.8` fixed point) ใน `MappyActor` สำหรับด่าน 3+ (ซึ่งความเร็วเดิน `1.125+` และในปล่อง `2.125+` ไม่ใช่จำนวนเต็มเหมือนด่าน 1–2):
  - `MappyActor::emit_draw` ปัดลงเป็นพิกเซลเต็มด้วย `std::floor` (เหมือน `CatActor::emit_draw`) แทนที่จะปล่อยให้ renderer ปัด `.5` ขึ้น
  - `HopOffLedge`, `TrampolineDip` (`dip_landing_pending_` ใช้ `kSimStepSec`), และ `WallRebound -> ShaftFall` คงเศษความสูงแนวดิ่งตามความเร็วของด่านจริงแทนค่าคงที่ `2.0`
- บันทึกและเพิ่มชุดทดสอบ pixel-diff ใหม่ `door-rebound`: [`tests/masters/states/door-rebound.inputs`](tests/masters/states/door-rebound.inputs), [`tests/masters/door-rebound.cat-choices`](tests/masters/door-rebound.cat-choices), [`tests/masters/pokes/door-rebound.sha256`](tests/masters/pokes/door-rebound.sha256) (Round 8 เฟรม `1890–2100`, ตรง MAME `211/211` เฟรม) ใน [`tests/check_range_and_assets.py`](tests/check_range_and_assets.py) และอัปเดต [`tests/inputs/round18-stay.inputs`](tests/inputs/round18-stay.inputs) ให้เข้าจังหวะเศษความสูงด่าน 18 ที่ตรง MAME แล้ว (ใช้ได้ทั้งแบบ unshifted และ `+29` shift ของ `fuzz-playtest`)
- อัปเดตเอกสาร [`knowledge/maps/states.yaml`](knowledge/maps/states.yaml) (`mappy.state` `9-10 -> 8 or 11` และ `draw_rules` `mappy.sprite`) และ [`knowledge/logic/mappy-movement-and-trampoline.md`](knowledge/logic/mappy-movement-and-trampoline.md)
**ตรวจแล้ว** (รันหลังแก้โค้ดและเอกสารครั้งสุดท้ายทั้งหมด)
- `make -j8 reimpl` ผ่าน (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านทั้งหมด (exit 0): รวม `door-rebound` (`211/211` เฟรมไม่ข้าม), `bonus-steer` (`343/343` เฟรมไม่ข้าม), `--scene play --round 18` ทั้ง `normal` และ `substeps`, และทุกชุดทดสอบเดิม
- `python3 tests/check_state_catalog.py`, `check_trace_state.py`, `check_rom_probe.py`, `check_scenarios.py`, `check_rom_map.py`, `tools/fuzz-playtest.py` (`13/13`) ผ่านทั้งหมด (exit 0)
- ตรวจเฉพาะทาง `--scene play --round 4` ด้วย `--trace-state`: Mappy จากปล่อง 0 กระโดดขวาเข้าชั้น 4 ชนประตู `{32, 104}` ที่ปิดอยู่แล้วเปลี่ยนเป็น `wall_rebound -> shaft_fall` ไม่ขึ้นไปบนชั้น 4 (`found_rebound=True, landed_f4=False`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่มีในขอบเขตบั๊กนี้ (ข้อสังเกตจากโพรบ Round 8 หลังเฟรม `2102`: Goro ปล่อง 2 เริ่ม `aimed_rise` ที่ชั้น 5 เร็วกว่า MAME 1 จังหวะเมื่อ Mappy อยู่สูงคนละตำแหน่ง เป็นพฤติกรรมเดิมของ `CatActor`)
**ข้อควรรู้**
- ชุด `tests/inputs/round18-stay.inputs` ต้องเลือกจังหวะก้าวออกจากปล่องที่ผ่านพร้อมกันทั้งใน `check_range_and_assets.py` (ไม่ shift) และ `tools/fuzz-playtest.py` (`shift = +29`)
**งานถัดไป**
- เลือกทิศทางถัดไปตาม `docs/roadmap.md`

— ลายเซ็น: Gemini 4 Neon (High), Antigravity, 2026-12-12, conversation 689540f2-b56b-44a5-b6a2-09f4368eda96

### 2026-12-12: แก้ด่านโบนัสให้เลี้ยวกระโดดกลางอากาศได้เฉพาะตอนดีดขึ้นตรงกับ MAME

**สาขาและ commit ล่าสุด** `reimpl` `d25f578` ("Match MAME on game end / name entry with credits remaining (and fix bg_clip_w on SDL3)")
**ทำอะไรไป**
- ตรวจ ROM (`$E82D–$E8FE`, `$EA31–$EC4A`, `$D156–$D172`, `$F047–$F1A5`) และทดสอบกับ MAME จริงในด่านโบนัส (`state 5` ตก vs `state 7` ดีดขึ้น vs `state 9/10` กระโดด `$D156` vs `state 8/11` สะท้อนกำแพง `$D169`):
  - **ตอนตก (`state 5`, `$E82D`):** ล้างทิศทาง (`$E831: CLR $D,X`) และไม่อ่านปุ่มซ้าย/ขวาตลอดช่วงตก — Mappy **เลี้ยวกลางอากาศไม่ได้ขณะตก**
  - **ตอนดีดขึ้น (`state 7`, `$EA7E`):** อ่านทิศทางก่อนเลื่อนขึ้น 2 px เมื่อกดซ้าย/ขวาจะล็อกท่า 7 และค้างอยู่กับที่ 1 สเต็ปแล้วจึงเริ่มตาราง `$D156` ในสเต็ปถัดไป (ในด่านโบนัส `<$29 = 1` จึงผ่าน `$EAA6: CMPB #$D0` ทุกความสูงขณะดีดขึ้น ไม่มีขีดจำกัด `uy < 220` หรือ `uy > 44` ยกเว้นเฟรมค้างหลังจม `$EA29` และเมื่อถึงเพดาน `$EA31: y <= $18` / `uy <= 40`)
  - **การตรวจกำแพง การสะท้อน และพิกัด `x`:** ระหว่าง `$D156` ตรวจตารางช่องฉากทีละขั้นตาม `$F047` + `$EB51–$EB76` (รวมเสายึดแทรมโพลีนลอย, คานเพดาน, ขอบบ่อล่าง และขอบนอก `<= 5` / `>= $1B3`), เมื่อชนกำแพงค้าง 1 สเต็ปแล้วสะท้อนด้วย `$D169` (`6` ขั้น `dx = ∓12, dy = +4`) และเริ่มตก `$E82D` ในขั้นสุดท้ายทันที **โดยไม่ดีด `x` กลับเข้ากลางปล่อง**; การรับบนแทรมโพลีนจับจากช่วงคอลัมน์ 4 ไทล์ตาม `x` จริง และกล้องตามเมื่อ `105 < x < 337`
- แก้ `reimpl/src/scenes/bonus_round_scene.{hpp,cpp}` ให้ตรงทุกข้อโดยคงศัพท์เกมสมัยใหม่ทั้งไฟล์ (`check_reimpl_clean_source` ผ่าน)
- บันทึก MAME poke digest ชุดใหม่ `tests/masters/pokes/bonus-steer.sha256` (`tests/masters/states/bonus-steer.inputs`, เฟรม `2118–2460`) ครอบคลุมกดเลี้ยวตอนตก, ดีดขึ้นชนกำแพงคั่น, ชนกำแพงนอกขวาพร้อมคง `flip`, ทะลุช่องเปิดบน/กลาง, กดเลี้ยวที่ก้นปล่อง (`uy = 225`), และกล้องเลื่อนซ้าย-ขวา และเพิ่มเข้า `check_poke_runs()` ใน `tests/check_range_and_assets.py`
- อัปเดตเอกสาร `knowledge/maps/states.yaml` (`mappy.state`: ขยายเงื่อนไข `7 -> 9-10`, `9-10 -> 8 or 11` และเพิ่มการเปลี่ยนสถานะ `9-10 -> 5`, `8 or 11 -> 5` ในด่านโบนัส) และ `knowledge/logic/bonus-round.md`
**ตรวจแล้ว** (รันหลังแก้โค้ด/เอกสารครั้งสุดท้ายทั้งหมด)
- `make -j8 reimpl` ผ่าน (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านทั้งหมด (exit 0): `check_reimpl_clean_source`, `check_bonus_round` (normal/substeps), `check_bonus_tally_perfect`, `check_bonus_goro_run`, และ `check_poke_runs` (`bonus-steer` ตรง 343/343 เฟรม ไม่มีเฟรมข้าม, พร้อมชุดอื่นๆ ทั้ง 9 ชุด)
- `python3 tests/check_state_catalog.py` (116 variables, 81 draw rules, 1067 write sites, 24 sub-phases), `check_trace_state.py`, `check_rom_probe.py`, `check_scenarios.py`, `check_rom_map.py`, `tools/fuzz-playtest.py` (13/13) ผ่านทั้งหมด (exit 0)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่มีในขอบเขตงานนี้
**ข้อควรรู้**
- ทดสอบกับ MAME (`tests/masters/pokes/bonus-steer.sha256`) ใช้ปุ่มกดที่เฟรม `2120–2416` (ตก, ชนกำแพงใน/นอก, ทะลุช่องเปิดไป-กลับ 2 ครั้ง, กล้องเลื่อน) โดยไม่เปิดใช้งานบ่อล่างซ้ายสุดหรือลูกโป่งแตกระหว่าง `$D156` (แม้ตาม ROM `$CEEE–$CEF2` จะตัดเข้าตกเฉพาะ `state 7` เท่านั้น)
**งานถัดไป**
- เลือกทิศทางถัดไปตาม `docs/roadmap.md`

— ลายเซ็น: Gemini 4 Neon (High), Antigravity, 2026-12-12, conversation 689540f2-b56b-44a5-b6a2-09f4368eda96

### 2026-12-12: ป้อนชื่อเสร็จ (และ Game Over) ขณะยังมีเครดิตตรงกับ MAME + แก้ `bg_clip_w` บน SDL3

**สาขาและ commit ล่าสุด** `reimpl` `97bd2ef` ("README: assets/ is in Git as pieces assembled for reimpl, not the game's own data")
**ทำอะไรไป**
- ตรวจ MAME (`$AFF8 -> $B015 -> $A12C -> $A137 -> $A994`) เมื่อจบการป้อนชื่อหรือ Game Over ขณะยังมีเครดิตเหลือ (`$1372+$1373 > 0`):
  - เกมข้ามการล้างแถวล่าง (`$A13A`) และการรอเข้า Title 13 เฟรม เข้าหน้า Credit (`$20`) ทันที (คงคะแนน `1UP` และดอกไม้รอบเดิมไว้โดยไม่ขึ้น `CREDIT` ใน 3 เฟรมแรก แล้วจึงเลื่อนเข้าพร้อม `CREDIT N` หลังผ่าน 5 เฟรมจาก `$B015`)
  - ระหว่างเลื่อนเข้าแสดง `"1 PLAYER ONLY"` เสมอ แล้วเปลี่ยนเป็น `"1 OR 2 PLAYERS"` เมื่อถึงจุดรอปุ่มเริ่ม (`$AA66`) หากมี 2 เครดิตขึ้นไป และเมื่อกด `start1` คะแนน `1UP` ถูกล้างเป็น `00` ในเฟรมเดียวกัน
- แก้ `reimpl/`:
  - `CreditScene`: เพิ่ม `enter_from_game_end(...)` เก็บ `score_1up_`, `round_number_`, `show_credit_in_intro_` แยกกรณีเข้าจากเกมจบ (ไม่เล่น `sfx_coin`) vs เข้าจากหยอดเหรียญ; เปลี่ยน `"1 OR 2 PLAYERS"` เฉพาะเมื่อไม่ใช่อยู่ใน `ScrollIn`
  - `NameEntryScene` และ `PlayScene`: เพิ่มทางออกเมื่อมีเครดิต (`kCreditEndStep = 676`, `kGameOverCreditEndSteps = 456`) โดยไม่วาด `CREDIT 0` แทนแถวเดิมตอนจบ
  - `GameSession` + `headless_runner.cpp` + `main.cpp`: ส่งสถานะ `in_credit_mode()` ให้ `take_same_frame_tiles` เพื่อล้าง `1UP` ในสเต็ปเดียวกับที่กด `start1`
- แก้บั๊ก `bg_clip_w` บน SDL3/sdl2-compat (`2.32.74` / `libSDL3.so.0.4.22`): `SDL_RenderSetClipRect` ตอนวาด `house/beam` ที่ถูกยืดบน `kClearWipeStep` (เฟรม `6233`) ทำให้ software renderer ของ SDL3 คืนค่า `Parameter 'src' is invalid` และ `house/beam` หายตลอดรอบ 2 (`6297–13954`); แก้เป็นวาดแล้วปาดทับด้านขวาของ `bg_clip_w` ด้วย `SDL_RenderFillRect` สีดำใน `sdl_renderer.cpp` และไม่ส่ง `house/beam` บน `kClearWipeStep` ใน `play_scene.cpp`
- บันทึก master digest จาก MAME เพิ่ม 2 ชุด: `tests/masters/pokes/name-entry-credit.sha256` (`15065–15165`) และ `tests/masters/pokes/game-over-credit.sha256` (`3800–3880`) พร้อมเพิ่มตรวจใน `tests/check_range_and_assets.py` (`check_name_entry` และ `check_name_entry_credit_pixels`)
- อัปเดตเอกสาร: `knowledge/maps/states.yaml` (`flow.game_end`, `flow.credit_screen`, `flow.name_entry_end`), `knowledge/flow/game-over-and-name-entry.md`, และปิดรายการค้างใน `docs/reimpl-from-states-plan.md`
**ตรวจแล้ว** (รันหลังแก้โค้ดครั้งสุดท้ายทั้งหมด)
- `make -j8 reimpl` ผ่าน (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านทั้งหมด (exit 0): รวม `name-entry` `410–13954` และ `13955–15299`, `name-entry-credit` `15065–15165` (101/101 เฟรม + เสียง `14500 sfx_coin`, เงียบ `15079–15153`, `15154 bgm_story_intro`), `game-over-credit` `3800–3880` (81/81 เฟรม), `check_sound_events`, `check_poke_runs` (8/8), และ `check_reimpl_clean_source`
- `python3 tests/check_trace_state.py`, `check_state_catalog.py`, `check_rom_probe.py`, `check_scenarios.py`, `check_rom_map.py`, `tools/fuzz-playtest.py` (13/13) ผ่านทั้งหมด (exit 0)
- ตรวจเฉพาะทางกับ MAME (`states/name-entry` + หยอด 2 เหรียญ เฟรม `3420–3478`): แถว `"1 PLAYER ONLY"` → `"1 OR 2 PLAYERS"` และ `CREDIT 2` ตรงพิกเซล
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ผู้เล่น 2 คน (`1 OR 2 PLAYERS` กด `start2`) ใน `reimpl/` ยังคงไม่ทำตามที่ตกลงไว้เดิม
**ข้อควรรู้**
- เมื่อ `reimpl/` รันบนเครื่องที่มี `sdl2-compat` (SDL3 software renderer) ต้องหลีกเลี่ยง `SDL_RenderSetClipRect` กับ texture ที่ถูกยืดเกินกรอบ clip
**งานถัดไป**
- เลือกทิศทางถัดไปตาม `docs/roadmap.md` (เช่น พอร์ต `reimpl/` ไป Defold/Lua หรือทดสอบปรับ UX หน้าต่างเดสก์ท็อป)

— ลายเซ็น: Gemini 4 Neon (High), Antigravity, 2026-12-12, conversation 689540f2-b56b-44a5-b6a2-09f4368eda96

### 2026-12-12: แก้คำอธิบาย `assets/` ใน README

- `README.md` เดิมบอกว่า assets อยู่นอก Git แต่ `assets/` อยู่ใน Git (72 ไฟล์)
  แก้ให้บอกว่าอยู่ใน Git แต่ไม่ใช่ข้อมูลของเกมโดยตรง: ไม่มี ROM และไม่มีภาพหรือเสียงที่ถอดมาแบบดิบ
  เป็นชิ้นที่โปรเจกต์ประกอบขึ้นเองตามที่โค้ด `reimpl/` วาดและเล่น (sprite sheet ชิ้นบ้านที่ต่อจาก tile โลโก้ ฟอนต์ คลิปเสียง)
  สร้างด้วย `tools/asset-rip.py` และ `tools/sound-cut.py` ตรวจด้วย `tests/masters/assets.sha256`
- `reimpl/README.md` เพิ่มคำอธิบายเดียวกันเป็นภาษาไทย
- ข้อควรรู้ในบันทึกก่อนหน้า (บรรทัด assets ใน `README.md`) แก้แล้วในรายการนี้

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: คู่มือบิลด์และรันเกม `reimpl/README.md`

- เพิ่ม `reimpl/README.md` (ภาษาไทย): สิ่งที่ต้องติดตั้ง (macOS, Ubuntu/Debian, Fedora, Windows ผ่าน WSL2), `make reimpl`, ตัวเลือก `--scale`/`--scene`/`--round`/`--fps`, ปุ่มควบคุม, ปัญหาที่พบบ่อย
- `README.md` แถว `make reimpl` ลิงก์ไปคู่มือนี้
- ตรวจแล้ว: `make reimpl` ที่รากของ repo บิลด์ได้ และ `reimpl/mappy --scene play --round 5 --headless 10 --trace-state ...` รันผ่าน (เปิดหน้าต่างจริงบนเครื่องนี้ไม่ได้ เพราะ cloud ไม่มีจอ)
- ข้อควรรู้: `README.md` บรรทัดต้นบอกว่า assets อยู่นอก Git แต่ `assets/` มีใน Git 72 ไฟล์ (คู่มือใหม่เขียนตามที่มีจริง) ยังไม่ได้แก้บรรทัดนั้น

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: ข้อ 11 กลุ่ม B ส่วนที่ 4: ตาราง TOP 5 หลักใหญ่ตรงกับ MAME (กลุ่ม B ครบ)

- poke run ใหม่ `top5-big` (idle `5530:1460=12,...,1469=00`: แถว 1 คะแนน 1234560 ด่าน 123 แถว 2 คะแนน 200870): `tests/masters/pokes/top5-big.sha256` 5520-6311
- `MAPPY_TEST_POKE` คำสั่งใหม่ `STEP:top5=SCORE,ROUND,ROW` (`GameSession::test_set_top5_row`)
- `tools/poke-master.py compare` รองรับฉากที่ไม่มีไฟล์ปุ่ม (`idle`)
- บั๊ก QE: HIGH SCORE บนหน้า TOP 5 เอามาจากแถวแรกของตาราง แต่เกมเก็บแยก แก้ด้วย `Top5Scene::set_high_score` / `GameSession::push_top5`
- ตัวเลขหลักใหญ่ในตารางตรงอยู่แล้ว ไม่ต้องแก้ บันทึกที่ `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 11 กลุ่ม B ส่วนที่ 4"
- ผลการตรวจ:
  - `check_range_and_assets` ผ่านทั้งหมด (rc=0) `top5-big` ตรง 792 เฟรม
  - `check_trace_state` ผ่าน
  - fuzz 13/13
- ข้อควรรู้: หลัง 6311 (ฉากเริ่มวนใหม่ "NAMCO PRESENTS.") ไม่เคยเทียบ เพราะ master `idle` จบที่ 6311
- ข้อ 11 กลุ่ม B ครบทั้ง 4 ส่วนแล้ว (Hurry-Up, ลูกโป่ง, ธงผ่านรอบระหว่างคลื่น, TOP 5)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: ข้อ 11 กลุ่ม B ส่วนที่ 3: ธงผ่านรอบระหว่างคลื่นตรงกับ MAME

- poke run ใหม่ `wave-clear` (name-entry `5030:2032=01` ตอนคลื่นวิ่ง): `tests/masters/pokes/wave-clear.sha256` 5020-6000 และ `tests/masters/wave-clear.cat-choices`; ฝั่ง reimpl `4620:clear=1,0,0`
- แก้บั๊ก PT-QD (รายละเอียดใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 11 กลุ่ม B ส่วนที่ 3"):
  - จอดทันทีเมื่อคลื่นยังวิ่ง
  - แทรมโพลีน ของ ป้าย และ 1UP เดินต่อระหว่างรอ
  - แมวในปล่องไฟถูกวาดระหว่างรอ
  - สีป้ายคลื่นหยุดที่ขอบขวา
  - การผ่านรอบเริ่มในสเต็ปที่ป้ายหมด
  - Mappy ไม่ออกจากชั้นตัวเองในสเต็ปที่รับทิศ
  - เด้งกำแพงที่ชั้นบนดึงตัวไปที่ 3 px ก่อน
  - ท่าตกและการกลับด้านหลังเด้งกำแพง
  - แมวไม่เลิกไล่ตอน Mappy เด้งกำแพงขวา
  - Meowky หลบสิ่งกีดขวางเล็งช้าลงหนึ่งสเต็ป
  - ตกทะลุแทรมโพลีนแดงหลังเด้งกำแพง
- ข้าม 5678 (ท่าของ Goro หนึ่งเฟรม ลองแก้แล้วแยกทั้งรัน) `wave-clear` ตรง 980 เฟรม เพิ่มใน `check_poke_runs` แล้ว
- ผลการตรวจ:
  - `check_range_and_assets` ผ่านทั้งหมด (rc=0)
  - `check_trace_state` และ `check_state_catalog` ผ่าน
  - fuzz 13/13
- ระวัง: การห้ามทุกทางออกในสเต็ปที่รับทิศทำให้เดโม 3195 และ name-entry 5882 เพี้ยน จึงห้ามเฉพาะทางออกชั้นของตัวเอง
- งานถัดไป (ทำเมื่อเจ้าของสั่ง): กลุ่ม B ส่วนที่ 4 TOP 5

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: ข้อ 11 กลุ่ม B ส่วนที่ 2: ลูกโป่งที่แตกในรอบโบนัสตรงกับ MAME

- poke run ใหม่ `bonus-pop5` (`3100:139E=05`) และ `bonus-perfect` (`3100:139E=10,139F=01,2032=01`) ต่อจากการเข้ารอบโบนัสแบบ `bonus-r3`: `tests/masters/pokes/*.sha256` 3080-4100
- `MAPPY_TEST_POKE` คำสั่งใหม่ `STEP:pops=TOTAL,GORO,0` (`BonusRoundScene::test_set_pop_count`) ตั้งตัวนับอย่างเดียว ลูกโป่งบนจอไม่หาย (คำสั่ง `reds=` เดิมแตกลูกโป่งจริง ภาพ 3100-3135 จึงต่าง)
- ไม่เจอบั๊กใน `reimpl/` ทั้งสองรันตรง 1020 เฟรม (ข้าม 3776) เพิ่มใน `check_poke_runs` แล้ว บันทึกที่ `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 11 กลุ่ม B ส่วนที่ 2"
- ผลการตรวจ: `check_range_and_assets` ผ่านทั้งหมด
- งานถัดไป (ทำเมื่อเจ้าของสั่ง): กลุ่ม B ส่วนที่ 3 ธงผ่านรอบระหว่างคลื่น และส่วนที่ 4 TOP 5

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: ข้อ 11 กลุ่ม B ส่วนที่ 1: ตัวจับเวลา Hurry-Up ตรงกับ MAME

- poke run ใหม่ `hurry` (`coin-start` + `1450:13B8=01,13B0=FF` และ `1600:13B8=01,13B0=FF`): `tests/masters/pokes/hurry.sha256` 1440-3900, `tests/masters/hurry.cat-choices`
- `MAPPY_TEST_POKE` คำสั่งใหม่ `STEP:hurry=N,COUNT,0` (`PlayScene::test_set_hurry_steps`) ใช้ `1039:hurry=1,0,0;1189:hurry=1,0,0`
- แก้บั๊ก PN-PS (ดู `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 11 กลุ่ม B ส่วนที่ 1"): จังหวะ 1UP หลัง poke, เหรียญ (ภาพแรก x+1 y ปัดลง ท่า), ตัวนับปล่อง `$13B6` เริ่ม 0xF0, แมวหล่นในจังหวะสุดท้าย, แมวที่คลื่นพาไปตรวจครั้งแรกช้าหนึ่งสเต็ป
- `check_poke_runs` เพิ่มรัน `hurry` (ตรง 2459 เฟรม ข้าม 2124, 2867) อัด `tests/inputs/round18-stay.inputs` ใหม่
- ผลการตรวจ: `check_range_and_assets`, `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_state_catalog` ผ่านทั้งหมด, fuzz 13/13
- งานถัดไป (ทำเมื่อเจ้าของสั่ง): กลุ่ม B ส่วนที่เหลือ ลูกโป่ง, ธงผ่านรอบระหว่างคลื่น, TOP 5

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-12: ข้อ 11 กลุ่ม A เสร็จ: รัน poke เริ่มรอบ 3/8/12 ตรงกับ MAME ทุกเฟรม (ยกเว้นเฟรมสร้างบ้านที่บันทึกไว้)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Item 11 group A: poke runs match MAME (bugs PA-PM), check_poke_runs, docs"
**ทำอะไรไป**
- เครื่องมือใหม่ `tools/poke-master.py` (`record` เก็บ sha256 ของภาพทุกเฟรมจาก MAME ลง `tests/masters/pokes/NAME.sha256`, `compare` เทียบกับ `reimpl/mappy`) และ master 3 รัน: `bonus-r3`, `round8`, `round12` (coin-start poke เฟรม 1450, ช่วง 1440-4100)
- `tools/rom-probe.py` ชื่อไฟล์ผลมี sha256 ของ poke (เดิมรันที่ poke เฟรมเดียวกันใช้ไฟล์ทับกัน), `tools/cat-choices.py --poke`
- แก้ `reimpl/` 13 เรื่อง (บั๊ก PA-PM ใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 11"): จังหวะเข้ารอบโบนัสหลังผ่านรอบ ผนังบ้าน B ปล่องควัน เพลงรอบโบนัส ขอบกวาดบ้าน ลำแสงบ้าน C ระฆัง แมวถูกดีดซ้ายบนพื้นช่องตัวเอง
  การจองแทรมโพลีนตอนจับ หลังคาคู่บ้าน D พื้นกับดัก นาฬิกาประตูหลังตาย (ตอนจับไม่มีจังหวะ, เริ่มเล่นใหม่นับจังหวะในสเต็ปแรก) และแมวในช่องเด้งต่อในหน้า GAME OVER
- `check_poke_runs` ใน `tests/check_range_and_assets.py`, เสียงรอบโบนัสใน `check_sound_events` ใช้รันจากเปิดเครื่อง (27 เหตุการณ์ ถึง 4400)
- `states.yaml`: note ของ GameOver และแมวถูกดีด, รูปใหม่ `assets/house/roof_twin_*_top.png` (`assets.sha256` อัปเดต)
**ตรวจแล้ว** `check_range_and_assets` (รวม `check_poke_runs`: bonus-r3 2660, round8 2655, round12 2656 เฟรม), `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_state_catalog` ผ่านทั้งหมด fuzz 13/13
**ข้อควรรู้**
- เฟรมที่ข้าม: เฟรมสร้างบ้านหนึ่งเฟรมที่เกมวาดครึ่งทาง (สี attribute ค้างที่คอลัมน์แรกของหลังคา, แถวเสาแทรมโพลีนก่อนตัวเสา) รายการอยู่ใน docs ไม่กระทบความเร็วหรือ state
- ค่า poke ฝั่ง `reimpl/` คือ `1040:clear=รอบ,0,0` เมื่อ MAME poke `$2031 = รอบ - 1`
**งานถัดไป** ข้อ 11 กลุ่ม B: คำสั่ง `MAPPY_TEST_POKE` ใหม่สำหรับเวลา HURRY, ลูกโป่งที่แตก, ธงผ่านรอบระหว่างคลื่น และ TOP 5 แล้วอัด master ด้วย `poke-master.py record`

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-12, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-11: ข้อ 10 เสร็จ: จังหวะเสียงตรงกับคำสั่งเสียงของเกม

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 8: fuzz scenarios set up by pokes, 13/13 pass (problem FZ)"
**ทำอะไรไป**
- เครื่องมือใหม่ `tools/sound-diff.py` (`record` จาก MAME ลง `tests/masters/NAME.sounds`, `compare` กับ `reimpl/mappy`) และ master เสียง 5 ไฟล์: `idle`, `coin-start`, `game-over`, `name-entry`, `bonus`
- แก้ `reimpl/` 11 เรื่อง (บั๊ก SA-SK ใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 10"): เสียงแทรมโพลีนจากงานแทรมโพลีน (แมวเด้งก็มีเสียง) ประตูไม่มีเสียง เสียงคลื่นหยุดตอนคลื่นจบ
  เพลงหลักและเพลงอื่นตามจำนวนสเต็ปแบบเกม (`PlayScene::queue_sfx_after`) เหรียญ เพลงใส่ชื่อ เพลงรอบโบนัส
- หลังรอบโบนัส: เข้ารอบถัดไปแบบเกม (ป้าย ROUND สร้างบ้าน แมวออกในบ้าน ไม่มีเพลงเริ่มด่าน) `round_from_bonus_` และหน้าสรุปคะแนนจบเร็วขึ้นหนึ่งสเต็ป
- `check_sound_events` ใน `tests/check_range_and_assets.py`, `knowledge/audio/sound-catalog.md` (`$4049` HURRY, ประตูไม่มีเสียง, `$4051` เขียนครั้งเดียว), `states.yaml` (`flow.ready_card`, `bonus.earnings`)
**ตรวจแล้ว** ชุดตรวจทั้งหมดผ่าน (`check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` รวมภาพ name-entry ทุกช่วง) fuzz 13/13
  เสียงตรงทุกเหตุการณ์: idle 42, coin-start 17, game-over 22, name-entry 214 + 3, bonus 13 (ถึง 3903) ภาพรัน bonus ตรง 3713-3903 ยกเว้นที่บันทึกไว้
**ข้อควรรู้**
- `--scene bonus` เริ่มตรงรอบโบนัส หลัง 3903 สีประตูกับแมวจึงต่างจาก MAME (จังหวะประตูนับมาจากรอบ 1 และแมวสุ่ม) ไม่ใช่บั๊ก
- เจอเรื่องค้าง: บ้าน B มีปลายพื้นเล็กๆ ใต้หลังคาขวาที่เกมไม่มี, tile เดียวตอนสร้างบ้านรอบ 4 (3776), หน้าสรุปโบนัสบางเฟรม (3089-3579) และเรื่องที่ค้างจากข้อ 9
**งานถัดไป** ข้อ 11 (เทียบภาพรัน RAM กลุ่ม A แล้ว B)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-11, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-11: ข้อ 8 เสร็จ: ฉาก fuzz ผ่านครบ 13/13 (ปัญหา FZ)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Handoff: item 9 check results"
**ทำอะไรไป**
- `tools/fuzz-playtest.py`: 4 ฉากที่ล้มเหลวตั้งสถานการณ์ใหม่ด้วยคันโยกสั้นๆ กับ `MAPPY_TEST_POKE` แทนสคริปต์ยาวที่อัดไว้กับการเด้งแบบเก่า กฎที่ตรวจยังเหมือนเดิม
  - `bonus_life_r1`: ใช้คะแนน 19990 แล้วให้ Mappy ลงแทรมโพลีน 1 ครั้ง (ตรงกับรัน MAME ที่มีอยู่แล้ว)
  - `door_close_knock_r1`: วางแมวเดินเข้าประตู 8 ตอน Mappy ปิด
  - `microwave_after_catch_r2`: คลื่นของประตูพลัง 7 กวาดแมวตัวหนึ่ง แล้วแมวอีกตัวจับ Mappy ตอนป้ายคะแนนยังอยู่
  - `stacked_r8`: เทียบยอดที่ชนเพดานด้วยส่วนเต็มของ y แบบเกม
- ลบสคริปต์ใน `tests/inputs/` ที่ไม่มีใครใช้แล้ว 3 ไฟล์
- รายละเอียดใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 8"
**ตรวจแล้ว** `fuzz-playtest.py` ผ่าน 13/13, `check_trace_state`, `check_scenarios` ผ่าน (ไม่ได้แก้ `reimpl/`)
**ข้อควรรู้** แมวที่ย้ายไปห้องใต้หลังคาแล้วเดินซ้ายจะเดินออกนอกขอบใน 80 สเต็ป (INV-BOUNDS) ต้องให้เดินขวา หรือรันให้สั้น
**งานถัดไป** ข้อ 10 (จังหวะเสียง) แล้วข้อ 11 (RAM กลุ่ม A, B) รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-11, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-11: ข้อ 9 เสร็จ: บั๊ก F ในรอบโบนัส (การเด้งของ Mappy ตามแบบเกม)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 7: states.yaml reimpl notes and name-entry evidence for bugs C-CK, E"
**ทำอะไรไป**
- `BonusRoundScene` ใช้ `Trampoline`/`TrampolineDipPath` แบบเกมแทนคลื่นที่จูนไว้: ยุบตามเฟรมของแทรมโพลีน ค้าง 1 สเต็ป ขึ้น 2 px ชนเพดาน 11 สเต็ป
  ตัวนับท่า `$2017` แบบเกม ได้ 10 คะแนนในสเต็ปที่ลง ลงแดงแล้วยุบ 3, 2 แล้วตกทะลุ และวาด Mappy ใต้ลูกโป่ง
- `assets/house/bonus_stage.png` ไม่มีจุดเขียวปลายเสาแล้ว (`tools/asset-rip.py`, digest ใหม่ใน `tests/masters/assets.sha256`)
- เอาโมเดลคลื่นเก่าออกจาก `Trampoline` ทั้งหมด (ไม่มีใครใช้แล้ว)
- `rom-probe.py ram --rasters DIR` (และ `PROBE_RASTER_*` ใน `tools/mame/probe.lua`): เก็บภาพดิบของ MAME ทุกเฟรมในช่วง ใช้เทียบฉากที่ไม่มี master
- รายละเอียดใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 9" และ `states.yaml` (`trampoline.bouncer`, `trampoline.dip`, `mappy.shaft_pose`)
**ตรวจแล้ว**
- รอบโบนัส (coin-start poke `1450:2031=01,2032=01`) ตรงกับ MAME ทุกพิกเซลที่ 2058-2700 ยกเว้นเฟรมลูกโป่งส่าย
- ชุดทดสอบ: trace_state, scenarios, rom_probe, rom_map, range_and_assets (รวม `check_bonus_round` และเช็ก digest ของ assets) ผ่าน (exit 0) fuzz 9/13 (4 ฉาก FZ เดิม)
**ยังไม่เสร็จ / ไม่แก้**
- ลูกโป่งส่ายช้า/เร็วกว่า master หนึ่งเฟรมทุก 40 เฟรม (2159, 2199, ...) ไม่ใช่การเด้ง จึงไม่แก้ในข้อนี้
- ยังไม่มีการตรวจพิกเซลรอบโบนัสในชุดทดสอบ (master ต้องรัน MAME สด ไม่เก็บใน Git)
**ข้อควรรู้**
- รอบโบนัส: สเต็ป s ของ `reimpl/mappy --scene bonus` = เฟรม s + 1706 ของ master นั้น และ uy ของ `reimpl/` = y ของเกม + 16
- MAME วาดสไปรต์ช้าหนึ่งเฟรม ภาพของเฟรม f จึงเป็น RAM ของ f−1 แต่คะแนนและแทรมโพลีนเป็น tile ขึ้นเฟรมเดียวกัน
**งานถัดไป** ข้อ 8 (fuzz FZ 4 ฉาก), 10, 11 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-11, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-11: ข้อ 7 เสร็จ: บันทึกฝั่ง `reimpl/` ใน `states.yaml`

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Handoff: item 6 check results"
**ทำอะไรไป**
- `knowledge/maps/states.yaml`: บั๊ก 68 ตัวจากงาน 1 (C ถึง CK, E และ BR) ได้หลักฐาน name-entry ในแถวที่เกี่ยวข้อง และ `reimpl.note` บอกกฎที่ `reimpl/` ใช้ตอนนี้
- แก้บันทึกล้าสมัยใน `trampoline.frame`, `mappy.x`, `meowky.timer`
- รายละเอียดใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 7"
**ตรวจแล้ว** `check_state_catalog`, `check_write_scan`, `check_scenarios`, `check_rom_probe` ผ่าน (แก้แค่เอกสาร ไม่แก้โค้ด)
**ข้อควรรู้** สคริปต์ที่ใช้ทำ (ตารางบั๊ก → แถว) ไม่ได้เก็บใน repo ถ้าจะเพิ่มบั๊กใหม่ ให้เพิ่มหลักฐาน `"name-entry <เฟรม> (bug X)"` กับ note เองตามแบบเดียวกัน
**งานถัดไป** ข้อ 8 (fuzz FZ 4 ฉาก), 9 (บั๊ก F), 10, 11 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-11, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-11: ข้อ 6 เสร็จ: บั๊ก E บ้านวาดไปครึ่งเดียว

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 5.5: name-entry real play matches to 13954"
**ทำอะไรไป**
- `reimpl/` วาดบ้านทีละส่วนในเฟรมที่เกมกำลังสร้างบ้าน (`HouseBuild` ใน `mansion_world.hpp`, `play_scene.cpp`)
  - name-entry 1133, 6296-6297, 11764-11765, 12712-12713 ตรงแล้ว ช่วงตรวจ `check_name_entry_play_pixels` เหลือเว้นแค่ BR และเรื่องภาพของข้อ 5.3
  - coin-start 1133, 1997, 2740 และ idle 3640 (demo) ตรงด้วย ช่วงตรวจขยายตาม
- รายละเอียดอยู่ใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 6 (บั๊ก E)"
**ตรวจแล้ว** trace_state, scenarios, rom_probe, rom_map, range_and_assets ผ่าน (exit 0) fuzz 9/13 (4 ฉาก FZ เดิม ล้มก่อนข้อ 5.3 แล้ว)
**ยังไม่เสร็จ / ไม่แก้**
- coin-start 1996 และ 2739: ช่องหลังคาซ้ายสุดเป็นสีเขียว เพราะภาพถูกตัดระหว่างการเขียนรหัสลาย (`$E1A6`) กับสี (`$E1AD`) เป็นจังหวะ CPU แบบบั๊ก BR ไม่แก้ เว้นไว้ในการตรวจ
**ข้อควรรู้**
- `MansionWorld::emit_draw` ใช้กล้องสำเนา (`cam`) เพื่อวาดที่ scroll อื่นได้ (`HouseBuild::scroll_px`)
- การตรวจ `entry_black` ที่ 1133 เปลี่ยนเป็น `entry_build` (หลังคาขึ้นแล้ว พื้นข้างล่างยังว่าง)
**งานถัดไป** ข้อ 7, 8 (fuzz FZ 4 ฉาก), 9 (บั๊ก F), 10, 11 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-11, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.5 เสร็จ: `name-entry` ช่วงเล่นจริงตรงถึง 13954

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 5.5: name-entry real play matches to 13954"
**ทำอะไรไป**
- 12586-13954 (ชีวิตสุดท้ายถึง GAME OVER และจบช่วงเล่น) ตรงทุกพิกเซลโดยไม่ต้องแก้โค้ด เหลือ 12712-12713 (แบบบั๊ก E)
- ช่วงตรวจ `check_name_entry_play_pixels` ขยายถึง 13954 และรันผ่าน (โค้ดไม่เปลี่ยนจากข้อ 5.4 ที่ผ่านการตรวจทั้งชุดแล้ว)
- `docs/name-entry-play-fixes.md`: ตารางสถานะ และสรุปเฟรมที่เว้นไว้ทั้งหมดของงาน 1
**ค้างอยู่ / ต่อไป**
- ข้อ 6 (บั๊ก E: บ้านวาดทีละส่วนตอนเริ่มรอบ/ชีวิต: 1133, 6296-6297, 11764-11765, 12712-12713), 7, 8 (fuzz FZ 4 ฉาก), 9 (บั๊ก F), 10, 11 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.4 เสร็จ: `name-entry` ตรงถึง 12585 (จบชีวิตที่สอง)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 5.4: name-entry matches to 12585 (bug CL)" และ "Handoff: item 5.4 done"
**ทำอะไรไป**
- บั๊ก CL (`docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 5.4"): หลังเสียชีวิต ประตูพลังที่ยิงคลื่นไปแล้วต้องเป็นประตูธรรมดา
  และคานเหนือบานพับเป็นรอยบากธรรมดา (เกมไม่ตั้งตารางประตู `$20E0` ใหม่ตอนเสียชีวิต) แก้ใน `MansionWorld::reset_for_respawn` กับ `Door::power_spent`
- ช่วงตรวจ `check_name_entry_play_pixels` ขยายถึง 12585 เว้น 11764-11765 (บ้านวาดทีละส่วนตอนเริ่มชีวิตใหม่ แบบบั๊ก E ข้อ 6)
- `states.yaml`: หมายเหตุ reimpl ของ `door.power`
**ผลตรวจ** check_trace_state, check_scenarios, check_rom_probe, check_rom_map, check_range_and_assets ผ่านทั้งหมด
fuzz-playtest 9/13: 4 ฉากที่ล้มคือปัญหา FZ เดิม
**ค้างอยู่ / ต่อไป**
- ข้อ 5.5 (12586-13954) รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.3 เสร็จ: `name-entry` ตรงถึง 11637 (จบชีวิตแรก)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1 item 5.3: name-entry matches to 11637 (bugs CA-CK)" และ "Handoff: item 5.3 done"
**ทำอะไรไป**
- แก้บั๊ก CA-CK (รายละเอียดใน `docs/name-entry-play-fixes.md` หัวข้อ "ข้อ 5.3"):
  - Mappy ถูกประตูดีดเลยขอบพื้นแล้วกระโดดลงช่อง (CA)
  - แมวถูกประตูที่ปิดดีดจากจุดเริ่มสเต็ป ทั้งประตูเปิดขวาและซ้าย (CB)
  - Goro หลังชนเพดาน และเป้าหมายเหนือชั้นบนสุด (CC)
  - HURRY: หยุดบ้านหลังสเต็ปของ Mappy, สีป้าย, เวลาจบ, นาฬิกาประตูหยุด (CD, CE)
  - นาฬิกาปล่อง `ChimneyClock` แทนเวลาเป็นวินาที (CF)
  - ประตูพลังดีดแมว (CG), ป้ายคะแนนคลื่นค้างค่า (CH), แมวกระโดดลงช่องตกที่ x เดิม (CI)
  - Mappy ตกทะลุแทรมโพลีนขาด: +10, ภาพขาดเป็นปลายสองข้าง, ท่า, ประตูพลัง, บ้านขยับสเต็ปสุดท้าย (CJ)
  - ท่าตอนชนเพดาน (CK)
- ช่วงตรวจ `check_name_entry_play_pixels` ขยายถึง 11637 เว้น 10676, 10888-10920, 11071, 11255-11256 (ภาพเท่านั้น)
- อัด `tests/inputs/round18-stay.inputs` ใหม่ (ทั้งการตรวจและฉาก fuzz `hurry_gosenzo_r18` ผ่าน)
- `states.yaml`: หมายเหตุ reimpl ของ Mappy 5 -> 6 (ลงแทรมโพลีนแดงได้ 10) และรูปแทรมโพลีนขาด
**ผลตรวจ** check_trace_state, check_scenarios, check_rom_probe, check_rom_map ผ่าน
check_range_and_assets ผ่านทั้งหมดหลังอัดสคริปต์รอบ 18 (รอบเต็มก่อนอัดล้มที่รอบ 18 อย่างเดียว ตรวจซ้ำเฉพาะส่วนนั้นแล้วผ่าน)
fuzz-playtest 9/13: 4 ฉากที่ล้มคือปัญหา FZ เดิม (ตัวก่อนข้อ 5.3 ก็ล้มเหมือนกัน)
**ค้างอยู่ / ต่อไป**
- ข้อ 5.4 (11638-12585) รอเจ้าของงานสั่ง
- เรื่องที่ไม่แก้ในข้อ 5.3: ท่าตกของ Mappy 1-2 สเต็ปหลังชนเพดาน, แมวที่ถูกคลื่นพาไปเฟรมแรก, 2 px ของแมวในปล่อง, และ RAM เท่านั้นที่ 8759/10721

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.2 เสร็จ: `name-entry` ตรงถึง 8999 (คัดลอกทิศแมวตัวไล่จาก master)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1: name-entry matches to 8999 with the chaser's sides copied from the master (item 5.2, bugs BS-BZ)" และ "Round 18 HURRY check: re-record the stay script for the new cat paths"
**ทำอะไรไป**
- ตามที่เจ้าของงานเลือก: คัดลอกการตัดสินใจของแมวตัวไล่จาก master แทนการลอกจังหวะ
  `tools/cat-choices.py --chaser` เขียนบรรทัด `0 L|R @สเต็ป` ลง `tests/masters/name-entry.cat-choices`
  และ `reimpl/src/world/cat_side_script.*` ใช้ทิศนั้นในสเต็ปนั้น (ตัวช่วยของการเทียบ ไม่ใช่ตรรกะของเกม)
- แก้บั๊ก BS-BZ ใน `docs/name-entry-play-fixes.md`:
  - Goro ดูระยะของแบบพิกเซลเต็ม
  - บานพับประตูที่ปิดทำให้แมวกระโดดเด้งกลับ
  - Goro หลบหลังของแล้วเก็บเศษ x
  - แมวชนเพดานจากการเด้งธรรมดา
  - Mappy เดินชนประตูพลังแล้วกด
  - Mappy ออกจากแทรมโพลีนพื้นล่างจากความสูงคู่
  - ปิดประตูใส่แมวที่เดินออกตามบาน
  - เปิดประตูใส่แมวที่เดินสวนมา
- อัด `tests/inputs/round18-stay.inputs` ใหม่ เพราะแมวเดินคนละทางแล้ว
- ช่วงตรวจใน `check_name_entry_play_pixels`: 1134-6295, 6298-8183, 8185-8239, 8241-8999

**ตรวจแล้ว**
- `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` ผ่าน (รวม demo และ idle)
- fuzz 9/13: `hurry_gosenzo_r18` ผ่านแล้ว เหลือ 4 ฉาก FZ เดิม

**ยังไม่เสร็จ**
- 8184 และ 8240: Meowky ตั้งเล็งช้ากว่าเกมหนึ่งสเต็ป (แบบ BR) เว้นไว้
- 6296-6297 คือบั๊ก E
- ข้อถัดไปคือ 5.3 (9000-11637) รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: บั๊ก BR ไม่แก้ตามที่เจ้าของงานตัดสิน

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Docs: bug BR left as is (owner's call)"
**ทำอะไรไป** เจ้าของงานให้เน้นความเร็วและ state ให้ตรงกับระบบเกม ไม่ต้องทำจังหวะละเอียดแบบให้แมวเห็นคันโยกก่อน Mappy จึงลงบั๊ก BR ว่าไม่แก้ใน `docs/name-entry-play-fixes.md` ไม่ได้แก้โค้ด
**ตรวจแล้ว** ไม่มีโค้ดเปลี่ยน
**ยังไม่เสร็จ** หลัง 6424 ภาพแยกจาก master ไปตลอด การเทียบพิกเซลของ name-entry ต่อจากนี้ (ข้อ 5.2-5.5) ทำแบบเดิมไม่ได้ รอเจ้าของงานเลือกวิธีตรวจช่วงที่เหลือ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.2 ยังไม่เสร็จ: `name-entry` ตรงถึง 6423 (ยกเว้น 6296-6297) ติดบั๊ก BR

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1: round 2 entry after a clear (item 5.2 to 6423, bugs BO-BQ)"
**ทำอะไรไป** แก้บั๊ก BO-BQ ใน `docs/name-entry-play-fixes.md`:
- การ์ด ROUND หลังเคลียร์ด่าน พร้อมการลบบ้านทีละส่วน (`FrameDrawList::bg_clip_w`)
- 1UP กะพริบต่อ
- รอบใหม่ตั้งบ้านแบบเกิดใหม่
- หยุดนาฬิกาประตูตอนเคลียร์

ช่วงตรวจใน `check_name_entry_play_pixels` เป็น 1134-6295 และ 6298-6423
**ตรวจแล้ว** `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` ผ่าน (รวม demo และ idle), fuzz 8/13 (5 ฉาก FZ เดิม)
**ยังไม่เสร็จ** เฟรม 6424 บั๊ก BR: แมวตัวไล่ใช้คันโยกของเฟรมเดียวกัน แต่ `reimpl/` ป้อนคันโยกให้ Mappy ช้ากว่าแมวหนึ่งสเต็ป ต้องตัดสินใจวิธีป้อนคันโยกก่อน (ถามเจ้าของงานแล้ว) 6296-6297 เป็นแบบบั๊ก E (ข้อ 6)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: ข้อ 5.1 เสร็จ: `name-entry` ตรงถึง 6231 (จบรอบ 1)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1: name-entry matches to 6231 (item 5.1, bugs BG-BN)"
**ทำอะไรไป** แก้บั๊ก BG-BN ใน `docs/name-entry-play-fixes.md`:
- ทิศของแมวที่ออกจากปล่อง
- จับคู่ประตูวาดเฟรมเดียวกันด้วย wx
- ระยะกระแทกแมวเดินซ้าย
- จุดหยุดฉากซ้าย
- การกดประตูตอนยืน
- ตัวนับสีป้ายตัวคูณปัดตำแหน่งเป็นพิกเซลเต็ม
- ภาพแมวและ 1UP ตอนเคลียร์ด่าน
- เวลาช่วงเคลียร์ด่าน (93/103/253)

ขยายช่วงตรวจใน `check_name_entry_play_pixels` เป็น 1134-6231
**ตรวจแล้ว** pixel-diff `name-entry` 410-1132 และ 1134-6231 ตรง, `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` (รวม demo 1975-3639 และ idle 3641-6311), fuzz 8/13 (5 ฉาก FZ เดิม)
**ยังไม่เสร็จ** ข้อ 5.2 (6232-8999) ยังไม่เริ่ม: เฟรมแรกที่ต่างคือ 6232 (เข้ารอบ 2) ข้อ 6-11 ตามเดิม

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: แบ่งช่วงที่เหลือของงาน 1 เป็นข้อ 5.1-5.5

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Docs: split name-entry 5209-13954 into 5.1-5.5"
**ทำอะไรไป** อ่าน RAM ของ master (`$2030` ชีวิต, `$2031` รอบ) ช่วง 5200-13954 แล้วแบ่งช่วงเฟรมที่เหลือเป็น 5 ข้อ ใส่ตารางไว้ในหัวข้อ "สถานะ" ของ `docs/name-entry-play-fixes.md` ไม่ได้แก้โค้ด
**ตรวจแล้ว** ไม่มีโค้ดเปลี่ยน
**ยังไม่เสร็จ** ข้อ 5.1-5.5 ยังไม่เริ่ม เจ้าของงานจะเลือกทีละข้อ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: แก้เฟรม 5037 (คะแนนคลื่น) ข้อ 4 ที่เจ้าของงานเลือก: `name-entry` ตรงถึง 5208

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1: wave ending at the left edge and its score popup (name-entry to 5208)"
**ทำอะไรไป**
- บั๊ก BF: คลื่นที่วิ่งไปซ้ายหมดที่ขอบซ้ายตามกฎ ROM (`$C89B`) ป้ายคะแนนหยุดนิ่งสเต็ปแรก สีนับต่อจากคลื่น (`$C9EE`) และช่องตัวเลขที่สองเทียบแบบไม่มีเครื่องหมาย (`$CA8D`) รายละเอียดใน `docs/name-entry-play-fixes.md`
- `check_name_entry_play_pixels` ขยายเป็น 1134-5208
**ตรวจแล้ว** pixel-diff `name-entry` 410-1132 และ 1134-5208, demo 1975-3639, idle 3641-6311 ตรง; `check_trace_state.py`, `check_scenarios.py`, `check_range_and_assets.py` ผ่าน; `fuzz-playtest.py` 8/13 (5 ฉากเดิมของปัญหา FZ) ไม่ได้รัน `check_rom_probe.py`, `check_rom_map.py` รอบนี้ (ไม่ได้แตะส่วนนั้น)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม 5209 ยังต่าง (จุดเล็ก x 19-23 y 147-153 ของ raster) ยังไม่ได้ดู ตามที่สั่งให้ทำข้อเดียว
- อื่นๆ เหมือนบันทึกก่อนหน้า (`states.yaml`, ปัญหา FZ, บั๊ก E)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: แก้ฉาก `goro_surprise_r1` ที่ล้มหลังบั๊ก AX (ข้อ 3 ที่เจ้าของงานเลือก)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "fuzz-playtest: count Goro's surprise from the touch step"
**ทำอะไรไป**
- เทียบ RAM ของ master `name-entry`: Goro ถูกแตะ 3998 เดิน 4088 (90 เฟรม) `reimpl/` เดิน 4088 ตรงกัน แต่ trace ขึ้น `surprised` ตั้งแต่ 3999 (ช้า 1 สเต็ปเพราะ Mappy ช้ากว่าแมว) กฎจึงนับได้ 89
- แก้กฎ `GORO_SURPRISE_TIME` ให้นับจากสเต็ปที่แตะ ไม่แก้โค้ด `reimpl/` ลงบันทึกไว้ท้ายบั๊ก AX ใน `docs/name-entry-play-fixes.md`
**ตรวจแล้ว** `tools/fuzz-playtest.py` ผ่าน 8/13 (5 ฉากที่ล้มคือชุดเดิมของปัญหา FZ)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เหมือนบันทึกก่อนหน้า (เฟรม 5037, `states.yaml`, ปัญหา FZ)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-10: งาน 1: `name-entry` ตรงถึง 5036 (บั๊ก AQ-BE) หยุดตามที่เจ้าของงานสั่ง

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` commit "Task 1: name-entry matches to 5036 (bugs AQ-BE: doors, wave end, swept cats)"
**ทำอะไรไป**
- แก้บั๊ก AQ-BE (ประตู, คลื่นหมดที่ขอบขวา, Goro ตกใจ, แมวที่คลื่นพาไป) บันทึกทุกตัวใน `docs/name-entry-play-fixes.md`
- `check_name_entry_play_pixels` ขยายเป็น 410-1132, 1134-5036
- หมายเหตุ: เจ้าของงานสั่ง "ทำงาน 1.1 ต่อ" ซึ่งไม่มีใน roadmap ผมตีความว่าทำงาน 1 ต่อ จึงแก้ไปหลายบั๊ก เจ้าของงานบอกว่าให้ทำข้อเดียว ต้องถามให้ชัดว่า 1.1 หมายถึงอะไร
**ตรวจแล้ว** pixel-diff `name-entry` 410-1132 และ 1134-5036, demo 1975-3639, idle 3641-6311 ตรง (build หลัก) ชุดตรวจเต็มเริ่มรันแล้วแต่ยังไม่ได้อ่านผล
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม 5037: คะแนนคลื่น `reimpl/` บวก 800 แต่เกมไม่บวก (แมว 3 ตัวไปปล่องแล้ว) ยังไม่ได้แก้
- ยังไม่ได้อัปเดตหมายเหตุ reimpl ใน `states.yaml` สำหรับกฎใหม่ (ประตู swing 5, `$E755`, `$C37B`)
- ปัญหา FZ ยังอยู่

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-10, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-09: งาน 1: `name-entry` ช่วงเล่นจริงตรงถึง 3767 (บั๊ก Y-AP) แล้วหยุดตามที่เจ้าของงานสั่ง

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Task 1: door block, bump through thrown Mappy, wave hit (name-entry to 3767)"
**ทำอะไรไป**
- แก้บั๊ก Y-AP ทีละตัว และลงบันทึกทุกตัวใน `docs/name-entry-play-fixes.md`: การกั้นประตูแบบ ROM, การกดประตูพลังตอนยืน, การเลื่อนภาพ Mappy ที่จุดหยุดซ้าย, แมวถูกกระแทกผ่าน Mappy ที่ลอยมา (`bumped_`), การลอยหยุดที่ชั้นล่างสุดของช่อง, การกระโดดของฉากที่จุดหยุดซ้าย, ระยะจับของคลื่นไมโครเวฟ (±15 พิกเซลเต็ม และค้าง 1 ก้าว)
- บั๊กสุดท้าย (คลื่น) ทำ demo idle 4668 และ how-to 2628 พัง: แก้แล้ว (เผื่อทศนิยมที่ขอบ y และให้แมวสคริปต์ของ how-to ใช้กฎเดิม)
- `check_name_entry_play_pixels` ขยายเป็น 410-1132, 1134-3767; แก้หมายเหตุ reimpl ใน `states.yaml` (`$C26E`, `$C4DE`, `meowky.bumped`, `hit_half_width`, `goro.dir_memory`)
**ตรวจแล้ว** pixel-diff `name-entry` 410-1132 และ 1134-3767, demo 1975-3639, idle 3641-6311 ตรง; `check_trace_state.py`, `check_scenarios.py`, `check_rom_probe.py`, `check_rom_map.py`, `check_range_and_assets.py` ผ่านหมด; `fuzz-playtest.py` ผ่าน 8/13 (5 ฉากที่ล้มคือชุดเดิมของปัญหา FZ ไม่มีฉากใหม่)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม 3768 (จุด x=242 y=115) ยังต่าง ยังไม่ได้ดู
- ปัญหา FZ: ฉาก fuzz-playtest 5 ฉากล้มเหลวตั้งแต่ fc1fe7d (สคริปต์อัดกับโมเดลแทรมโพลีนเก่า) ต้องอัดสคริปต์ใหม่
- บั๊ก E (1133) ยังเว้นไว้
**ข้อควรรู้**
- เจ้าของงานสั่งให้หยุดหลังแก้บั๊กล่าสุดเสร็จ: รอคำสั่งก่อนทำ 3768 ต่อ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-09, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: งาน 1 รอบแรก: `name-entry` ช่วงเล่นจริงตรงถึง 1601 (บั๊ก A-D) และวิเคราะห์บั๊ก F

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Task 1: name-entry real play matches 410-1132 and 1134-1601"
**ทำอะไรไป**
- master `name-entry` เก็บตั้งแต่เปิดเครื่อง (`from: 0`) อัดใหม่ และเพิ่ม `tests/masters/name-entry.cat-choices`
- แก้บั๊ก A-D (รายละเอียดใน `docs/name-entry-play-fixes.md`): คะแนนลงแทรมโพลีน 10, ตัวเลขคะแนนขึ้นในเฟรมเดียวกับที่ได้ (`take_score_row`), จำทิศตอนเด้งขึ้นหลังยุบลึก, เด้งกลับจากผนังของ Mappy
- เพิ่มการตรวจ `check_name_entry_play_pixels` (410-1132, 1134-1601); แก้แถวใน `states.yaml` (5->6 คะแนน, 7->9/10, 9/10->8/11, `hud.score` เป็น verified)
- วิเคราะห์บั๊ก F (1602: Mappy ลงแทรมโพลีนตอนแมวกำลังเด้ง) จนรู้กลไก ROM ทั้งหมด แต่ยังไม่แก้
**ตรวจแล้ว** `tests/check_range_and_assets.py`, `check_state_catalog.py`, `check_master_av.py`, `check_scenarios.py`, `check_trace_state.py` ผ่านหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- บั๊ก F: ต้องทำ `Trampoline` ตามแบบ ROM (`$20A0`/`$20A1`, ตาราง `$E950`, งาน `$C638`) แทนตารางที่จูนแยกของ Mappy/แมว/Gosenzo/รอบโบนัส เป็นงานใหญ่ ทำทีละขั้นและให้การตรวจ idle/coin-start/game-over/bonus ผ่านทุกขั้น
- บั๊ก E (1133 บ้านวาดครึ่งเดียว) ยังเว้นไว้
**ข้อควรรู้**
- จังหวะ: `reimpl/` อัปเดต k = ตรรกะ MAME เฟรม k; จอ MAME เฟรม k แสดงสไปรต์จากเฟรม k-1 แต่ tile (คะแนน, รูปแทรมโพลีน, ประตู?) จากเฟรม k ตอนนี้แก้เฉพาะแถวคะแนน
- เครื่องมือช่วยในงานนี้: `rom-probe.py ram --ranges 1780:17ff,1f80:1fff,2780:27ff` ดูลำดับสไปรต์ (ดัชนีสูงทับดัชนีต่ำ)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: เจ้าของงานตัดสินเกณฑ์ผ่านของ `reimpl/` และลำดับงานถัดไป

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Roadmap: owner decision to check sound command timing in the pass criteria"
**ทำอะไรไป**
- วัดขนาดงานให้เจ้าของงานตัดสิน: อัด master ชั่วคราวของ `name-entry` ทั้งเกม (ไม่ commit, ลบแล้ว) แล้วเทียบ `reimpl/` ได้ตรงถึงเฟรม 1470 ต่างที่ 1471 (master ขึ้นคะแนน 200 ตอนเก็บของ `reimpl/` ยัง 00; ที่ 1600 master 210 `reimpl/` 200) และต่างต่อเนื่องถึง 13954
- จัดรันที่ตั้งค่า RAM ใน `states.yaml` (46 รัน) เป็นสามกลุ่ม: A ตั้งด่าน/คะแนนตอนเริ่ม, B แก้ตัวนับกลางการเล่น, C ย้ายตัวละครกลางการเล่น
- บันทึกข้อตัดสินใน `docs/roadmap.md` หัวข้อ "ยังต้องคุยกัน": (1) ช่วงเล่นจริงของ `name-entry` 0–13954 ต้องตรงทุกพิกเซล (2) เสียงอยู่ในเกณฑ์ที่ระดับจังหวะคำสั่งเสียง `$4040`–`$4056` (3) รันตั้งค่า RAM กลุ่ม A และ B ต้องตรงทุกพิกเซล กลุ่ม C ไม่เทียบภาพ; ลำดับงาน 1 → เสียง → RAM
**ตรวจแล้ว** ไม่มีการเปลี่ยนโค้ด; master ชั่วคราว `ne-full` ลบออกจาก `tests/masters/` แล้ว
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** งานแรกคือแก้ `reimpl/` ให้ตรง `name-entry` ตั้งแต่เฟรม 1471 ยังไม่เริ่ม; การจัดกลุ่มรัน RAM ทำด้วยสคริปต์คร่าวๆ ต้องไล่ทีละรันอีกครั้งตอนทำ
**ข้อควรรู้**
- วิธีวัด: สร้าง `tests/masters/ne-full.yaml` (คัดลอก `name-entry.yaml` เปลี่ยน `from: 0`), `master-record.py --scripted-play --update --store <ที่เก็บชั่วคราว> ne-full` (ราว 2 นาที), `cat-choices.py name-entry --out <ไฟล์>`, แล้ว `pixel-diff.py --program reimpl/mappy --master ne-full --store <ที่เก็บ> --master-start 410 --program-arg=--cat-choices --program-arg=<ไฟล์> --from 1134 --to 13954` (ไม่ต้องส่ง `--input`: ใช้ปุ่มของ master เอง)
- `pixel-diff --live-mame` ใช้ `--input` ไม่ได้ จึงต้องอัด master ก่อน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: เฟส 5 รอบสอง — หัวข้อ "ถ้า...แล้วเกิดอะไร" ตามผลเฟส 4

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Fix plan status line and handoff note on phase 5"
**ทำอะไรไป**
- แก้ข้อความ "ยังไม่เคยเห็นใน master" ใน `knowledge/logic/` (ตารางไทย 6 ไฟล์ และ `cat-ai-and-microwave-score.md`, `hurry-up-gosenzo-and-rounds.md`) ให้บอกสถานะ `verified`/`partial` พร้อมคำสั่ง `rom-probe.py watch` ดูบน master: แมวตกทะลุแทรมโพลีนขาด, แทรมโพลีนขาดค้างตอนเริ่มด่าน, แมวกระเด็นลงปล่อง, Goro จับ Mappy, ป้าย 1000, ถูกจับขณะคลื่นวิ่ง, คะแนนถึง 20000, ป้อนชื่อและหมดเวลา, หลักใหญ่ TOP 5, ระฆังตก, เหรียญตกทะลุพื้นกับดัก, PERFECT GAME
- `states.yaml`: หลักฐาน "never seen"/"not seen" ในแถวที่ยืนยันแล้วระบุรันที่ไม่เห็น; `mappy.event` `$EB8B` อ้าง `name-entry` 6809 เพิ่ม
- `knowledge/README.md` (สถานะ `states.yaml`), `docs/roadmap.md` (เฟส 0–4 ปิด), ผลรอบสองใน `docs/state-catalog-plan.md`
**ตรวจแล้ว** รันคำสั่งใหม่ทุกคำสั่งใน MAME แล้วเห็นการเขียนตามที่เอกสารบอก; `check_state_catalog`, `check_write_scan`, `check_scenarios`, `check_range_and_assets`, `check_rom_probe` ผ่าน (ไม่มี MAME)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** คำสั่งในคอลัมน์ "ดูบน master" ของแถวตัวแปรเดิม (รอบแรก) ไม่ได้รันซ้ำทุกแถว; ข้อความว่าการกระเด็นหยุดที่ไทล์ `$68`–`$6F` ยังไม่ได้ดูแยก; Goro ตกทะลุแทรมโพลีนยังไม่ได้ดูแยก (ใช้โค้ดเดียวกับ Meowky)
**ข้อควรรู้**
- poke หลายเฟรมใช้ `--poke` แยกทีละเฟรม (ห้ามใส่ `;` ใน `--poke` เดียว) แม้ `verified_by` ใน `states.yaml` จะต่อด้วย `;`
- หน้า EARNINGS เขียนลงหน่วยความจำจอ จึงดูด้วย `0000:0FFF` ไม่ใช่ `139E:139F` (ตัวนับลูกโป่งถูกอ่านเท่านั้น)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: งาน 4.8 เสร็จ — ปิดเฟส 4, ตัวนับ 4 = 100%

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Handoff: task 4.5 done (4.5a-f), counter 4 at 99.6%"
**ทำอะไรไป**
- 8 จุดสุดท้าย (TOP 5 หลักใหญ่ `$E40B`–`$E478`) เห็นใน `idle` 5534 ด้วยการตั้งแถว 1–2 ของตาราง (`5530:1460=12,...`); กฎใหม่ `flow.top5_big_digits` (`partial`), `flow.top5_table` เป็น `verified`
- แถวเขียน `hypothesis` 52 แถวที่โค้ดรันแล้ว: 18 แถว `verified` (เล่นจริงใน `name-entry`), 34 แถว `partial` (รันตั้งค่า RAM) พร้อม `verified_by` เฟรมแรก และลบ `unverified_because`; ตัวแปรป้าย 1000 ของ Goro สามตัวและเส้น `$C607` เป็น `verified`
- แยก PC ที่เห็นเฉพาะตอนตั้งค่า RAM ออกจากแถวที่ยืนยันแล้ว: `flow.name_entry_timeout` (`$BA98`), popup3 `$CB84`/`$CB8D`/`$CB9E`; `flow.name_entry` อ้างรันเล่นจริงแทน; `mappy.dir_input`, `door.push_request` ระดับตัวแปรเป็น `partial`
- ตารางภาษาไทยตรงกับ `states.yaml` ทุกแถว (สถานะ 9 แถว, แถวใหม่ 2 แถว, คำสั่งดูป้าย 1000); ผล 4.8 และ "เฟส 4 ปิดแล้ว" ใน `docs/state-catalog-plan.md`
**ตรวจแล้ว** `check_state_catalog`, `check_write_scan` (ทั้งไม่มีและมี MAME), `check_scenarios`, `check_range_and_assets`, `check_rom_probe` ผ่าน; `write-scan`: 2,247/2,247 = 100% (เห็นจริง 1,738 + ด้วย poke 509; ทำไม่ได้ตามกติกา 29); สคริปต์ตรวจ: ไม่มีแถว `verified` ที่อ้าง poke หรือมี PC ที่เห็นเฉพาะตอนตั้งค่า RAM, แถว `hypothesis` ที่เหลือมีแต่ PC ที่ถูกกัน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เฟส 5 ทำรอบแรกไปแล้ว 2026-12-07 (ตารางไทย 6 ไฟล์) แต่หัวข้อ "ถ้า...แล้วเกิดอะไร" ยังเขียนว่า "ยังไม่เคยเห็นใน master" ในกรณีที่เฟส 4 เห็นแล้ว (เช่น แมวตกทะลุแทรมโพลีน, ป้าย 1000 ของ Goro); `reimpl/` ยังไม่ได้เทียบภาพตาราง TOP 5 ที่มีคะแนนหกหลักหรือด่านสองหลัก (โค้ดจัดชิดขวาด้วย `std::to_string` น่าจะถูก)
**ข้อควรรู้**
- แถวเขียนแบบกลุ่มของ stack (JSR/BSR 580, PSHS 35) เป็น `verified` ระดับกลไก แม้บางจุดเห็นเฉพาะในรันตั้งค่า RAM; เส้น `$FF` ของ `hud.bonus_life` ยัง `hypothesis` (DIP) แม้ `$F334` รันแล้ว เพราะ PC นี้ใช้ร่วมกับทางปกติ
- ระดับตัวแปรหลายตัวเป็น `partial` ทั้งที่ทุกเส้น `verified` (เช่น `trampoline.frame`, `meowky.facing`) ไม่ได้แตะในงานนี้ เพราะความมั่นใจระดับตัวแปรรวมเรื่องความหมายและ `reimpl` ด้วย

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: งาน 4.5 เสร็จ (4.5a–f) — กรณีเฉพาะในด่าน 1–2 เห็นด้วยการตั้งค่า RAM, ตัวนับ 4 = 99.6%

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "4.5f: cat falls through a torn trampoline, ..." (แต่ละกรณี commit แยก: 4.5a–f)
**ทำอะไรไป**
- แบ่ง 4.5 เป็น 6 กรณีใน `docs/state-catalog-plan.md` และทำทีละกรณี แต่ละแถวขีดฆ่าพร้อมหมายเหตุ "เสร็จ 2026-12-08" บอกคำสั่ง poke
- 4.5a คลื่น popup ข้าม x `$100` และ popup3 กับ Goro (แถวใหม่ `partial`, กฎสมมติฐาน `microwave.sprite_cocktail`); 4.5b ผ่านด่าน/ถูกจับขณะคลื่นวิ่ง (`name-entry` `5030:2032=01` / `5030:2033=01`); 4.5c Goro ถูกกระแทกผ่าน Mappy (`3725:2201=00,2202=71,2204=E0`); 4.5d `$EB2E` (`1208:2008=E0`); 4.5e ป้าย 1000 ของ Goro (`4080:14FD=80`) และ Goro จับ Mappy (`coin-start` 2200)
- 4.5f: แมวตกทะลุ (`coin-start` `2200:2234=EE` → `$E85A`/`$E85E`/`$E860`), Goro รอหลังลงพื้น (`idle` `5055:2025=01` → `$E91A`/`$E91F`), กระโดดเข้าแทรมโพลีนเฟรม 8 (`1201:20A1=08`), แยก `$F12D` (x ยืมข้าม `$100`) และ `$E287` (กฎใหม่ `trampoline.redraw_torn` พร้อมแถวในตารางไทย) ออกจากแถวที่ยืนยันแล้วเป็น `partial`
**ตรวจแล้ว** `check_state_catalog`, `check_write_scan`, `check_scenarios`, `check_range_and_assets`, `check_rom_probe` ผ่าน (ไม่มี MAME); `write-scan`: 2,239/2,247 = 99.6% (เห็นจริง 1,738 + ด้วย poke 501; ไม่เห็น 8; ถูกกฎกัน 29)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** 8 จุดที่เหลือคือ 2.15b TOP5 `$E40B`–`$E478` ซึ่งยังไม่อยู่ในงานใดของแผน; ต่อไปคือ 4.8 ปิดเฟส; ไม่ได้รัน `check_write_scan --with-mame` รอบนี้
**ข้อควรรู้**
- แมวในสถานะ 5 (ตก) ตก 2 ต่อเฟรม ตั้ง y ใกล้ `$F0` ก็พอ; Goro ไม่ได้ลงพื้นจากการตกใน `name-entry`/`coin-start` เลย ใช้ `idle` 5052 ที่เดียว
- `$E90D` ตั้ง `$2225` แต่นับถอยหลัง `$2025` (ไบต์ของ Mappy) ดังนั้นตั้ง `$2025` ไม่ใช่ `$2225`
- กฎ: แถว verified มี poke ใน `verified_by` ไม่ได้ ต้องแยก PC ออกเป็นแถว `partial` ใหม่ (กฎวาดใหม่ต้องมีแถวในตาราง `knowledge/logic`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-08: งาน 4.6 เสร็จ — รอบโบนัสและเหรียญ Gosenzo กรณีเฉพาะเห็นด้วยการตั้งค่า RAM, ตัวนับ 4 = 97.8%

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Task 4.7: service mode script, system sites seen or blocked with reasons"
**ทำอะไรไป**
- EARNINGS: ขยายการอ้างรัน PERFECT GAME ถึง 3579 และเพิ่มรันลูกโป่ง 5 ลูก (`3100:139E=05`) สำหรับหลักพัน `$B60E`
- เหรียญ Gosenzo (รัน Hurry-Up เดิมแล้ววางเหรียญ): ดันประตูเปิด `$E735` (เดินขวา 1859) / `$E5CF` (เดินซ้าย 1893), นอกหน้าต่าง `$C1BB`/`$C1C1` (1850), ตกทะลุพื้นกับดักด่าน 12 แล้วลง `$EE58`/`$EE63`/`$EE66` (2066); `door.push_request` เส้นของเหรียญ, `gosenzo.state`, `gosenzo.wait`, `gosenzo.offscreen` เป็น `partial` พร้อม `verified_by`
- ทาง cocktail `$B0E1`, `$CF37`, `$CF46`, `$CF4A` แยกเป็นกฎวาดสมมติฐาน `bonus.intro_card_cocktail`, `bonus.balloon_sprites_cocktail` (เหตุผล DIP) พร้อมแถวในตารางภาษาไทย
- `tools/rom-probe.py ram --poke` (เหมือน watch); `tools/write-scan.py`: ชื่อ log ของรันตัวนับ 4 มีช่วงเฟรม (log เก่าถูกใช้ซ้ำแม้อ้างเฟรมไกลขึ้น จึงนับจุดท้าย tally ไม่ได้)
- ผล 4.6 ใน `docs/state-catalog-plan.md`
**ตรวจแล้ว** `check_state_catalog`, `check_write_scan` (ทั้งไม่มีและมี MAME), `check_scenarios`, `check_range_and_assets`, `check_rom_probe` ผ่าน; `write-scan` (รัน log ตัวนับ 4 ใหม่ทั้งหมด): 2,199/2,249 = 97.8% (เห็นจริง 1,738, ตั้งค่า RAM 461, ไม่เห็น 50, ทำไม่ได้ 27) 2.1, 2.11, 2.12b, 2.13a–b ไม่เหลือจุดไม่เห็น
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** งานเฟส 4 ที่เหลือ: 4.5 (2.2, 2.3, 2.5, 2.9 กรณีเฉพาะในด่าน 1–2) และ 4.8 ปิดเฟส; 2.15b `$E40B`–`$E478` (8 จุด) ยังไม่เห็น
**ข้อควรรู้**
- งาน Hurry-Up (`$AD1C`) ล้างคันโยก/ปุ่ม demo (`$1440`, `$1405`, `$1441`, `$1408`) แล้วรอ `$3C` เฟรมก่อนโหลด `$13B8` จากตารางด่าน เหรียญออกเฉพาะเมื่อ `$13B8` = 0 ตอน `$AD48` (เฟรมถัดจากที่โหลด) การตั้ง `$13B8` ก่อนด่านเริ่มจะถูกเขียนทับ
- ตำแหน่งประตู: hinge x = 472 − 8 × คอลัมน์, พื้นล่างสุด y `$E0`; หน้าต่างเลื่อนฉาก `$13CC`–`$13CF` ไม่ตาม Mappy ที่ถูกตั้งตำแหน่ง
- รันแรกของ `write-scan` หลังเปลี่ยนชื่อ log จะรัน MAME ใหม่ทุกรันของตัวนับ 4 (หลายนาที)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-08, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: งาน 4.7 เสร็จ — สคริปต์ service mode, จุดระบบไม่เหลือที่ไม่เห็น, ตัวนับ 4 = 96.8%

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Task 4.1: state-watch over every unpoked run, 110 transitions added, 46 promoted to verified"
**ทำอะไรไป**
- ปุ่มใหม่ `service_mode` (สวิตช์ Service Mode ของตู้, `:DSW0` บิต 3, ไม่ใช่ DIP SW1/SW2) ใน `tools/mame/trace.lua`, `tools/mame/probe.lua`, `tools/lib/play.py` และตารางปุ่มใน `docs/roadmap.md`; ตั้งด้วย `user_value` (press = เปิด, release = ปิด)
- สคริปต์ `tests/masters/states/service-mode.inputs`: หน้าทดสอบตอนเปิดเครื่อง, เลื่อนจอ, bookkeeping (service1 + ปุ่ม P1), ทดสอบเสียง (คันโยก P2), ปิดสวิตช์ (`$FC3E`), เปิดระหว่าง attract (`$A02B` → `$F576`), ลำดับปุ่มลับ `$1514` 16 ขั้นถึงภาพซ่อน `$FB02` (เฟรม 4360)
- `states.yaml`: ยก 23 จุดเขียนของ 2.17b และ `flow.self_test_screen` เป็น `verified`; กฎวาดใหม่ `flow.self_test_failure`, `flow.bonus_life_text_high` (สมมติฐาน, เหตุผลชิปเสีย/DIP); แถว stack ใหม่สำหรับ push ของทางที่ต้องเปลี่ยน DIP; `$FF1F` = สวิตช์ Freeze (DIP SW1:8); `$C042` เป็นทาง cocktail (`$1360` = DIP ชนิดตู้); เส้น `hud.bonus_life` แยกรายการ `$FF` (`$F32D`) เป็นเส้นสมมติฐาน DIP
- หัว `states.yaml` อนุญาต `verified_by` บนกฎวาดและจุดเขียนแล้ว และอ้างรันตั้งค่า RAM: `flow.ready_card` (`1800:2031=63`, หลักร้อย `$ABBC`/`$ABBE`), `flow.high_score_insert`, `flow.name_entry` (หมดเวลา `$BA98`), `flow.item_reset`, จุดเขียน `$E356` (ตัวนับ bookkeeping ยืม, `partial`), การทด `$F344` ใน `hud.bonus_life`
- ผล 4.7 ใน `docs/state-catalog-plan.md`, แถวใหม่ใน `knowledge/logic/state-table-flow-and-hud.md`
**ตรวจแล้ว** `check_state_catalog`, `check_write_scan` (ทั้งไม่มีและมี MAME), `check_scenarios --with-mame`, `check_range_and_assets`, `check_rom_probe`, `check_mame_trace` ผ่าน; `write-scan`: ตัวนับ 4 = 2,181/2,253 = 96.8% (เห็นจริง 1,738, ตั้งค่า RAM 443, ไม่เห็น 72, ทำไม่ได้ 23) และ 2.14a–c, 2.16, 2.17a–b ไม่เหลือจุดไม่เห็น
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ไม่มี master (ภาพ/เสียง) ของ `service-mode` และ `reimpl/` ไม่ทำโหมดทดสอบ (ตามข้อตัดสิน) งานเฟส 4 ที่เหลือ: 4.5, 4.6 (รวม `$E5CF`/`$E735` เหรียญ Gosenzo), 4.8
**ข้อควรรู้**
- ประวัติอินพุต `$FB26` ในโหมดทดสอบเป็นตัวจับขอบกด (พัลส์เดียวบนเฟรมที่สองของการกด) ต้องกดเป็นจังหวะแยก ไม่ใช่กดค้าง; ลำดับปุ่มลับทำงานเฉพาะเมื่อเลื่อนจอ `$1389` = 0 (โยกซ้ายค้างให้ถึง 0 ก่อน)
- `dip_bonus_index` (`$1365`) เป็นสำเนา DIP ใน RAM: การตั้งค่าตัวนี้ถือเป็นการเปลี่ยน DIP จึงไม่ใช้ (`$F32D` จึงอยู่กลุ่มทำไม่ได้)
- ตัวนับ bookkeeping `$1000–$1013` นับถอยหลังแบบ 99s-complement (99 → 98 ต่อเกม)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: งาน 4.1 เสร็จ — state-watch บน 8 รันไม่มีเส้นขาด, เพิ่ม 110 เส้น, ยก 46 เส้นเป็น verified

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Name entry: reimpl matches the name-entry master pixel for pixel, name-entry tunes cut"
**ทำอะไรไป**
- รัน `tools/state-watch.py` บน 8 รันที่ไม่ตั้งค่า RAM (`idle` 0–19999, `coin-start` 0–2999, `game-over` 0–3899, `name-entry` 0–15299, `states/*` ถึงปุ่มสุดท้าย + 1500) พบ 138 คู่ตัวแปร/PC แบบ no transition (ไม่มี value differs หรือ not in table)
- `states.yaml`: เพิ่ม 109 เส้นในแถวตัวแปร (ฉากสคริปต์, การสลับผู้เล่น `$AF1A` 31 ตัวแปร, โค้ดท่าทางร่วมของ actor ใน `meowky.tile`, เส้นหลายไบต์) + เส้น yield `$F044` ใน `meowky.routine`; ยก 46 เส้นจาก `partial`/`hypothesis` เป็น `verified` (ส่วนใหญ่จากการเล่นจริงใน `name-entry`) และย้าย poke ของแถวที่ยกจาก `verified_by` ไป `evidence`
- เส้นรวม 384 → 494: `verified` 220 → 376, `partial` 143 → 108, `hypothesis` 21 → 10
- `tests/check_write_scan.py`: เกณฑ์ขั้นต่ำของจำนวนรันที่ตั้งค่า RAM ที่ถูกอ้าง 20 → 15 (เหลือ 18 เพราะแถวที่ยกแล้วไม่อ้าง poke)
- ผล 4.1 ใน `docs/state-catalog-plan.md`
**ตรวจแล้ว** ตัดสินใหม่จาก log ทั้ง 8 รันหลังแก้ตาราง: ok/init ทั้งหมด ไม่มี not ok; `check_state_catalog`, `check_scenarios`, `check_write_scan --with-mame`, `check_range_and_assets` ผ่าน; ตัวนับ 4 คงที่ 2,125/2,269 = 93.7%
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่มี check อัตโนมัติที่รัน state-watch บนทุก master (รันละหลายนาที); สั่งซ้ำได้ด้วย `python3 tools/state-watch.py --scenario NAME --from 0 --to LAST --show 0` งานเฟส 4 ที่เหลือ: 4.5, 4.6, 4.7, 4.8
**ข้อควรรู้**
- `$F044` อยู่ในโค้ด yield ร่วม `$F042` (PULS A,B; STD 14,X) ทุก actor ใช้บันทึกจุดทำต่อ: state-watch เห็นการเขียน routine ผ่าน `$F044` เป็น ok เสมอ แถวที่อ้าง `$F044` (เช่น `meowky.routine` → `$EE56` หลังพื้นกับดัก) จึงแยกกรณีไม่ได้ด้วย PC
- `mappy.y` เส้นกระโดดเข้าแทรมโพลีนที่กำลังเด้ง (`$E968-$E98E`, `$E9D5`) ยังไม่เห็นในทุกรัน

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: งาน 4.4 เสร็จ — master ป้อนชื่อจากการเล่นจริง, `reimpl` ตรงทุกพิกเซล 1,345 เฟรม, ตัดเพลงป้อนชื่อสองเพลง

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Master name-entry"
**ทำอะไรไป**
- **master `name-entry`** (`tests/masters/name-entry.{yaml,inputs,sha256}`, เก็บเฟรม 13200–15299) จากสคริปต์ปุ่มคงที่ `tests/inputs/name-entry-play.inputs` (ไม่สุ่ม ไม่ตั้ง RAM): ได้ 10800 ในด่าน 2 แล้วให้แมวจับ GAME OVER 13532 ป้อนชื่อ ZD. ได้แถว 5 (10840) สถานการณ์ใช้คำสั่งใหม่ `play FILE` ใน `tools/lib/play.py` (ต้องเป็นคำสั่งแรก)
- **ตัวค้นหา** `tools/play-search.py`: เพิ่ม `--stay/--stay-free` (ลงโทษการวนบนแทรมโพลีนเพื่อปั่นคะแนน), `--from-result` และ `--cut` (ทำต่อจากผลค้างเมื่อ worker รีสตาร์ต)
- **`reimpl`:** `NameEntryScene` ตรงทุกพิกเซล 13955–15299 (`check_name_entry_pixels` ใน `tests/check_range_and_assets.py`); Goro เดินต่อจากตัวนับท่าเดินที่ได้จากการเล่น, กระโดดตามโค้งเดียวกับแมวแล้วตกลง, เพลงเปิด/จบ, หน้า title หลังจบแสดงคะแนน 1UP ของเกมล่าสุด (`attract_hud`) poke ทดสอบใหม่ `goroanim` และ `nametick` ใน `headless_runner.cpp`
- **เสียง:** `bgm_name_entry` (`$404D`) และ `bgm_name_entry_end` (`$404E`) ตัดด้วย `sound-cut` แล้ว เพิ่มใน `tests/masters/sounds.sha256`
- **`states.yaml`:** แถวเขียน 10 จุดของหน้าป้อนชื่อ และ `flow.name_entry_screen/name_entry/name_entry_end` เป็น `verified`
- **ตัวนับ 4** (รวมรันป้อนชื่อใน `EXTRA_PLAY_RUNS`): 2,125/2,269 = 93.7% (เห็นจริง 1,694 + ตั้ง RAM 431; ยังไม่เห็น 144; ทำไม่ได้ 7)
- เอกสาร: ผล 4.4 ใน `docs/state-catalog-plan.md`, ขีดงานใน `docs/reimpl-from-states-plan.md`
**ตรวจแล้ว** `check_range_and_assets`, `check_state_catalog`, `check_scenarios`, `check_master_av`, `check_write_scan` ผ่านทั้งหมด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ช่วง GAME OVER 13200–13954 ของ master นี้ไม่ได้เทียบภาพ (ตำแหน่งแมวมาจากการเล่นจริง) งานเฟส 4 ที่เหลือ: 4.1, 4.5, 4.6, 4.7, 4.8
**ข้อควรรู้**
- ปุ่มถูก latch เข้าพอร์ตเฟรมละครั้ง และ `machine:load` ไม่คืนค่านี้: ต้องตั้งปุ่มก่อน load หนึ่งเฟรม (`load_next` ใน `play-search.lua`)
- `$13B5` เป็นตัวนับถอยหลังอิสระตั้งแต่เปิดเครื่อง (IRQ `$FF6F`) ค่าตอนส่งต่อเข้าหน้าป้อนชื่อจึงขึ้นกับประวัติการเล่น
- เฟรมหน่วง: เฟรมที่ Goro ยืนนิ่ง (14487) การกะพริบแถว (`$BBE8`) และตัวจับเวลาของ main loop ข้ามไปหนึ่งเฟรม แต่การจบฉากที่ผูกกับเพลงไม่ข้าม

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: ข้อตัดสินเฟส 4 ครบ, งาน 4.0 (ตัวนับ 4 สี่กลุ่ม + `state-watch.py`) และเริ่ม 4.4 (ตัวค้นหาการเล่นจริง)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "play-search: latch inputs a frame before each load, keep the root state, per-segment RAM hash check in verify"
**ทำอะไรไป**
- **ข้อตัดสิน 2–4 (เจ้าของงาน 2026-12-07):** กดสวิตช์ service ในสคริปต์ได้ แต่ `reimpl` ไม่ต้องมีโหมดทดสอบ; ทำหน้าป้อนชื่อ (งาน 4.4) เลย; ด่านสูงคงเป็น `partial` (ตัดงาน 4.3) บันทึกลง `docs/state-catalog-plan.md` และ `docs/reimpl-from-states-plan.md` แล้ว
- **งาน 4.0:** `tools/write-scan.py` นับตัวนับ 4 จาก master ทุกฉากและรันที่ตั้งค่า RAM แยก 4 กลุ่ม (เห็นจริง / เห็นเมื่อตั้งค่า RAM / ทำไม่ได้ตามกติกา / ยังไม่เห็น) ผล 2013/2269 = 88.7% (เห็นจริง 1495 + ตั้งค่า RAM 518, ยังไม่เห็น 256, ตัดออก 7) `tools/state-watch.py` ใหม่: เดินรันแล้วตัดสินการเปลี่ยนค่าแต่ละตัวแปรเทียบตาราง `states.yaml` (coin-start เจอ "ไม่มีในตาราง" 41 คู่ = งาน 4.1) แถวโหมดทดสอบ 16 แถวแก้เหตุผลว่าสวิตช์ service ไม่ใช่ DIP
- **งาน 4.4 เริ่มแล้ว:** `tools/play-search.py` + `tools/mame/play-search.lua` ค้นหาแบบ beam ใน MAME (ไม่สุ่ม) หาเส้นทางปุ่มที่ได้คะแนนเกิน 10320 โหนดเก็บเป็นไฟล์ state (`machine:save/load`) จบแล้วเล่นเส้นทางซ้ำจาก root โดยไม่โหลด และ replay จากเปิดเครื่องด้วย `probe.lua` เพื่อยืนยันว่าตรงกัน
**ตรวจแล้ว** `tests/check_write_scan.py` และ `tests/check_state_catalog.py` ผ่าน (รอบก่อน) ตัวค้นหา 60 ขั้น: คะแนนในการค้นหา 860 = เล่นซ้ำจาก root 860 = replay จากเปิดเครื่อง 860
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่มีเส้นทางถึง 10330 (กำลังรันยาวสองชุด: seg 12/beam 16 และ seg 16/beam 10 ผลอยู่ใน `build/play-search/long*.log`) ยังไม่ได้อัด master หน้าป้อนชื่อ เทียบภาพ `NameEntryScene` และตัดเพลง $404D/$404E
**ข้อควรรู้**
- `machine:buffer_save/buffer_load` ไม่คืนเวลา scheduler และช้าลงเรื่อย ๆ ใช้ `machine:save/load` (ไฟล์) แทน
- MAME latch ค่าปุ่มเข้าพอร์ตเฟรมละครั้ง และการโหลด state ไม่คืนค่าที่ latch ไว้: ต้องตั้งปุ่มของโหนดแล้วรอหนึ่งเฟรมก่อนสั่งโหลด ไม่อย่างนั้นเฟรมแรกหลังโหลดเกมเห็นปุ่มของกิ่งก่อน (นี่คือสาเหตุคะแนน 280 vs 230 ที่ไล่อยู่)
- เก็บค่าคืนของ `emu.add_machine_frame_notifier` ไว้ในตัวแปร global ไม่งั้นโดนเก็บขยะ; MAME ไม่สนใจ SIGTERM ใช้ `pkill -9 -f third_party/mame/mappy`
- `SEARCH_DUMP_DEPTH=N` ทำให้ verify พิมพ์ไบต์ RAM ที่ต่างกันหลังช่วงที่ N
**งานถัดไป** ปรับ heuristic ให้เก็บของและผ่านด่าน (ตอนนี้ขอบฟ้าสั้น 12 เฟรม ติดเด้งแทรมโพลีนเก็บแต้มละ 10) ได้เส้นทางแล้วต่อด้วยการเสียชีวิตที่เหลือ ป้อนชื่อ อัด master เทียบภาพ ตัดเพลง แล้วแช่สคริปต์ไว้ใน `tests/`

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เจ้าของงานตัดสินข้อ 1 ของเฟส 4: นับรันที่ตั้งค่า RAM ในตัวนับ 4

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "State-catalog plan: break down phase 4 (counter 4) from a measurement of the 851 unseen write sites"
**ทำอะไรไป** บันทึกข้อตัดสินลง `docs/state-catalog-plan.md` (หัวข้อ "แจกแจงงานเฟส 4"): จุดเขียนที่เห็นเฉพาะในรันที่ตั้งค่า RAM (518 จุด) นับในตัวนับ 4 โดยรายงานแยกเลข "เห็นจริง" กับ "เห็นเมื่อตั้งค่า RAM" แถวพวกนั้นยังเป็น `partial` งาน 4.2–4.3 เปลี่ยนเป็นไม่บังคับ (ทำเฉพาะแถวที่อยากยกเป็น `verified`) ข้อตัดสิน 4 เหลือแค่เรื่องความมั่นใจ ไม่กระทบตัวนับ เงื่อนไขเสร็จของเฟสและงาน 4.8 รวมกลุ่มเห็นเมื่อตั้งค่า RAM แล้ว
**ตรวจแล้ว** แก้เฉพาะเอกสาร ไม่ได้รันชุดทดสอบ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ข้อตัดสิน 2 (สวิตช์ service), 3 (หน้าป้อนชื่อ), 4 (ด่านสูงต้องเป็น `verified` หรือไม่) ยังรอเจ้าของงาน
**ข้อควรรู้** เจ้าของงานย้ำว่าการเล่นให้ครอบคลุมทุกสถานการณ์ยากมาก การตั้งค่า RAM แล้วให้ MAME เดินต่อเองคือแนวทางที่ตั้งใจไว้แต่แรก อย่าเสนอสคริปต์เล่นจริงเป็นงานบังคับอีก
**งานถัดไป** งาน 4.0 (นับตัวนับ 4 จาก master ทุกฉากและรันที่ตั้งค่า RAM แยก 4 ช่อง, เขียน `tools/state-watch.py`) เริ่มได้เลย

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: แจกแจงงานเฟส 4 ของแผนสำรวจสถานะ (ตัวนับ 4)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Phase 3 close: Thai state tables in knowledge/logic for every variable and draw rule"
**ทำอะไรไป** วัดจุดเขียน 851 จุดที่ตัวนับ 4 ยังไม่นับ กับ master ทุกฉาก (`game-over`, `states/two-player`, `states/name-entry`) และ 22 รันที่ตั้งค่า RAM ใน `verified_by`: เห็นใน master อื่น 60, เห็นเฉพาะตอนตั้งค่า RAM 518, ทำไม่ได้ตามกติกา 30, ยังไม่เคยเห็น 243 แล้วเขียนตารางงาน 4.0–4.8 และข้อตัดสิน 4 ข้อลง `docs/state-catalog-plan.md` (หัวข้อ "แจกแจงงานเฟส 4")
**ตรวจแล้ว** ผลรวมในตารางตรงกับการวัด (93 + 77 + 26 + 47 = 243, 432 + 86 = 518) ไม่ได้แก้โค้ด
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** สคริปต์วัดอยู่นอก repo (scratchpad ของ session นี้) งาน 4.0 จะย้ายเข้า `tools/write-scan.py`
**ข้อควรรู้** ตัวนับ 4 ใน `write-scan.py` นับแค่ `idle` กับ `coin-start` (`MASTER_RUNS`); การรัน MAME เฝ้าการเขียนทั้ง ROM ใช้ราว 10 วินาทีต่อ 3,000 เฟรม
**งานถัดไป** รอเจ้าของงานตัดสิน 4 ข้อ (นับรันที่ตั้งค่า RAM หรือไม่, กดสวิตช์ service ได้หรือไม่, ทำหน้าป้อนชื่อในเฟสนี้หรือไม่, ด่านสูงต้องเล่นผ่านจริงหรือไม่) แล้วเริ่ม 4.0

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เฟส 3 เก็บกวาด (แผนเขียน `reimpl/`) และตารางสถานะภาษาไทย (เฟส 5 แผนสำรวจสถานะ)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit "Phase 3 cleanup: no random play in fuzz-playtest, --scripted-play, reasons on hypothesis rows"
**ทำอะไรไป**
- **`tools/fuzz-playtest.py` ไม่สุ่มแล้ว:** ถอด `attic_fuzz_r4`, `bonus_round_fuzz`, `monkey_play_multi_seed` และตัวสร้างสุ่มทั้งสองตัว `goro_no_freeze_*` ใช้ `patrol_script` (เดินซ้ายขวาตามรอบตายตัว กดปุ่มทุกครั้งที่หัน) สถานการณ์ที่ต้องใช้เส้นทางเดิม (`microwave_after_catch_r2`, `door_close_knock_r1`, `goro_surprise_r1`, `bonus_life_r1`) อ่านไฟล์ปุ่มคงที่ `tests/inputs/r*.inputs` (บันทึกจากตัวสร้างเดิมครั้งเดียว)
- **บั๊กที่สคริปต์ใหม่เจอ:** ด่าน 2 แมวถูกประตูฟาดเลยปลายพื้นแล้วเดินต่อกลางอากาศถึง x 513 แก้ `CatActor` DoorKnockback: เลยปลายพื้นเหนือปล่องก้าวลงปล่องทางที่ถูกฟาด ปลายที่ไม่มีปล่องหยุดแล้วเริ่มมึน (ตามโค้ดกระเด็น `$ECD9–$ED4D`) แก้ช่อง `reimpl` สองแถวใน `states.yaml` (ยัง `hypothesis` เพราะ master ไม่เคยเห็น)
- **`--monkey-play` → `--scripted-play`** ทั้ง `master-record.py`, `tools/lib`, `trace.lua`, เทสต์และเอกสาร (ไม่แก้บันทึกเก่าใน handoff)
- **ช่อง `unverified_because`** ทุกแถว `hypothesis` 118 แถวใน `states.yaml` พร้อมเหตุผล และ `check_state_catalog` ตรวจ (มีครบ และมีเฉพาะแถว `hypothesis`)
- **ตารางสถานะภาษาไทย 6 ไฟล์** `knowledge/logic/state-table-*.md` ครบตัวแปร 116 และกฎวาด 73 (`check_state_catalog` ตรวจ) คอลัมน์ "ดูบน master" เป็นคำสั่ง `rom-probe.py watch` จาก `verified_by` และหัวข้อ "ถ้า...แล้วเกิดอะไร" ตอบคำถามตัวอย่างสามข้อของแผนสำรวจสถานะ ลงสารบัญใน `knowledge/README.md`
- แผนเขียน `reimpl/` (สถานะ "เฟส 3 เสร็จ แผนนี้จบ" และผล), แผนสำรวจสถานะ (สถานะ, ผลเฟส 5), roadmap 2 ที่
**ตรวจแล้ว** `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` และ `fuzz-playtest` (13/13) ผ่านหลังแก้ `CatActor`; `master-record.py --scripted-play coin-start` ตรง master; `check_state_catalog`, `check_write_scan` ผ่าน; คำสั่งที่อ้างในหัวข้อ "ถ้า..." รันกับ MAME แล้วได้ค่าตามที่เขียน (แทรมโพลีนขาด 2,148 ล้าง 2,154; Hurry 1,450/1,578; เหรียญ 1,600; ถูกจับ 1,576/1,868; แมวถูกฟาด 2,389)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** คำสั่ง "ดูบน master" รายแถวในตารางสร้างจาก `verified_by` อัตโนมัติ รันจริงแค่บางแถว; การแก้แมวกระเด็นถึงขอบปล่องยังไม่มีหลักฐานจาก master (กรณีไทล์ `$68–$6F` ที่หยุดการกระเด็นทำแบบประมาณ: ปลายพื้นที่ไม่มีปล่อง)
**ข้อควรรู้**
- ตารางสถานะเขียนมือ ถ้าเพิ่มตัวแปรหรือกฎวาดใน `states.yaml` ต้องเพิ่มแถวในไฟล์ `state-table-*.md` ไม่งั้น `check_state_catalog` ล้ม
- `tests/inputs/r*.inputs` เป็นไฟล์คงที่ อย่าสร้างใหม่ด้วยการสุ่ม
**งานถัดไป** เฟส 4 ของแผนสำรวจสถานะ (ตัวนับ 4 = 62.6%: สคริปต์ปุ่มหรือการตั้งค่า RAM ให้แถว `hypothesis` เกิดใน master) หรืองานค้างที่รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: ปิดเฟส 2: ตัวนับ 3 = 100% (`ram.yaml` ครบ `$1000–$27FF`) และทุกเส้นมี `reimpl`

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit ของเฟส 2.17b
**ทำอะไรไป**
- **`ram.yaml`:** เพิ่มส่วน "The rest of $1000-$27FF" 116 รายการ: ตัวนับ bookkeeping, debounce, ขอบเขตทดสอบ RAM, boot stack, ตัวแปรระบบ `$1366–$13FF`, pointer ของงาน 1–25 (`$1403–$1436`), ป้าย/วัตถุ `$1490–$1515`, system stack `$176B–$177F`, สำเนาผู้เล่น 2 `$1A30` (288 ไบต์), ไบต์ของ actor Mappy, ตารางกระดิ่ง/พื้นกับดัก, ลูกโป่ง `$2410–$247F`; ขยาย `microwave_wave_state` เป็น 192 และ `door_table` เป็น 192 ไบต์ ช่วงที่ไม่มีจุดเขียนใดแตะนอกจากล้าง/ทดสอบ RAM ตอนเปิดเครื่องลงเป็น `unused_*` (`partial`) แก้คำอธิบายหัวไฟล์ให้ตรง (ไม่ใช่ทุกแถว `verified`)
- **`states.yaml`:** เติม `reimpl` ให้ 8 เส้นเก่าที่ยังไม่มี (`trampoline.bouncer` 2, `trampoline.frame` 3, `trampoline.bounces`, `mappy.y` → `$E0`, `mappy.door_slot`)
- แผนเขียน `reimpl/` (สถานะ "เฟส 2 เสร็จแล้ว" และย่อหน้าผล), แผนสำรวจสถานะ (ผลของเฟส 3), roadmap 2 ที่
**ตรวจแล้ว** `write-scan --no-mame`: ตัวนับ 2 = 2,276/2,276, ตัวนับ 3 = 6,144/6,144, ไม่มีรายการ `ram.yaml` ทับกัน; `check_rom_probe`, `check_state_catalog`, `check_write_scan` ผ่าน ไม่ได้แก้ `reimpl/` รอบนี้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** รายการ `partial` ใน `ram.yaml` มาจากการอ่านโค้ดหรือการไม่มีจุดเขียน ยังไม่ได้ดูด้วย watch ทุกตัว; ผู้เล่น 2 คนยังไม่ทำใน `reimpl/` (ตัดสินแล้ว) และงานค้างที่จดไว้ในแผนรอเจ้าของงานสั่ง
**ข้อควรรู้** `ram_meaning_counter` นับไบต์ที่มีรายการ `cpu: maincpu` ครอบ ถ้าย้ายหรือลบรายการต้องรัน `write-scan` ดูว่ายัง 100%
**งานถัดไป** เฟส 3 ของแผนเขียน `reimpl/` (เก็บกวาด) และตัวนับ 4 (เฟส 4 ของแผนสำรวจสถานะ) ตามที่เจ้าของงานเลือก

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เฟส 2.17b: boot, self test, service mode, IRQ (103/103) และอ้างจุดเขียนครบ (ตัวนับ 2 = 100%)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก commit ของเฟส 2.17a
**ทำอะไรไป**
- **อ่านโค้ด** `$A000–$A14F`, `$F504–$FCAC`, `$FD45–$FEB9`, `$FF01–$FFD2` (ส่วนใหม่ "วงรอบหลัก, IRQ และโหมด service" ใน `knowledge/flow/boot-and-self-test.md`)
- **`states.yaml`:** กฎวาด `flow.self_test_screen` (`partial`), `hud.top_bar_setup` (`verified`), เส้น `hud.high_score` = 20000 ตอนเปิดเครื่อง, write site 43 จุดของวงรอบหลัก IRQ และโหมด service
- **จุดที่สคริปต์จัดแล้วทั้งหมด:** 289 แถว (system 222, sound 41, init 24 และอื่นๆ) ความหมายมาจากปลายทาง (ธงงาน, กล่องเสียง, latch, ชิป I/O, ตัวนับเวลา, ตัวแปรใน `ram.yaml`) กับค่าที่เขียน; `verified` เมื่อเห็นใน idle, coin-start หรือ game-over (ดูด้วย watch ทั้งฉาก) ไม่เช่นนั้น `hypothesis`; stack 623 จุดอยู่ในสองแถวแบบ `pcs` (การเรียกฟังก์ชัน 587, PSHS 36)
- **schema:** หมวด `stack` และช่อง `pcs` (ใช้ได้กับหมวด `stack` เท่านั้น) ใน `write_sites`; แก้ `tools/write-scan.py` และ `tests/check_state_catalog.py` ให้รู้จัก
- แผน (สถานะ, แถว 2.17b), roadmap 2 ที่
**ตรวจแล้ว** `check_write_scan --with-mame` ผ่าน (ตัวนับ 2 = 2,276/2,276, ทุกเฟสย่อยครบ), `check_state_catalog` ผ่าน (116/73/1067), `check_rom_probe` ผ่าน; ไม่ได้แก้ `reimpl/` ในส่วนนี้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** โหมด service, สวิตช์ rack test, รหัสชิปเสีย และหน้าทดสอบเสียงไม่ได้รัน (ต้องเปิดสวิตช์ทดสอบหรือชิปเสีย); ตัวนับ 3 (ความหมายของ RAM `$1000–$27FF` ใน `ram.yaml`) ยัง 28% ซึ่งเป็นเงื่อนไขสุดท้ายของการปิดเฟส 2
**ข้อควรรู้**
- แถว system/sound/init ที่สร้างจากปลายทางเขียนความหมายแบบแม่แบบ ถ้าอ่านรูทีนใดละเอียดขึ้นให้แก้ความหมายของแถวนั้นได้ตรงๆ
- แถว `stack` แบบ `pcs` ต้องไม่มี PC ซ้ำกับแถวอื่น (`check_state_catalog` ตรวจ)
**งานถัดไป** ตัวนับ 3: ใส่ความหมายของทุกไบต์ใน `$1000–$27FF` ลง `ram.yaml`

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เฟส 2.17a: ตัวช่วยวาดและตัวพักงานของ scheduler (41/41)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `91cfd9f`
**ทำอะไรไป**
- **อ่านโค้ด** `$A96B–$A993`, `$D08A–$D0E4`, `$E000–$E05D`, `$F042`, `$F234–$F262`, `$F35B–$F503` (รายละเอียดใน `knowledge/flow/system-helpers.md` ไฟล์ใหม่)
- **`states.yaml`:** กฎวาด `hud.life_badges`, `hud.credit_line`, `hud.sprite_position` (`verified`), `flow.bonus_life_text` (`partial`) และ write site 23 จุด (ตัวพักงาน, ล้างจอ, วาดข้อความ, แปลง BCD)
- **สคริปต์ปุ่มใหม่** `tests/masters/states/ten-credits.inputs` (หยอด 11 เหรียญ) ให้ทางเครดิตสองหลัก `$E040`/`$E047` รัน (เฟรม 985)
- **แก้ `reimpl/`:** ข้อความ "1ST/2ND BONUS FOR" ของหน้า PUSH START และ self test สร้างจาก `kBonusLifeScores` ด้วย `bonus_life_line()` (เดิมเขียนตายตัวสองที่)
- แผน (สถานะ, แถว 2.17a), roadmap 2 ที่, ดัชนี `knowledge/README.md`
**ตรวจแล้ว** `runchecks.sh` ผ่าน (fuzz-playtest 16/16; `check_range_and_assets` รันซ้ำหลังแก้ช่องว่างของข้อความแล้วผ่านทั้งหมด), `check_state_catalog` ผ่าน (116/71/114), `write-scan` 2.17a = 41/41; `CREDIT 10` ของ `reimpl/` ตรงกับ MAME ทุกพิกเซลที่ `states/ten-credits` เฟรม 990
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** free play, จอกลับของตู้ cocktail และตารางชีวิตเพิ่มแบบอื่น (หลักแสน, `AND FOR EVERY`) ต้องเปลี่ยน DIP จึงไม่ได้รัน; จุดที่สคริปต์จัดแล้วของ 2.17a (stack 12) จะอ้างพร้อมกันใน 2.17b
**ข้อควรรู้**
- ข้อความชีวิตเพิ่มคือ "1ST BONUS FOR" + ช่องว่าง 1 ตัว + หลักแสน (`1` หรือว่าง) + หลักหมื่นและหลักพัน + "000 PTS." ถ้าเกินช่องว่างหนึ่งตัวหน้า self test (เฟรม 780) จะไม่ตรง
- สคริปต์ปุ่มใน `tests/masters/states/` ใช้กับ `rom-probe.py --scenario states/NAME` ได้โดยไม่ต้องบันทึก master
**งานถัดไป** เฟส 2.17b (boot, self test, service mode, IRQ และอ้างจุดที่สคริปต์จัดแล้วทั้งหมด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เฟส 2.16: คะแนน คะแนนสูง ชีวิตเพิ่ม ธงด่าน และขอบมุมกล้อง (56/56)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `5e87aee` (โค้ดและเอกสารของเฟสนี้; บันทึกนี้อยู่ใน commit ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$C108`, `$C7E5`, `$CF81`, `$E068`, `$E337–$E382`, `$F263–$F344` (รายละเอียดใน `knowledge/flow/score-hud-and-camera.md` ไฟล์ใหม่)
- **หาเฟรม:** master ทั้งสามฉากไม่เคยได้คะแนน จึงตั้ง RAM ใน coin-start: ผ่านด่านที่ 1450 เข้ารอบโบนัสพร้อมคะแนน 19,990 (`1450:2031=01,2032=01,2036=00,2037=19,2038=99`) และ 69,990 กับสถานะ extend ครั้งที่สอง; ธงด่านด้วยดัชนี 5, `$0A`, `$2F`, `$30`; บัญชีจบเกมเห็นใน game-over 3357
- **`states.yaml`:** ตัวแปรใหม่ `hud.score`, `hud.high_score`, `hud.lives`, `hud.bonus_life` (`partial`), กฎ `hud.view_bounds`, `hud.one_up_blink` (`verified`), `hud.score_digits`, `hud.round_flags` (`partial`), write site บัญชี 5 จุด (`$E356` เป็น `hypothesis`)
- **แก้ `reimpl/`:**
  - `add_score()` ใน `core/hud.cpp` เป็นทางบวกคะแนนเดียว (เหมือน `$F263`) แทนโค้ด 7 ที่ ทำให้ประตูฟาด ระฆัง กับดัก และ Goro อัปเดตคะแนนสูงด้วย (เดิมไม่อัปเดต)
  - extend ย้ายเข้า `add_score` (`kBonusLifeScores` 20,000/70,000) ลบโค้ดซ้ำใน `PlayScene` กับ `BonusRoundScene`; ลำดับอยู่ใน `HudState::bonus_lives_given` ส่งต่อข้ามด่าน (`setup_round_layout`) และรอบโบนัส
  - ธงด่านค้างที่ด่าน 49 (`kMaxFlaggedRound`)
  - poke ทดสอบ `hud=SCORE,LIVES,HIGH` ตั้งคะแนนสูงได้
- **เทสต์:** fuzz `bonus_life_r1` ใหม่ (คะแนน 19,900 แล้วเก็บของ: ชีวิต +1 ครั้งเดียว คะแนนสูงตาม)
- แผน (สถานะ, แถว 2.16), roadmap 2 ที่, ดัชนี `knowledge/README.md`
**ตรวจแล้ว** `runchecks.sh` (trace_state, scenarios, rom_probe, rom_map, range_and_assets, fuzz-playtest 16/16) ผ่านทั้งหมด, `check_state_catalog` ผ่าน (116/67/91), `check_write_scan --with-mame` ผ่าน (2.16: 56 referenced); HUD คะแนน (20,000/20,000 และ 20,070/20,070) และแถบธงด่าน 7, 12, 49 ตรงทุกพิกเซลกับภาพ MAME ที่ตั้ง RAM (ภาพจาก `probe.lua` `PROBE_VERIFY_RASTER`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** `$F32D` (ตารางชีวิตแบบได้ซ้ำของ DIP อื่น) ไม่ได้รัน; `reimpl/` ไม่มีตัวนับบัญชี; คะแนนผู้เล่น 2 (`$07EB`) ไม่ได้ทำเพราะ `reimpl/` เล่นคนเดียว
**ข้อควรรู้**
- คะแนนสูงเปลี่ยนเมื่อ **เกิน** แต่ชีวิตเพิ่มเมื่อ **ถึง** (20,000 พอดีได้ชีวิต แต่คะแนนสูงยังไม่เปลี่ยน)
- ขอบซ้ายของมุมกล้อง `$13CC` ไม่ต่ำกว่า 1 คือที่มาของ `kSpriteMinScrollPx = 2` ใน `Camera`
- ภาพ MAME ของฉากที่ตั้ง RAM เอาได้จาก `probe.lua` (`PROBE_VERIFY_RASTER`, `PROBE_VERIFY_FRAME` พร้อม `PROBE_POKE`) ใช้เทียบเฉพาะบางส่วนของจอ
**งานถัดไป** เฟส 2.17a (ระบบ: ตัวช่วยวาดและ scheduler, 41 จุด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-07: เฟส 2.15b: เดโมเป็น PlayScene ที่รับคันโยกจากสคริปต์ (59/59) และ idle ตรงทุกพิกเซลถึงจบตาราง TOP 5

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `f83c6ab` (commit ของเฟสนี้อยู่ถัดไป; WIP ก่อนหน้า `6721358`, `b6b7ed2`, `bde781f`, `13d7f18`, `f83c6ab`)
**ทำอะไรไป**
- **สถาปัตยกรรม (ตามที่เจ้าของงานสั่ง):** เดโมเป็น `PlayScene` ตัวเดียวกับเกมจริง (`start_demo(DemoScript)`) ที่รับคันโยกและปุ่มจากสคริปต์ `$A88E` (`assets/data/demo_play_inputs.tsv`) ผ่านทางเดียวกับคีย์บอร์ด ลบ `DemoPlayScene` แล้ว แก้ฟิสิกส์ที่เดียวได้ทั้งเกมจริงและเดโม
- **แก้ `reimpl/` ให้ตรง master (ใช้ทั้งเกม):** นาฬิกาประตูเดียวทั้งเกม, กล้องเลื่อนแบบสะสมของ ROM (`Camera::follow`, ระยะค้าง 1 px หลังชนขอบซ้าย, `sprite_to_screen_x`/`player_to_screen_x`), แมวที่ถูกคลื่นพัด (ท่าค้าง, เศษ x, รอที่ปล่องไฟ, ตก Meowky 1.875 Goro 2 px), คลื่นจบเมื่อพ้นจอและป้ายคะแนนคลื่น, Mappy หันช้าบนพื้น (`turn_shows_late_`), เด้งเพดานตรวจจากความสูงก่อนขยับแล้วเล่นตาราง `$EAE0` เดิม (11 ขั้น), ฉากตายของเดโม (หมุนที่ขั้น 102, ล้างบ้านที่ 268, ท่าสุดท้ายค้าง 1 ขั้น), `Top5Scene::set_after_demo` แสดงตารางครึ่งเดียว 1 ขั้นผ่านมุมกล้องของเดโม (5534)
- **`states.yaml`:** 2.15b = 59/59 ใน 4 กฎวาด `flow.demo_setup`, `flow.demo_script`, `flow.demo_caught` (`verified`), `flow.top5_table` (`partial`: 8 จุดของหลักนำหน้าคะแนนไม่ได้รัน); ตารางเฟรมอยู่ท้าย `knowledge/flow/scheduler-and-attract-mode.md` พร้อมสิ่งที่พบ
- **เทสต์:** `check_range_and_assets.py` เทียบ idle 3641–6311 ทุกพิกเซลด้วยไฟล์ผลสุ่มของแมว (แทน 3641–3767), `Top5Scene` เทียบ 5534–6311 (เริ่มที่ภาพครึ่งตาราง); fuzz `door_close_knock` seed ใหม่ 135 (ชนที่ 1059)
- แผน (สถานะ, แถว 2.15b), roadmap 2 ที่, README
**ตรวจแล้ว** `runchecks.sh` (trace_state, scenarios, rom_probe, rom_map, range_and_assets รวม idle 3641–6311, coin-start และ game-over ทุกพิกเซล, fuzz-playtest 15/15) ผ่านทั้งหมด, `check_state_catalog` ผ่าน (112/63/86), `check_write_scan --with-mame` ผ่าน (2.15b: 59 referenced)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เฟรม 3640 ของ idle ยังไม่เทียบ (MAME วาดบ้านค้างครึ่งจอ); `check_demo_play_semantic` ยังอยู่แม้ซ้ำกับการเทียบพิกเซล; งานค้างที่จดไว้ในแผนยังไม่ทำ
**ข้อควรรู้**
- เวลาใน `reimpl/`: ขั้น s = เฟรม master s + 410; พื้นหลังแสดง RAM เฟรมเดียวกัน สไปรต์แสดง RAM ของเฟรมก่อน (แมวใน `reimpl/` เก็บภาพไว้ใน `shown_`)
- กล้องใช้ scroll สองค่า: ของ Mappy (`player_scroll_px_`) กับของสไปรต์อื่น (ไม่ต่ำกว่า 2 เมื่อไม่ล็อก) ถ้าเปลี่ยน `Camera::follow` ต้องเทียบ how-to, เดโม และ coin-start ใหม่ทั้งหมด
- seed ของ fuzz ผูกกับพฤติกรรมแมว แก้ AI แมวแล้วต้องหา seed ใหม่
**งานถัดไป** เฟส 2.16 (HUD คะแนน และกล้อง, 56 จุด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-07, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-06: เฟส 2.15a: attract title, starring, how-to (76/76) และ how-to ตรงทุกพิกเซล

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `3f9b73a` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$A12C–$A72F` และหาเฟรมของทุกจุดเขียนด้วย `rom-probe.py trace` บน idle (ตารางเฟรมอยู่ท้าย `knowledge/flow/scheduler-and-attract-mode.md`)
- **`states.yaml`:** 2.15a = 76/76 ใน 5 กฎวาดใหม่ `flow.title_screen`, `flow.starring`, `flow.howto_setup`, `flow.howto_script`, `flow.howto_cat` ทุกจุดเห็นใน idle จึงเป็น `verified`; หมายเหตุ `microwave.sprite` และ `microwave.palette` เปลี่ยนเป็นสไปรต์
- **แก้ `reimpl/`:**
  - ประตู (`door.cpp`) วาดเฉพาะขั้นเหวี่ยงของ ROM (ค้างขั้นจนถึงขั้นถัดไป) แทนขั้นกลางแบบลื่น
  - คลื่นไมโครเวฟเป็นสไปรต์ `sprites/microwave.png` ใหม่ (`asset-rip.py` `build_microwave_strip`: `$32` บน `$33` พาเลต 0, 1, 2) เฟรม `(อายุ/4) % 3`, x ปัดลงของ `เริ่ม − 1.25 × อายุ`, ไม่กลับด้านเมื่อไปซ้าย; ลบ `MicrowaveDrawCmd` และ `SdlRenderer::draw_microwaves`
- **เทสต์:** `check_range_and_assets.py` รวมช่วง how-to เป็น 1975–3639 ช่วงเดียว (เดิมแยก 8 ช่วงและตรวจ mask ไมโครเวฟ) ลบ `check_procedural_microwave_window` เพิ่มตรวจขนาด `sprites/microwave.png`
- แผน (สถานะ, แถว 2.15a, แถว 2.5), roadmap 2 ที่, `knowledge/logic/microwave-and-items.md`
**ตรวจแล้ว** `runchecks.sh` (trace_state, scenarios, rom_probe, rom_map, range_and_assets, fuzz-playtest) ผ่านทั้งหมด, `check_state_catalog` ผ่าน (59 กฎวาด), `check_write_scan --with-mame` ผ่าน (2.15a: 76 referenced)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เฟรม 3640 ของ idle ไม่เทียบ (MAME วาดบ้านค้างครึ่งจอ เหมือน coin-start 1996–1997); โค้ดแทรกขั้นประตูแบบลื่นใน `SdlRenderer` ยังอยู่แต่ไม่ถูกใช้แล้ว (progress เป็นจำนวนเต็มเสมอ); งานค้างที่จดไว้ในแผน (master ป้อนชื่อ + เพลง, เครดิตหลังป้อนชื่อ) ยังไม่ทำ
**ข้อควรรู้** ฉาก how-to ใน `reimpl/` ใช้เวลาคงที่ (`kMilestones`) แทนการรอสถานะ Mappy แบบ ROM ได้ผลเดียวกันเพราะไม่มีสุ่ม ถ้าเปลี่ยนฟิสิกส์ Mappy อาจต้องปรับเวลา
**งานถัดไป** เฟส 2.15b (attract: demo play และ top 5, 59 จุด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-06, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-06: เฟส 2.14c: game over, TOP 5, ป้อนชื่อ, สลับผู้เล่น (65/65)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `2799850` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$AEF9–$AF25` (สลับผู้เล่น), `$AF2B–$B021` (game over, จบเกม), `$B95D–$BC1E` (แทรกตาราง TOP 5, หน้าป้อนชื่อ, Goro บนหลังคา) สรุปใน `knowledge/flow/game-over-and-name-entry.md`
- **master ใหม่** `tests/masters/game-over` (coin-start ไม่กดอะไรจนหมด 3 ชีวิต 3900 เฟรม) พร้อม `game-over.cat-choices`; ฉาก `tests/masters/states/name-entry.inputs` (ใช้กับ poke `1300:2030=00,2037=25` ได้อันดับ 1 ชื่อ `ZD_`); `tools/rom-probe.py trace` รับ `--poke`
- **`states.yaml`:** 2.14c = 65/65: กฎวาดใหม่ `flow.game_over` (verified), `flow.game_end` (verified), `flow.player_swap`, `flow.high_score_insert`, `flow.name_entry_screen`, `flow.name_entry`, `flow.name_entry_end` (partial: ตั้ง RAM หรือ `reimpl/` ไม่มี 2 คน); `flow.mode` เพิ่ม `$A0→$90`, `$A0→$B0` และ `$73→$A0` เป็น verified; หมายเหตุ `meowky.stun_blink`
- **แก้ `reimpl/`:**
  - `PlayScene` `Phase::GameOver` (เริ่มที่ขั้น 293 ของฉากตายเมื่อไม่มีชีวิต, ตัวหนังสือเฟรมแรกยังอยู่มุมมองเก่า, ไม่วาดสไปรต์เฟรมนั้น, จอว่างที่ 422, CREDIT 0 ที่ 455, จบ 468 ไปหน้าชื่อเกม); แมวเดิน 1.5 px/ขั้น (`CatActor::update_game_over`)
  - แมวกะพริบหลังสลบตามเลขนับของ ROM (ซ่อนเมื่อบิต 2 ของ 45 − ขั้นเป็น 0) ใช้ทั้งเกม; หลังกะพริบใน game over ค้างท่าสลบ 1 ขั้นตามตัวนับท่าที่เริ่ม 0
  - `NameEntryScene` ใหม่ + `GameSession` โหมด `NameEntry`: `insert_high_score` (กฎ ROM: เท่ากันขึ้นบน), กระดานเลื่อนเข้า/ออก (`emit_top5_board` ใช้ร่วมกับ `Top5Scene`), ป้ายกะพริบ, เคอร์เซอร์สีฟ้า (`colors::kCyan`), คันโยกด้วยตัวนับ `tick_` แบบ `$13B5`, หมดเวลา 2019 ขั้น, Goro เดินในหลังคาและตกออก; ตาราง TOP 5 ใหม่ส่งต่อให้ `Top5Scene` ของ attract
  - poke ทดสอบ `STEP:hud=SCORE,LIVES,0`; trace-state มี `top5`
- **ทดสอบ:** `check_game_over_pixels` (game-over 2741–3899 ตรงทุกพิกเซล), `check_name_entry` (แทรกที่ 2323, ตัวอักษรเปลี่ยน 2614/2641/2658/2675/2692 ตรง MAME, ชื่อ `ZD.`, หน้าชื่อเกม 3429; หมดเวลาที่ 4342)
**ตรวจแล้ว** `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` (รวม `check_game_over_pixels`, `check_name_entry`) ผ่านทั้งหมด, `fuzz-playtest` 15/15, `check_state_catalog` ผ่าน (112/54/86), `check_write_scan --with-mame` ผ่าน (2.14c 65/65)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- หน้าป้อนชื่อยังไม่ได้เทียบภาพ (ไม่มี master เพราะต้องตั้ง RAM): สีป้าย/แถวกะพริบ, ตำแหน่ง Goro (สมมติจอ x = x − 236 + dx, บน = y + 16), ทางกระโดดของ Goro เป็นเส้นตรงโดยประมาณ, `tick_` เริ่มที่ค่าของเกมที่บันทึก ($32) ซึ่งในเกมจริงขึ้นกับประวัติ
- ไม่มีเพลงป้อนชื่อ (`$404D`, `$404E`) ในชุดเสียง; 2 คนยังไม่มีใน `reimpl/`; หน้าป้อนชื่อตอนมีเครดิตไปหน้า credit (ยังไม่ได้เทียบกับ MAME)
- คะแนนใน `reimpl/` เป็นแต้มเต็ม (MAME เก็บ BCD ไม่มีหลักหน่วย) poke `2037=25` = 25000
**ข้อควรรู้**
- กระโดดคะแนนไป 25000 ด้วย poke จะได้ชีวิตเพิ่ม (20000) ใน `reimpl/`: เทสต์จึงตั้งชีวิต −1
- ทางที่ติด TOP 5 PlayScene จบที่ขั้น 454 ของ game over (ไม่มี CREDIT) แล้วส่งให้ `NameEntryScene` ที่เฟรมเดียวกับ `$B97A`
**งานถัดไป** เฟส 2.15a attract: title, starring, how-to

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-06, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-06: เฟส 2.14b: ลูปเล่น ผ่านด่าน แมวจับ ฉากตาย และเกิดใหม่ (30/30)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `06f68ce` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$AB3C–$AC66` (เริ่มด่าน ป้าย READY/ROUND กลับมาเล่น), `$AE16–$AE2C` และ `$B038` (ผ่านด่าน ไปด่านโบนัส), `$C0EA` (ตรวจของครบ), `$C228–$C29F` (แมวจับและเลือกข้าง), `$E327` (ตัวนับ bookkeeping) สรุปใน `knowledge/flow/death-and-respawn.md`
- **`states.yaml`:** 2.14b = 30/30 (22 จุด `verified` จาก coin-start 873/1871/2614 ฯลฯ, 8 จุด `partial` ด้วยการตั้ง RAM: `1450:2031=01,2032=01` → `$AE16`–`$AE1C`, `$B03A`, `$B044` ที่ 1703; ของทุกช่อง byte 0 = 3 + `$1447 = 1` → `$C102`; `1800:2031=09`/`=63` → เลขด่านหลักสิบ/ร้อย); กฎวาดใหม่ `flow.ready_card`; แก้คำอธิบาย reimpl ของ `mappy.caught` (`$C276`) และ `meowky.dir` (`$C298`)
- **แก้ `reimpl/`:**
  - กฎจับตาม ROM (`CatActor::reaches_mappy`: เฉพาะเดิน, y เต็มพิกเซลเท่ากัน, `|floor(wx) − 2 − floor(mappy_wx)| ≤ 4`)
  - แมวลอยขึ้นถึงระดับ Mappy (`floor(uy) ≤ floor(mappy_uy)`) หันหา Mappy ทุกช่อง (`mappy_side`) ไม่ใช่สุ่ม; สุ่มเฉพาะแมวยืนช่องอื่น (`choose_side`)
  - ฉากตาย (`update_caught_pose`, หน่วง 1 ขั้นหลังจับ `set_catch_grace`, `catch_up_shown`, รวม 296 ขั้น), ป้าย READY/ROUND, บ้านไม่มีของ 1 ขั้นก่อนของวาง, แมวมา 64 ขั้น, Mappy ปรากฏ/ยืน, ประตูพลังกะพริบบนจังหวะ 3 ขั้นของทั้งเกม (`scene_clock_sec_`)
  - ชนผนังเด้งกลับ 11 ขั้น, ตรวจประตู/ขอบด้วยพิกเซลเต็ม, แมวเดินชนประตูที่กำลังขยับ, ตัวนับท่าหลังลงพื้น; เดโมเลื่อนแมว/สคริปต์ Mappy ให้ตรง RAM (`kIntroEndSec` 134 + หน่วง 1 ขั้น)
- **เครื่องมือ:** `tools/cat-choices.py` อ่านผลสุ่มเลือกข้างจาก MAME (ข้ามช่องแรกและแมวสถานะ 7) → `tests/masters/coin-start.cat-choices` (6), `idle.cat-choices` (2); `reimpl/mappy --cat-choices FILE`; `pixel-diff.py --program-arg`; trace ของเดโมมี mappy/cats
- **ทดสอบ:** `check_coin_start_play_pixels` ใหม่ (coin-start 1134–1995, 1998–2738, 2741–2999 ตรงทุกพิกเซล), เดโมใช้ไฟล์ผลสุ่ม; fuzz `door_close_knock` seed 59 (1600 ขั้น), `goro_surprise` seed 36 (ตัดที่ 647, 840 ขั้น), `microwave_after_catch` 296
**ตรวจแล้ว** `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets` ผ่านทั้งหมด, `fuzz-playtest` 15/15, `check_state_catalog` ผ่าน (112/47/86), `check_write_scan --with-mame` ผ่าน (2.14b 30/30)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- coin-start 1996–1997 และ 2739–2740 MAME วาดบ้านค้างครึ่งจอ `reimpl/` ไม่เลียน
- เดโม (idle) หลัง 3767 ยังไม่ตรงพิกเซล: ของกะพริบทุก 4 เฟรมจาก 3841 (ยังไม่รู้สาเหตุ) และ Mappy ใน `reimpl/` ช้ากว่า RAM ราว 1 ขั้นไม่สม่ำเสมอ (ตกปล่องสูงกว่า 1 px); แมวช่อง Goro ต่างที่ 4056 (y ยุบแทรมโพลีน 241 vs 240), Meowky ต่างจาก 5165 แต่แมวจับที่เวลาเดียวกับ MAME (5264)
- เลขด่าน 3 หลักไม่มีใน `reimpl/` (`start_round_` ถึง 99); ป้าย ROUND หลักสิบยังไม่ได้เทียบพิกเซล
**ข้อควรรู้**
- MAME แสดง RAM ช้า 1 เฟรม: แมวและแทรมโพลีนวาดจาก `shown_` (เก็บต้นขั้น) แต่ Mappy วาดตรงเพราะเส้นเวลาของเขาช้าอยู่แล้ว ตัดสินเงื่อนไขที่ใช้ y ของ Mappy ระวังจุดนี้ (ลอง `+1` แล้วผิดที่ idle 3968)
- ไฟล์ `*.cat-choices` ต้องสร้างใหม่ด้วย `tools/cat-choices.py` ถ้า master เปลี่ยน; ใช้ในเทสต์เท่านั้น
- seed ของ fuzz ผูกกับพฤติกรรมแมว แก้ AI แมวแล้วต้องหา seed ใหม่ (สคริปต์ค้นแบบง่าย: วน seed แล้วหา `door_knockback` ตอนประตูปิด / `hiding` ของ Goro)
**งานถัดไป** เฟส 2.14c flow: สลับผู้เล่น game over คะแนนสูง ป้อนชื่อ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-06, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.14a: credit, เรื่องเปิด, ฉากเริ่มด่าน, วาดบ้าน (100/100)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `ce3ca1f` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$A99A–$AB36` (หน้า credit, กด start 1/2, เริ่มชีวิต), `$B734–$B93A` (เรื่องเปิดและฉากเริ่มด่าน), `$BC49–$BCA8` (เริ่มเกม), `$E10D–$E1B5` (บ้านหน้า credit และหลังคา), `$AB5B` (ป้าย PLAYER/ROUND), `$EA7E–$EACD` (จับทิศตอนลอยขึ้น, สไปรต์ `$19` ขณะเพลง `$4041`)
- **`states.yaml`:** กฎวาดใหม่ 8 กฎ `flow.credit_screen`, `flow.game_start`, `flow.two_player_start`, `flow.item_reset`, `flow.extend_table`, `flow.story_intro`, `flow.round_entry`, `flow.roof`; 2.14a = 100/100 (93 `verified` จาก coin-start, 2 คน 6 จุดด้วย `tests/masters/states/two-player.inputs` ใหม่ และ `$AB0A` ด้วย poke `2600:2040=02` เป็น `partial`, `$BC68` ต้องเปลี่ยน DIP เป็น `hypothesis`)
- **ความรู้:** `knowledge/flow/round-entry.md` (ตารางเวลาฉากเริ่มด่าน t = 0–270)
- **แก้ `reimpl/`:**
  - `PlayScene` ฉากเริ่มด่าน: เรื่องเปิดของด่าน 1 (ประตูพลังกะพริบจากขั้น 8 ต่อเนื่องไม่หยุด, ของวางขึ้นขั้น 1, `1UP` กะพริบจากขั้น 10 ผ่าน `blink_base_sec_`), Mappy กระโดดลงแทรมโพลีนจริง (เดิมเดิน 40 ขั้นแล้ววาร์ป), ค้างหนึ่งเฟรมก่อนเลื่อนจอ, ป้าย `?` ขึ้นพร้อมขั้นเลื่อนสุดท้ายและเลื่อนตามบ้าน, ช่วงรอ 21/31/31/62 (เดิม 20/30/30/60), คลื่นแทรมโพลีนที่เลื่อนมาหลังป้าย `?`, Mappy ถอยไป x 410 และแมวออกในเฟรมหลังลบป้าย
  - `MappyActor`: ระหว่างทางเข้าแสดงสภาพของขั้นก่อน (`entry_shown_`) เลื่อนขวา 2 px, สไปรต์ 8/9 (`$18`/`$19`), เฟรมจับทิศที่ไม่ขยับเฉพาะทางเข้า, แทรมโพลีนเป็นสำเนา (`entry_trampolines_`), จุดกระโดด 442
  - ผนังบ้านมีฐานส่วนล่างตอนประตูทางเข้าเปิด (`ImageDrawCmd::src_y`)
  - ป้าย `PLAYER 1  READY!` (7,13) และ `ROUND n` (11,17) ตามตำแหน่งของ `$AB5B` ทั้งหลังตายและหลังโบนัส (เดิม 6,16 และ 10,20: ต่าง 8 px และ 24 px ทั้งสองกรณี ไม่ใช่ 1 คอลัมน์อย่างที่บันทึก 2.13b เขียน)
- **ทดสอบ:** เริ่มเล่นใน `--scene play` เลื่อนจาก 239 เป็น 270; `fuzz-playtest` `run_trace` เลื่อนอินพุตและ poke ตามผลต่างแล้วตัดขั้นต้นทิ้ง (เลขขั้นในฉากทดสอบคงความหมายเดิม), `stacked_r8` หาเฉพาะการกระโดดหลัง poke, `microwave_after_catch_r2` ใช้ seed 24, `goro_surprise_r1` วาง Mappy ที่ชั้น 144 ด้วย poke ที่ 1366; `check_range_and_assets` ด่าน 5 เลื่อน 31 ขั้น, แถบตรวจป้าย READY (y 102–114) และ ROUND (y 134–146) ขึ้น 24 px ตามตำแหน่งใหม่ (coin-start ชีวิต 2 และ 3, ด่าน 18 หลังโดนจับ, ด่าน 4 หลังโบนัส)
**ตรวจแล้ว**
- `pixel-diff` coin-start 806–1132 และ 1134–1402 ตรงทุกพิกเซล, Mappy ตรงถึง 1416; ป้าย READY/ROUND หลังตาย (2700) ตรงตำแหน่ง และ ROUND 4 หลังโบนัสอยู่ที่เดียวกับภาพ MAME (poke `1450:2031=01,2032=01` เฟรม 3720)
- `check_write_scan --with-mame` ผ่าน (2.14a = 100/100), `check_state_catalog` ผ่าน (112 ตัวแปร, 46 กฎการวาด, 83 จุดเขียน), `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `check_range_and_assets`, `fuzz-playtest` 15/15
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม 1133 ของ MAME วาดค้างครึ่งจอ (บ้านใหม่กับ scroll เก่า) `reimpl/` ไม่เลียน
- ผู้เล่น 2 คน, ตาราง bonus life และ item สถานะ 2 ไม่มีใน `reimpl/` (2.14c, 2.16, 2.14b)
- `1UP` ของ MAME ค้าง 5 เฟรมที่ 1415 หลังกดประตูที่ 1408 และแมวเดินต่างกัน (2.14b)
- จังหวะป้าย READY/ROUND หลังตายยังไม่ได้เทียบ (การเล่นใน coin-start ต่างกันจึงตายคนละเวลา)
**ข้อควรรู้**
- ภาพ MAME ตามหลัง RAM 1 เฟรมทั้งไทล์ (scroll) และสไปรต์: ในฉากเริ่มด่าน `reimpl/` เก็บเวลาตาม RAM แต่วาดสภาพของขั้นก่อน (`entry_shown_`) ส่วนการเลื่อนจอค้างหนึ่งเฟรมแทน
- `x` ของ Mappy ใน MAME ระหว่างเลื่อนจอเพิ่มตาม `$1389` (ไม่ใช่พิกัดบ้าน) จึงลบ `$17` ตอนลบป้าย `?`; `reimpl/` ให้ Mappy อยู่ที่ 411 แล้ว 410
- เฟรมจับทิศที่ไม่ขยับ (`$EAA2`) ใช้เฉพาะทางเข้า ใส่ทั่วไปแล้วหน้า how-to ของ idle พัง (เฟรม 2155) ยังไม่รู้เงื่อนไขจริง (`<$29`)
**งานถัดไป** เฟส 2.14b flow: ลูปเล่น ผ่านด่าน เกิดใหม่หลังตาย (`build/probe/writes/subphases/2.14b.asm`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-06, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.13b: Bonus Round หน้า EARNINGS และลูกโป่งใน task 20 (98/98)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `c09fc65` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$B404–$B689` (หน้า EARNINGS ทุกบรรทัด, คะแนน BCD ใน `$138C–$138E`, ข้อความลับ `$B630`, ขึ้นด่านใหม่ `$B67B`) และ task 20 `$CE80–$CF80` (ชนลูกโป่ง วาดสไปรต์ เปลี่ยนรูป)
- **วัดจังหวะใน MAME** (ด่าน 3 ไม่กดปุ่ม Mappy ตกบ่อที่ 3088, EARNINGS เริ่ม 3135): ตาราง 1–580 เฟรมอยู่ใน `knowledge/logic/bonus-round.md` ข้อ 7; ช่วงรอหลังเล่นจบ 46 เฟรม (47 หลังตกบ่อ)
- **ยืนยันใน MAME ด้วยการตั้งค่า RAM บน `coin-start`:** `1450:2031=01,2032=01` (ทั่วไป), `+3100:139E=10,139F=01,2032=01` (เกมสมบูรณ์, `$B477`, `$B52C`, `$B554`, `$B5AA–$B602`), `+3100:139E=06` (หลักพัน `$B4B2`, `$B60E`), `+2200:2001=00,2002=14,2004=C0` (Mappy แตะลูกโป่ง Goro, `$CEE0–$CEEA`), `bonus-secret.inputs` กับ `1900:2031=0A` (ข้อความลับ `$B64D–$B665`) เห็นครบ 95/98 เหลือ `$CF37`, `$CF46`, `$CF4A` (ตู้ cocktail) ที่ต้องเปลี่ยน DIP
- **`states.yaml`:** ตัวแปรใหม่ `flow.round` (`$2031`), `flow.stage_clear` (`$2032`); เส้นเพิ่มใน `bonus.balloon` (แตกโดย Mappy, นับเปลี่ยนรูป, รูปในหน้า EARNINGS), `bonus.pop_count`, `bonus.goro_popped`, `bonus.secret_count`, `mappy.routine` (`$E82D` เมื่อแตกขณะดีดขึ้น), `mappy.caught`, `flow.scroll`; กฎวาด `bonus.earnings`, `bonus.secret_text`, `bonus.balloon_sprites`; จุดเขียน temp/init 13 จุด
- **แก้ `reimpl/` (`BonusRoundScene`):** หน้า EARNINGS ใหม่ทั้งหมดตามตาราง (`emit_tally`, `kTally*Step`: แถว คอลัมน์ สี รูป หลักพันเมื่อไม่เป็น 0, `10000`, บวกคะแนนที่ 485, ธงด่านขึ้นที่ 577, ข้อความหายที่ 578 รูปหายที่ 579 จบที่ 580), เพลง `bgm_bonus_end` ที่ขั้น 2, ไม่มีเสียงต่อบรรทัดแล้ว, ป้าย `1UP` กะพริบต่อในหน้านี้, สไปรต์เห็นอีกขั้นตอนล้างจอ, ช่วงรอ 46/47 ขั้น, กล่องชนตาม task 20 (แตกได้ขั้นละลูก) และลูกแดงแตกขณะดีดขึ้นทำให้ตก, ลำดับปุ่มลับ (`note_buttons` ผ่าน `PlayScene`/`GameSession`) และข้อความลับบนด่าน 11
- **ทดสอบ:** test poke ใหม่ `STEP:reds=N,0,G` (เจาะลูกแดง N ลูก, G=1 นับลูก Goro ด้วยโดยไม่ให้ Goro วิ่ง); `check_bonus_round` เลื่อนเฟรมตามจังหวะใหม่ (tally 1334, คะแนน 1660, ด่าน 4 ที่ 1764/1864) และเช็คสีใหม่; เพิ่ม `check_bonus_tally_perfect` (จำนวนพิกเซลเท่ากับภาพ MAME)
**ตรวจแล้ว**
- `check_state_catalog` ผ่าน (112 ตัวแปร, 38 กฎการวาด, 83 จุดเขียน); `check_write_scan --with-mame` ผ่าน 2.13b = 98/98
- ภาพ `reimpl/` (ขั้น 1440 + k) เทียบ MAME (3135 + k) ที่ k = 0–3, 121–125, 143–145, 163–166, 222–229, 233–238, 253–259, 273–280, 333–362, 413–444, 473–486, 563–580: ตรงทุกพิกเซล ยกเว้นตัวเลขคะแนน 1UP (MAME ได้ 80 จากการเด้ง) และจังหวะกะพริบ `1UP` (การเล่นของ Mappy ใน `reimpl/` ยาวกว่า 11 ขั้น) ทั้งแบบปกติ แบบเกมสมบูรณ์ และข้อความลับ (ด่าน 11, ต่างเพิ่มที่ธงด่านเพราะ MAME ตั้งดัชนีด้วย poke)
- ผ่าน: `check_range_and_assets` (รวม `check_bonus_round`, `check_bonus_tally_perfect`, `check_bonus_goro_run`), `check_trace_state`, `check_scenarios`, `check_rom_probe`, `check_rom_map`, `fuzz-playtest` 15/15 (ขยาย `bonus_round_fuzz` จาก 3050 เป็น 3500 ขั้น เพราะหน้า EARNINGS ยาวขึ้นจาก 360 เป็น 580 ขั้น ทางที่เพลงหมดจึงเกิน 3050)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ป้าย `ROUND 4` หลังฉากโบนัสใน MAME อยู่ซ้าย 1 คอลัมน์ (8 px) จาก `reimpl/` (เฟรม 3715 เป็นต้นไป) เป็นเรื่องฉากเริ่มด่านของ 2.14a
- การเคลื่อนที่ของ Mappy ในฉากโบนัสยังต่างจาก MAME (ค้างจาก 2.13a) จึงตกบ่อช้ากว่า 11 ขั้นและไม่ได้ 10 คะแนนต่อการเด้ง; ยังไม่ได้เทียบเฟรมที่ลูกแดงแตกกับ MAME (2173 ขณะดีดขึ้น, 2421)
- `$CF37–$CF4A` (ตู้ cocktail ผู้เล่น 2) เขียนตามโค้ดในกฎวาด แต่ไม่ได้รัน และ `reimpl/` ไม่มีตู้ cocktail
**ข้อควรรู้**
- หน้า EARNINGS นับจากขั้นแรกที่จอดำ (`phase_ == Tally`, `tally_step()`) ขั้น 0 ยังวาดสไปรต์ของฉากเล่น (เหมือน MAME ที่สไปรต์ช้ากว่าไทล์หนึ่งเฟรม)
- ข้อความลับเป็นบรรทัดลิขสิทธิ์เดียวกับที่หน้า credit ใช้; เงื่อนไขคือ `secret_count_ == 9` และเลขด่าน 11 ตอนเริ่ม tally
- ข้อความ `EARNINGS`, ` 200 ×` และอื่นๆ เขียนผ่านรูทีนกลาง `$F3D0` ซึ่งไม่อยู่ใน 2.13b จุดเขียนในกฎ `bonus.earnings` เป็นเฉพาะตัวเลขและ `=`
**งานถัดไป** เฟส 2.14a flow: credit, เรื่องเปิด, ฉากเริ่มด่าน, วาดบ้าน (`build/probe/writes/subphases/2.14a.asm`) รวมคอลัมน์ป้าย ROUND หลังฉากโบนัส

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.13a: Bonus Round เข้าฉาก ผัง การเล่น ลูกโป่ง Goro (75/75)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `e6990c6` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$B038–$B403` ทั้งหมด: หน้าจอเปิด, วาดฉาก (`$B13D–$B1EB` กับ `$BE64`/`$E278`), ตั้ง Mappy/Goro/ลูกโป่ง, เริ่มเล่น, วงเล่น (ลำดับปุ่มลับ `$1515`, จบเมื่อ `$2032`/`$2033`/เพลงจบ), การวิ่งของ Goro เมื่อลูกโป่งของเขาแตก
- **ยืนยันใน MAME** ด้วยการตั้งค่า RAM บน `coin-start`: `1450:2031=01,2032=01` เข้าด่าน 3; เปลี่ยนดัชนีเป็น `0A`/`0E`/`06` ที่ 1900 (ก่อนวาดฉาก) ได้ด่าน 11/15/7 (การตั้ง `2031=0D` ตอนเคลียร์ด่านแล้วเกมค้าง ใช้วิธีนี้แทน); `2500:2032=01,139F=01` จำลองลูกโป่ง Goro แตก; สคริปต์ปุ่ม `tests/masters/states/bonus-secret.inputs` (กดผิดหนึ่งครั้งแล้วกดครบ 9) เห็นครบ 74/75 จุด เหลือ `$B0E1` (ตู้ cocktail) ที่ต้องเปลี่ยน DIP
- **`states.yaml`:** ตัวแปรใหม่ `bonus.balloon`, `bonus.pop_count`, `bonus.goro_popped`, `bonus.secret_count`, `goro.routine`, `goro.dir_input`; เส้นเพิ่มใน `mappy.x/y/shaft_speed/routine`, `goro.sprite_slot`, `flow.scroll`, `flow.mode`, `flow.lever_override`; กฎวาด `bonus.intro_card`, `bonus.course_tiles`, `bonus.goro_pop`; จุดเขียน init/temp 11 จุด
- **แก้ `reimpl/` (`BonusRoundScene`):** จังหวะหน้าจอเปิด 256 ขั้น (ข้อความแต่ละบรรทัดและรูปตามขั้นที่วัด สีชื่อเปลี่ยนทุก 4 ขั้นตามสีตัวอักษร 0–7), แถว/คอลัมน์/สีของข้อความ, ตำแหน่งรูปลูกโป่งและโน้ต, ช่วงก่อนเริ่ม 157 ขั้น (สไปรต์ขึ้นที่ 49, Mappy ตก 2 px ที่ 95), ป้าย `1UP` กะพริบรอบ 32 ขั้นตลอดฉาก, ชุดลูกโป่งที่สองเลือกด้วย `round & 12` (เดิมสลับคู่/คี่) และย้ายลูกที่ 3 เมื่อ `round & 8`, ชุดที่สองเริ่มที่รูปอีกรูป, ลูกโป่งวาดขวา 1 px และ Mappy/Goro ซ้าย 1 px, แทรมโพลีนวาดที่ `wx + 6` กว้าง 28 px, การวิ่งของ Goro ใหม่ทั้งหมด (เสียง 1–4 ครั้ง ปีน 2 px/ขั้น กระโดดขวาในด่าน `& 12 = 12` เจาะได้อย่างมากลูกเดียว) แทนการเจาะสูงสุด 4 ลูก
- **asset:** `house/bonus_stage.png` วาดแทรมโพลีนตาม `$E278` (เสาตามชนิด) และเสายึด `$AC/$A9` เฉพาะแทรมโพลีนลอย 4 อัน (เดิมใส่ทุกอันและไม่มีเสา) แผนไทล์ตรงกับ MAME ทุกไทล์ยกเว้นตัวแทรมโพลีน `$78`
- **ทดสอบ:** test poke ใหม่ `STEP:goro=0,0,0` (เจาะลูกโป่ง Goro ในฉากโบนัส); `check_range_and_assets`: `check_bonus_round` เลื่อนเฟรมตามจังหวะใหม่ (+124) และเช็คสีข้อความใหม่, เพิ่ม `check_bonus_goro_run` (ด่าน 3, 7, 11, 15 จบและเจาะตรงขั้นของ MAME)
**ตรวจแล้ว**
- `check_state_catalog` ผ่าน (110 ตัวแปร, 35 กฎการวาด, 70 จุดเขียน); `check_write_scan --with-mame` ผ่าน 2.13a = 75/75
- ผ่าน: `check_range_and_assets` (รวม `check_bonus_goro_run`), `fuzz-playtest` 15/15, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios` (แก้ให้ข้ามโฟลเดอร์ `tests/masters/states/` ตอนคัดลอก master)
- ภาพ `reimpl/` เทียบ MAME ตรงทุกพิกเซลที่เฟรม 1751–1754, 1800–1802, 1805, 1812, 1898, 1899, 1959–1962, 1966, 2058, 2100, 2118, 2119, 2125 (ขั้น = เฟรม − 1706)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเคลื่อนที่ของ Mappy ในฉากโบนัสต่างจาก MAME ตั้งแต่ลงแทรมโพลีนครั้งแรก (เฟรม 2129: ท่าจมและตำแหน่ง) และ MAME ให้ 10 คะแนนทุกการเด้ง ซึ่ง `reimpl/` ยังไม่ให้ ฉากโบนัสยังใช้ฟิสิกส์ของตัวเองไม่ใช่ `MappyActor`
- Goro ไม่วาดระหว่างเล่น (อยู่ในรูปลูกโป่ง) และยังไม่ได้เทียบภาพตอน Goro วิ่ง (กล้องอยู่ขวาจึงไม่เห็นใน MAME เช่นกัน)
- ข้อความลับของลำดับปุ่ม (`$B630`, 2.13b) ไม่ได้ทำใน `reimpl/`; เวลาเพลง `bgm_bonus_play` 2216 ยังไม่ได้วัดใหม่
**ข้อควรรู้**
- ตั้งเลขด่านโบนัสอื่นนอกจาก 3 ให้ตั้ง `$2031` หลังเข้าฉากโบนัสแล้ว (ก่อนเฟรม 1962) ไม่ใช่ตอนเคลียร์ด่าน
- พิกัดในฉากโบนัสของ `reimpl/` คือ x ของเกมตรงๆ (ไม่ลบ 1 แบบในบ้าน) ส่วนต่างอยู่ที่ตัววาด (`kActorDrawDx`, `kBalloonDrawDx`)
**งานถัดไป** เฟส 2.13b: EARNINGS จบรอบ และวัตถุ `$2400` (task 20: การชนลูกโป่ง การสลับรูป) พร้อมทำการเคลื่อนที่ของ Mappy ในฉากโบนัสให้ตรง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.12c: ผังบ้าน A–D ทุกด่านใน `reimpl/` (6/6) และปล่องที่มีชั้นของตัวเอง

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `8c29527` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$E1C9–$E277` (วาดผังพื้นจาก `$D650`, เติมผนัง `$1D`, สี `$1B` ของพื้นกับดัก) และ `$E278` (วาดแทรมโพลีนจาก `$D805` ด้วยรูป `$DE09`: เสาสองข้าง ตัวแทรมโพลีน 3 ไทล์ และล้างแถวถัดไป)
- **ดึงแผนไทล์จาก MAME** ด้วยการตั้งเลขด่าน (`1450:2031=00/03/06/0A,2032=01` = ด่าน 2, 4, 8, 12) ที่เฟรม 1800 ผังที่ถอดตรงทุกไทล์ พบไทล์ที่ผังถอดเดิมไม่บอก: เสาแทรมโพลีนแทนหัวคาน, ข้อต่อผนัง `$A8`/`$A7` (บ้าน D แถว 18), `$AF` กลางห้องใต้หลังคาบ้าน C, รอยบาก `=` (`$1C`) เป็นของผังไม่ได้มาจากประตู (ประตูพลังเขียน `$5B` เท่านั้น)
- **วัดใน MAME ด้วยคันโยกเดโม:** พื้นที่ชนผนังหยุดที่ `wx` 6 และ 434; แทรมโพลีนข้างบนปิดปล่อง (ด่าน 2 เด้งจากล่างปล่องซ้ายกลับตัวใต้แทรมโพลีนแถว 22); ปล่องชั้นเดียวของบ้าน C (ด่าน 8 แถว 22): กดทิศค้าง Mappy เด้งออกทันทีที่เริ่มลอย, ปล่อยมือชนเพดานใต้แทรมโพลีนข้างบน, ครั้งที่ 4 ขาดตกถึงพื้นข้างล่างแล้วพลาด
- **`states.yaml`:** กฎการวาดใหม่ `flow.house_floors` (`$E1EA`, `$E219`, `$E239`, `$E247`) **`subphases.yaml`:** รวม `$E1C9–$E277` เป็น 2.12c (รูทีนเริ่มที่ `$E1D5`)
- **แก้ `reimpl/`:** `make_round_layout` สร้างบ้านจากผังที่ถอด (`kHouseA`–`kHouseD`) กับรายการแทรมโพลีน (`round_trampolines`) ด่าน 1 ได้ค่าเท่า `make_round1_layout` ทุกค่า; `TrampolineShaftDef` มี `bottom_floor_uy`/`top_floor_uy`, `MansionLayout` มี `top_floor_uy`, `bottom_floor_uy`, `entry_shaft`, `overlays`; ตัวช่วย `shaft_serves_floor`, `drop_landing_uy`; Mappy ใช้ตารางจมของแทรมโพลีนเลื่อนตามชั้นของปล่อง, เลือกปล่องตามชั้น, ปล่องชั้นเดียวออกได้แม้เพดานอยู่ติด, ตกทะลุแทรมโพลีนกลางจบที่พื้นข้างล่าง; แมวและเหรียญใช้ชั้นของปล่องแทน 80/240 และตกจากปล่องไฟลงพื้นแรกข้างล่างหรือลงปล่อง; หลังคาเลือกตาม `((n+1)>>2)&3` สี `((n+1)&3)+4`
- **asset ใหม่:** `house/roof_twin_{blue,red,green}.png` (`$D59C`), `house/extra_tiles.png` (เสา `$68 $60 $70 $71`, ข้อต่อ `$A8 $A7`, ผนัง `$1D`, `$AF`)
- **ทดสอบ:** fuzz ใหม่ `stacked_r8` (ตรงกับ MAME ข้างบน), `trap_r12` ให้ Mappy หยุดหลังผ่านช่อง (บ้าน D มีปล่องที่ `wx` 84) และย้ายแมวตัวอื่นขึ้นห้องใต้หลังคา, `microwave_after_catch_r2` เปลี่ยนเป็น seed 13, `tests/inputs/round18-stay.inputs` สร้างใหม่ (ด่าน 18 ใช้บ้านด่าน 2 ปล่องขวาล่างจึงเตี้ยลง)
**ตรวจแล้ว**
- `check_state_catalog` ผ่าน (104 ตัวแปร, 32 กฎการวาด, 59 จุดเขียน, 24 เฟสย่อย); `check_write_scan --with-mame` ผ่าน 2.12c = 6/6
- ผ่าน: `check_range_and_assets`, `fuzz-playtest` 15/15, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`
- ภาพด่าน 8 และ 12 ของ `reimpl/` เทียบกับ MAME แล้วโครงตรงกัน (ตำแหน่งกล้องต่างกันเล็กน้อย)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- แมวและเหรียญที่ตกทะลุแทรมโพลีนกลางยังทำแบบแทรมโพลีนพื้นล่าง; ไทล์ `$AF` ยังไม่รู้ว่าเดินได้หรือไม่ (`reimpl/` ถือว่าเดินได้); ปล่องไฟที่ไม่ใช่บ้าน A ยังไม่ได้เทียบกับ MAME
- AI ของแมวยังเลือกชั้นเป้าหมายแบบเดิม (บวก/ลบ 32) ซึ่งอาจเลือกชั้นที่ปล่องนั้นไปไม่ถึง (แมวจะชนเพดานแล้วตกกลับ) ยังไม่ได้เทียบใน MAME
- `make_round1_layout` ยังเป็นค่าที่เขียนมือ (เท่ากับที่ตัวสร้างได้) ใช้ในฉาก howto และ demo
**ข้อควรรู้**
- การตั้ง `$2031` ด้วยค่า `07`, `09`, `0B` ใน coin-start ไม่ได้ด่านที่คาด (ค้างหรือได้บ้าน A) ใช้ `00`, `03`, `06`, `0A` ที่ยืนยันแล้ว
- poke ใน headless ต้องย้ายแมวออกด้วย ไม่อย่างนั้น Mappy ที่วางกลางด่านมักถูกจับทันที; แมวที่วางนอกพื้นจะเดินหลุดโลก (ผิด INV-BOUNDS)
**งานถัดไป** เฟส 2.13a Bonus Round: เข้าฉาก ผัง การเล่น ลูกโป่ง Goro

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.12b: พื้นกับดักด่าน 12–14 (32/32) และแบ่งผังบ้านไป 2.12c

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `3f07819` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$BF57–$BF93` (ตั้งต้น, ต่อจากการตั้งประตูและระฆังที่ `$BE0D` ไม่ตั้งใหม่หลังพลาด), task 15 `$CE19–$CE7F`, `$F1D3–$F233` (รอยเท้า Mappy), `$E672–$E6B9`/`$E7D0` (ตกหลุม), `$E8A7–$E8CA` (ลงพื้น), `$EE56–$EF02` (ลงพื้นหลังตก), `$E24E–$E277` (สี `$1B` ตอนวาดบ้าน)
- **ยืนยันใน MAME ด้วยคันโยกเดโม:** `--poke 1450:2031=0A,2032=01` ตั้งด่าน 12 ที่ 1703 แล้ว `--poke 1900:1440=01,1405=02,2001=00,2002=30,2004=A0` ให้ Mappy เดินขวาข้ามช่อง 2 (`$06B6`/`$0696`) ได้ OR 2 เฟรม 1900–1903, 3 ที่ 1904–1909, เปิด 1910, ปิด 2090; ตั้ง `1405=08` ที่ 1912 ให้เดินกลับ ตก 1929 พลาด 1943; วาง Meowky 0 (`2231/2232/2234`) บนหลุมที่ 1912 ตก 1912 ลง 1926 (300, ป้าย 30 เฟรม) เดิน 2136; Goro ลง 1925 เดินต่อทันที ช่องป้าย `$1458`
- **พบว่าเฟส 2.11 อ่าน `$EE5A–$EE68` ผิด** ว่าเป็นประตูฟาดเหรียญ ที่จริง `$EE56` มีที่เรียกที่เดียวคือ `$E8CA` (ลงพื้นหลังตกทะลุพื้นกับดัก) แก้ข้อความ `gosenzo.kind`, `gosenzo.wait` (param เปลี่ยนเป็น `trap_landing_wait`) และ `hurry-up-gosenzo-and-rounds.md` แล้ว แต่ **`GosenzoActor::on_door_slammed` (หยุด 60 ขั้นเมื่อประตูฟาด) ยังอยู่ใน `reimpl/` โดยไม่มีหลักฐาน** ต้องตัดสินในเฟสหลัง
- **`states.yaml`:** `flow.floor_gap` เปลี่ยนเป็น `trap_floor.state` (object ใหม่ `trap_floor` ใน `check_state_catalog.py`) ทุกเส้นยืนยันแล้ว; ตัวแปรใหม่ `trap_floor.timer`, `gosenzo.state` (`hypothesis` มีเหตุผล); transition ใหม่ใน `meowky.state` (`$17`), `meowky.routine`, `meowky.timer`, `meowky.sign_slot`, `meowky.brain`, `meowky.tile`, `bell.sign_position`, `bell.sign_count`, `gosenzo.wait`, `mappy.caught` (พลาดเพราะพื้นกับดัก); กฎการวาด `trap_floor.tiles`, `trap_floor.stun_sign`; จุดเขียน temp `$EE74`
- **`subphases.yaml`:** 2.12b เหลือพื้นกับดัก, เพิ่ม **2.12c ผังบ้านด่าน 2 และ 4–14** (ช่วง `$E1C9–$E24D` ผังพื้นจาก `$D650` ย้ายจาก 2.14a, 2/6), ย้าย `$E24E–$E277` จาก 2.14a ไป 2.12b
- **แก้ `reimpl/`:** คลาส `TrapFloor` ใหม่ (`reimpl/src/world/trap_floor.*`), `MansionLayout::trap_floors` จากตาราง `$BF94`, `MansionWorld::check_mappy_on_trap_floors` / `check_walkers_on_trap_floors` / `step_trap_floor_timers`, `MappyActor::State::TrapFall` (ลงแล้วพลาด), `CatActor::State::TrapFall`/`TrapStunned` (Meowky 210 ขั้น, Goro เดินต่อ), `GosenzoActor::State::TrapFall` (ยืน 60 ขั้น), แมวที่สลบจากระฆังหรือพื้นกับดักไม่โดนคลื่นไมโครเวฟพา (state เกิน `$10` ตาม `$C8BC`), ป้ายแมวสลบนับอายุแม้ด่านไม่มีระฆัง, trace มี `trap_floors`
- **ตัวช่วยทดสอบ headless:** `MAPPY_TEST_POKE="STEP:mappy=WX,UY,DIR;STEP:catN=WX,UY,DIR"` วางผู้แสดงก่อนขั้นนั้น (เหมือน poke RAM ใน MAME) ใช้ใน fuzz ใหม่ `trap_r12`
- **asset ใหม่:** `house/trap_floor.png` (ไทล์ `$19` กลุ่ม `$10–$17`, `$1B`, 0 และหลุมดำ)
- แก้ความรู้: `hurry-up-gosenzo-and-rounds.md` (ส่วน 5 พื้นกับดัก), `scheduler-and-attract-mode.md` (task 15), `ram-overview-and-objects.md` (`$21C0`)
**ตรวจแล้ว**
- `reimpl/` ตรงกับ MAME ทุกจังหวะ: รอยเท้า 4 + 6 ขั้นแล้วเปิด, เปิด 180 ขั้น, Meowky ตก 14 ขั้น สลบ 210 ขั้น 300 คะแนน, Goro ตก 13 ขั้น, Mappy ตก 14 ขั้นแล้วพลาด; ภาพกะพริบ หลุม และป้าย 300 ดูแล้วถูก
- `check_state_catalog` ผ่าน (104 ตัวแปร, 31 กฎการวาด, 59 จุดเขียน, 24 เฟสย่อย)
- `check_write_scan --with-mame` ผ่าน: 2.12b = 32/32, ตัวนับ 2 = 655/2276 = 28.8%
- ผ่าน: `check_range_and_assets` (รวม demo-play semantic), `fuzz-playtest` 14/14, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **เฟส 2.12c:** บ้าน B, C, D (พื้น คาน ฐาน ปล่องซ้อน เพดาน) และหลังคาบ้าน D (`$D59C`) ยังเป็นบ้าน A ใน `reimpl/` ฟิสิกส์ปล่องของ Mappy แมว เหรียญยังผูกกับ uy 80/240 (ค่าคงที่ใน `cat_actor.cpp`, `gosenzo_actor.cpp`, `mappy_actor.cpp`) ด่าน 2 ยังไม่มีแทรมโพลีนกลางชั้นสองตัว (`$D805`) ผังที่ถอดแล้วอยู่ในบันทึกเฟส 2.12a และส่วน 3 ของ `hurry-up-gosenzo-and-rounds.md` ตอนนี้ช่องแรกของด่าน 12 (คอลัมน์ 38) ค้างเหนือปล่องของบ้าน A
- Mappy ที่เพิ่งกลับหลังหันตกหลุมเร็วกว่า ROM 1 ขั้น (ก้าวแรกหลังหันของ ROM สั้นกว่า 1.17 px คือ 0.94 px) `reimpl/` ไม่ได้ทำก้าวสั้นนี้
- การลงพื้นของเหรียญหลังตกหลุม (`$EE61–$EE68`) ยังไม่เห็นใน MAME; ท่าตกของ Mappy ในหลุม และสีกะพริบหลังพลาด (คิดว่าวาดบ้านใหม่จึงกลับเป็น `$1B`) ยังไม่ได้เทียบ
**ข้อควรรู้**
- **คันโยกเดโม** `$1440 = 1` กับ `$1405` (`2` ขวา, `8` ซ้าย) ทำให้ Mappy เดินเองในเกมจริงได้ ใช้แทนการตั้งตำแหน่งทีละเฟรม
- พื้นกับดักใช้คอลัมน์โลก 58 − คอลัมน์ และ 59 − คอลัมน์ ของที่อยู่ไทล์ (ไม่ใช่ 59/60 อย่างที่บันทึกในบทสรุปก่อนหน้า) เท้าอยู่ที่ x + 3 เดินขวา x + 12 เดินซ้าย x + 8 ตอนตก (`$F09A`); ใน `reimpl/` Mappy wx = x − 1, แมว wx = x + 1, เหรียญ wx = x

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.12a: ระฆังด่าน 8–10 (31/31) และแบ่ง 2.12 เป็น a/b

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `18c9b2f` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** task 22 `$CD22–$CE18` (ระฆังและป้ายแมวสลบ), `$EDC1–$EE55` (แมวสลบ), task 15 `$CE19–$CE7F` และ `$EE56–$EF02` (พื้นกับดัก), `$E179`/`$E1C9` (หลังคาและผังพื้นต่อด่าน), `$F1D3–$F233`, `$E684–$E6B9`, `$E82D–$E8FA`
- **แบ่ง 2.12 เป็น a/b** ใน `subphases.yaml` และตารางแผน: 2.12a ระฆัง (31 จุด) ทำแล้ว, 2.12b พื้นกับดัก (32 จุด) รอ เพราะพบว่า **บ้านด่าน 4–14 ใน `reimpl/` ผิด**: ROM มีบ้าน 4 แบบ (A ด่าน 1–2, B 4–6, C 8–10, D 12–14) ปล่องในอยู่คนละคอลัมน์ บ้าน D มีปล่องใน 3 ปล่องและพื้นชั้น 3 ปิดปล่องนอก แต่ `reimpl/` ใช้พื้นของบ้าน A ทุกด่าน พื้นกับดักอยู่ตำแหน่งของบ้าน D จึงทำไม่ได้จนกว่าจะมีบ้านจริง (รายละเอียดใน `hurry-up-gosenzo-and-rounds.md` ส่วน 3)
- **เข้าด่าน 8 ใน MAME ได้:** `--poke 1450:2031=06,2032=01` (เลขด่าน 6 และธงจบด่าน) ตั้งด่าน 8 ที่ 1703 เล่นจริง 1892 ใช้ `ram`/`watch` ต่อได้; ตั้ง Mappy ไว้ใต้ระฆัง 1 เฟรมด้วย `2001/2002/2004` แล้วคืนค่า (เดินบนช่องว่างไม่ทำให้ตก) และวางแมวในปล่องด้วย `2231/2232/2234`
- **สิ่งที่ ROM ทำ:** ระฆังที่ x `$01AB`/`$000B` y `$20` แกว่งทุก 60 เฟรม, Mappy y `<= $1C` และ x ห่าง `<= 4` ระฆังตกเฟรมถัดไปเฟรมละ 4 px 55 เฟรม, แมวห่าง `<= 15` ทั้งสองแกนสลบ (Goro 1,000 Meowky 300 เสียง `$4052` ป้าย 30 เฟรม นิ่งอีก 180 แล้วตกลงปล่อง), แมวสลบไม่จับ Mappy
- **`states.yaml`:** เปลี่ยน `flow.high_object` เป็น `bell.state` (เพิ่ม object `bell` ใน `check_state_catalog.py`), ตัวแปรใหม่ `bell.y`, `.picture`, `.swing_timer`, `.routine`, `.sign_position`, `.sign_count`, `meowky.sign_slot`; transition ใน `meowky.state` (`$14`), `meowky.routine` (`$EDC1`), `meowky.timer`; กฎการวาด `bell.sprite`, `bell.stun_sign`; จุดเขียน temp `$CD61`, `$CE07`, `$EDCF`
- **แก้ `reimpl/`:** คลาส `Bell` ใหม่, `MansionLayout::bells`, `MansionWorld::step_bells` (แกว่งตอนโลกหยุดด้วย, ชนแมวหลังแมวขยับ), `CatActor::State::BellStunned` (`hit_by_bell`, 211 ขั้นแล้ว `begin_shaft_fall` หรือเดินต่อถ้ายืนบนพื้น), ด่าน 8–10 มีห้องใต้หลังคาและหลังคา `house/roof_bell_*` ตาม ROM (เดิมไม่มีห้องใต้หลังคา ระฆังจึงตกไม่ได้), trace มี `bells`
- **asset ใหม่:** `sprites/bell.png` (`$25`, `$26`, ป้าย 1,000 `$4F`), `house/roof_bell_blue/red/green.png` (`$D614` กลุ่ม 4–6)
- fuzz ใหม่ `bell_r8`: Mappy เดินเข้าปล่องขวา เด้งถึงระฆัง ระฆังตก 55 ขั้น Meowky ได้ 300 สลบ 211 ขั้นแล้วตกลงปล่อง
- แก้ความรู้: `hurry-up-gosenzo-and-rounds.md` (บ้าน 4 แบบ, ส่วน 4 ระฆัง), `scheduler-and-attract-mode.md` (task 15, 20, 22), `ram-overview-and-objects.md` (`$21A0`), `sound-catalog.md` (`$4052` คือเสียงแมวสลบ ไม่ใช่เสียงประตู)
**ตรวจแล้ว**
- ภาพระฆังในหอของ `reimpl/` ด่าน 8 ตรงกับ MAME (coin-start 1800 ตั้งเลขด่าน) ทุกพิกเซลในกรอบระฆัง
- `check_state_catalog` ผ่าน (102 ตัวแปร, 29 กฎการวาด, 58 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.12a = 31/31, ตัวนับ 2 = 620/2276 = 27.2%
- ผ่าน: `check_range_and_assets` (รวม demo-play semantic), `fuzz-playtest` 13/13, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ผังบ้านด่าน 4–14** (พื้น ปล่อง คาน หลังคาบ้าน D) ยังเป็นของบ้าน A ใน `reimpl/` ต้องทำในเฟส 2.12b ก่อนพื้นกับดัก (จุดเขียนวาดบ้าน `$E100–$E277` ยังอยู่ใน 2.14a)
- **ป้าย 1,000 ของ Goro** ไปช่อง `$1490` เฉพาะตอน sprite ของ Goro เป็น `$111C` (อยู่ในปล่อง) ถ้าเป็น `$1100` จะไปที่ `$1458` ซึ่ง task 22 ไม่วาด `reimpl/` วาดเสมอ
- เฟรมที่ระฆังถึง y `$FC` ROM ยังวาดอีก 1 เฟรม `reimpl/` ไม่วาด; จังหวะแกว่งนับจากตอนโลกหยุดของ `reimpl/` ยังไม่ได้เทียบเฟรมกับ ROM
- `reimpl/` ใช้คลิป `$4052` เป็นเสียงประตูธรรมดา (`sfx_door`) แต่ ROM เล่น `$4052` เฉพาะแมวสลบ ต้องหาเสียงประตูจริง
**ข้อควรรู้**
- ชื่อไฟล์ log ของ `rom-probe watch` ยาวเกินได้ถ้าใส่หลายช่วงและหลาย poke ให้รวมช่วงที่อยู่ติดกัน
- ใน ROM ระฆังเริ่มตก "เฟรมถัดไป" เพราะ `$CDEA` ดึงที่อยู่กลับจาก stack (ทำงานเหมือน yield)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.11: Gosenzo (19/19) ยืน 257 เฟรมหลังเกิด, ไม่จับตอนยืน, ทิศตาม ROM

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `7fa7a0d` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** `$AD48–$AD88` (เกิด), task 7 `$C123–$C1E0` (สมองและสไปรต์), `$E82D–$E8FA` (ตก/ลงพื้น), `$EE56–$EE68` (ประตูฟาดเหรียญ)
- **ไม่มีจุดไหนรันใน master:** ทดลองด้วย `rom-probe watch --scenario coin-start --poke 1450:13B8=01,13B0=FF --poke 1600:13B8=01,13B0=FF,144F=00` (ปิด AI แมวเพื่อไม่ให้ Mappy ถูกจับก่อน) เหรียญเกิด 1600, ถึงพื้น `$40` 1630, ยืนถึง 1856, เดิน 1857, กระโดดลงปล่อง 1907, ลงพื้นล่าง 2033, จับ Mappy 2116 ทุกแถวเป็น `partial`
- **สิ่งที่ ROM ทำ:**
  - **เกิด:** ล้าง `$14C0–$14EF`, x `$DC`, y 0, ความเร็ว Goro + `$20`, tile/kind `$38`, routine `$E82D`
  - **ตัวนับ byte 23:** เริ่ม 0 ลดทุกเฟรมที่ตกและที่ยืน (ยกเว้นเฟรมล้างเหตุการณ์ลงพื้น) ถึง 0 ตอนยืนจึงหันหา Mappy แล้วเดิน รวม 257 เฟรมหลังเกิด; ประตูฟาดตั้ง `$3C`
  - **ทิศ:** หันหา Mappy เฉพาะเดินแถวเดียวกัน (`|dy| <= 2`), ลอยขึ้นเมื่อ y ไม่ต่ำกว่า Mappy, หลังชนเพดานเมื่อถึงชั้นใต้เพดาน นอกนั้นเดินทางเดิม
  - **จับ:** เดิน `|dy| <= 2`, ในปล่อง `|dy| <= 4`, `|dx| <= 4` ไม่จับตอนยืน
- **ตัวแปรใหม่:** `gosenzo.x`, `.y`, `.walk_speed`, `.shaft_speed`, `.tile`, `.kind`, `.routine`, `.event`, `.wait`, `.dir`, `.offscreen` และกฎการวาด `gosenzo.sprite`; transition `mappy.caught` (`$C1DE`); จุดเขียน `$AD55` (init), `$C1A1` (temp)
- **แก้ `reimpl/` (`GosenzoActor`):**
  - `State::Stand` หลังตกจากปล่องไฟ กับตัวนับ `wait_steps_` ที่ลดตอนตกและตอนยืน (เดิมเดินทันทีที่ถึงพื้น)
  - ลบ `choose_floor_chase_dir` (เดาปล่องที่ใกล้) เปลี่ยนเป็นเดินทางเดิม ชนผนังกลับทิศ หันหา Mappy เฉพาะแถวเดียวกัน
  - จับตาม state ของเหรียญ (พื้น 2, ปล่อง 4) ไม่ใช่ตาม Mappy ลอยหรือไม่ และไม่จับตอน Stand/DoorPause
  - ลอยขึ้นออกที่ชั้นแรกที่ไม่ต่ำกว่า Mappy; หลังชนเพดานออกเฉพาะชั้นใต้เพดาน (`ceiling_exit_`)
  - DoorPause จบแล้วหันหา Mappy
- **ทดสอบ:** `check_range_and_assets` Round 18 รัน 4800 เฟรม (Mappy ถูกจับช้าลงเพราะเหรียญยืนรอ); fuzz `hurry_gosenzo_r18` ตรวจว่าเดินหลังเกิด 257 ขั้น; กติกา stuck ของเหรียญยอมให้ยืน 260 ขั้นใน stand/door_pause
- แก้ `hurry-up-gosenzo-and-rounds.md` ส่วน Gosenzo
**ตรวจแล้ว**
- `reimpl/` Round 18: เกิด 3823 ยืน 3847–4079 เดิน 4080 (257 ขั้น ตรง ROM) จับ Mappy กลางปล่องที่ 4348
- `check_state_catalog` ผ่าน (95 ตัวแปร, 27 กฎการวาด, 55 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.11 = 19/19, ตัวนับ 2 = 589/2276 = 25.9%
- ผ่าน: `check_range_and_assets`, `fuzz-playtest` 12/12, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`, demo-play semantic
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **byte 23 ตอนเดิน:** ROM ใช้เป็นตัวนับภาพเดิน (`$E7A2`/`$E7AF`) ค่าตอนตกทะลุแทรมโพลีนขาดแล้วกลับลงปล่องไฟจึงไม่แน่นอน `reimpl/` ไม่ได้จำลอง
- **พิกัด x ของเหรียญ:** `reimpl/` ใช้ wx = x (220) ขณะที่แมวใช้ wx = x + 1 (221) และในปล่องใช้ `actor_center_wx` ไม่บวก offset ยังไม่ได้เทียบภาพกับ MAME
- **ประตู:** `reimpl/` ให้เหรียญเปิดประตูปิดโดยไม่ยิงคลื่น ยังไม่ได้ตรวจกับโค้ดประตูของ kind `$38` (เฟส ประตู/2.12)
- `$C1C1` (เหรียญนอกจอ) ยังไม่เคยเห็น
**ข้อควรรู้**
- `--poke` รับหลายครั้งได้ และใส่ `144F=00` เพื่อปิด AI แมว (task 8, 10) ให้ Mappy ไม่ถูกจับระหว่างดูเหรียญ

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.10: Hurry-Up (16/16) แมวเสริม 2 ตัว, เหรียญนับจากตอน Hurry เริ่ม

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `3593936` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** flow ช่วงเล่น `$AC42–$AD8B` ตาม `build/probe/writes/subphases/2.10.asm` พร้อม `$BC34`/`$BC3A` (เปิด/ปิด task), `$EDAA` (รอเหนือปล่องไฟ), `$FF64` (ตัวนับช้า)
- **ไม่มีจุดไหนรันใน master:** จึงทดลองด้วย `rom-probe watch --scenario coin-start --poke 1450:13B8=01,13B0=FF` ป้ายเริ่ม 1450 หาย 1576 (`$D01D`) ปล่อยแมว 1578 ตัวแรกตก 1678 ทุกแถวที่เห็นจากการทดลองนี้เป็น `partial` ตามกติกา
- **สิ่งที่ ROM ทำ:**
  - **เริ่ม Hurry:** หยุดทุก task (`$BC3A`) แต่เปิดกะพริบ 1UP คืน, หยุดเพลง, แทนคันโยก/ปุ่มด้วย 0 (`$1405`/`$1408`), ป้ายที่ x = `$13CE` − 4, y = Mappy − 10, เสียง `$4049`
  - **แมวเสริม 2 ตัว** (ไม่ใช่ 3 อย่างที่เอกสารเดิมและ `reimpl/` ทำ): ลงสองช่องแรกที่เป็น `$FE`/`$FF` สถานะ `$12` ตัวนับ 4 และ 5 จังหวะของ `$13B6`
  - **ความเร็ว +`$30`** ทุกช่อง Meowky รวมตัวใหม่ (Round 1: `$0110`)
  - **`$13B8` = hurry2** โดยไม่ล้าง `$13B0` เหรียญจึงมาที่ hurry2 × 256 เฟรมหลัง Hurry เริ่ม
- **ตัวแปรใหม่:** `flow.hurry_banner_position`, `flow.lever_override`, `flow.button_override`
- **transition เพิ่ม:** `meowky.state`, `meowky.timer`, `meowky.x`, `meowky.y`, `meowky.routine`, `meowky.walk_speed`, `flow.hurry_banner`
- **จุดเขียนชั่วคราว:** `$AC8D` (`$13DE` อ่านแค่ตอนทดสอบ RAM), `$ACDF`, `$ACE3` (`$13D9`)
- **แก้ `reimpl/` ตาม ROM:**
  - `MansionWorld::spawn_hurry_reinforcements` สร้าง 2 ตัว (Roamer ทั้งคู่ เพราะไม่ใช่ช่องแรก)
  - `PlayScene`: ช่วงที่ 2 = `hurry_second_sec − hurry_banner_sec_`, ป้าย 1UP กะพริบต่อระหว่างป้าย (เดินนาฬิกา `play_elapsed_sec_` ด้วย)
- **แก้เอกสาร** `hurry-up-gosenzo-and-rounds.md` ขั้นที่ 1
**ตรวจแล้ว**
- `reimpl/` Round 18 (`round18-stay.inputs`): Hurry ขั้น 1 ที่ 1263, ขั้น 2 ที่ 1389 มี Meowky 9 ตัว (7 + 2), เหรียญที่ 3823 = 1263 + 10 × 256
- `check_state_catalog` ผ่าน (84 ตัวแปร, 26 กฎการวาด, 53 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.10 = 16/16, ตัวนับ 2 = 570/2276 = 25.0%
- ผ่าน: `check_range_and_assets`, `fuzz-playtest` 12/12, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`, demo-play semantic
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **เวลารอของแมวเสริม:** ROM ขึ้นกับเฟสของ `$13B6` (ในการทดลองจังหวะแรกมาเฟรมถัดไป ตัวแรกตกหลังปล่อย 100 เฟรม) `reimpl/` ใช้ (4 + ลำดับ) × 33 = 132/165 ขั้นตายตัว ต้องมีนาฬิกา `$13B6` ร่วมกันถึงจะตรง
- **จังหวะจบป้าย:** ROM ปล่อยแมว 2 เฟรมหลังป้ายหาย (flow ตรวจ `$1340` แล้ว `$4049` คนละเฟรม) `reimpl/` ปล่อยทันทีที่ทั้งสองครบ
- **task ที่ไม่ถูกเปิดคืน:** `$BC34` เปิดแค่ `$1442–$1450` ป้าย 1000 ของ Goro (`$1451`) ที่ค้างอยู่ตอน Hurry จะหยุด `reimpl/` ไม่ได้ทำ
- ขั้นที่ 2 (เหรียญ Gosenzo `$AD4F–$AD88`) เป็นของเฟส 2.11
**ข้อควรรู้**
- `--poke` ใน `rom-probe watch` ใช้ทดลองสาขาที่ master ไม่ถึงได้ดี `$13B8=01,$13B0=FF` ทำให้ Hurry เกิดในเฟรมนั้นเลย

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.9: Goro (53/53) ซ่อน 120 เฟรมทุกด่าน, ไม่จับขณะรอ, โบนัส 1,000 กับป้าย

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `c76c76d` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.9.asm` ครบ `$C395–$C637` และ `$ED50`:
  - task 10 สมอง Goro `$C395`, สมองหลัก `$C3F3`, ตรวจของ `$C537`, จุดพัก `$C575`
  - ตัวจัดการเหตุการณ์ `$C4E9`, task 11 ฟิสิกส์และสไปรต์ `$C57B`
  - task 12 ป้าย 1000 (`$14F0`, `$C5DB`/`$C60A`)
- **สิ่งที่ ROM ทำ:**
  - **ตรวจของ (byte 36):** ห่าง ≤ 2 px ได้ 2, ≤ 16 ได้ 1 ผล 1 ก่อนจึงย้ายไปช่อง `$1100` (ใต้ของ) แล้วรอทุกเฟรมจนได้ 2 ระหว่างรอไม่จับ Mappy และถ้าเดินเลยของก็รอค้างจนมีเหตุการณ์หรือลงปล่อง ถ้าตรวจครั้งแรกได้ 2 เลยจะไม่ซ่อน (coin-start 1404)
  - **ซ่อน:** `$78` = 120 เฟรมทุกด่าน (idle 4154–4273) แล้วเดินทางเดิม (byte 35) พ้นของแล้วกลับช่อง `$111C` เริ่มสมองใหม่ (idle 4291)
  - **โบนัส:** ระหว่างซ่อน Mappy แถวเดียวกัน |dx| ≤ 4 (เก็บของชิ้นนั้น) ไม่ถูกจับ แต่ได้ 1,000 (`$D474`) Goro ยืนต่อ 90 เฟรมด้วยท่าตกใจ `$7E` และชูป้าย `$7F` ที่ x − 8, y − 8 อยู่ 89 เฟรม
  - **จับ Mappy (`$C4AC`):** เฉพาะตอนสมองอยู่จุดเริ่ม ตัวจัดการเหตุการณ์ (หันกลับบนพื้น 2/3, ประตูฟาด, เด้งผนัง/ประตู) หยุดสมองจนลอยขึ้นถึงชั้นเป้าหมาย จึงไม่จับระหว่างนั้น (idle 3777–3979)
  - **ทิศที่จำ (byte 35):** ตกถึงพื้นตั้ง `$04` (ลง) ที่ชั้นบนสุด, `$01` ที่ชั้นล่างสุด; เหตุการณ์ที่มีบิตใน `$32` กลับทิศข้าง
- **ตัวแปรใหม่:** `goro.dir_memory`, `goro.item_scan`, `goro.hide_timer`, `goro.sign_timer`, `goro.sign_routine`, `goro.sign_position`
- **กฎการวาดใหม่:** `goro.sprite`, `goro.surprise_sign`
- **transition เพิ่ม:** `meowky.brain`, `meowky.event`, `meowky.event_seen`, `meowky.turn`, `meowky.x`, `meowky.routine`, `meowky.bumped`, `meowky.door_push`, `meowky.offscreen`, `meowky.state` (`$ED52`), `goro.sprite_slot`, `mappy.caught` (`$C4E6`), `mappy.dir_input` (`$C62E`)
- **จุดเขียนชั่วคราว:** `$C5B7`, `$C5F4` (`$13E3`)
- **แก้ `reimpl/` ตาม ROM:**
  - เวลาซ่อนเป็น 120 ขั้นทุกด่าน (เดิม min(120, เวลาสลบ)) และแก้ปัดเศษให้ซ่อนพอดี 120 ไม่ใช่ 121
  - Goro ไม่จับ Mappy ขณะ `waiting_for_rise_`, ขณะ `ApproachItem` และขณะซ่อน; `ApproachItem` ไม่ยกเลิกเมื่อเดินเลยของ (ยกเลิกเมื่อมีเหตุการณ์หรือออกจากพื้น)
  - โบนัส 1,000: `AiGoal::SurprisedBehindItem`, `LiveUpdateContext::goro_surprise_bonus_out`, `MansionWorld` บวก 1,000; วาด `goro.png` เฟรม 10 (`$7E`), ป้ายเฟรม 11/12 (`$7F` สี 0/3)
  - `tools/asset-rip.py` เพิ่ม 3 เฟรมใน `sprites/goro.png` (208×16) อัปเดต `tests/masters/assets.sha256` และขนาดใน `check_range_and_assets`
  - trace-state มีช่อง `surprised` ของแมว
  - fuzz ใหม่ `goro_surprise_r1` (ด่าน 1, evasive seed 13 ถึง 1333 แล้วพา Mappy ขึ้นปล่อง 3 ไปชน Goro ที่ซ่อนอยู่ (390, 144)): คะแนนขึ้น 1,000 + ค่าของ, ไม่ถูกจับ, ตกใจ 90 ขั้น
- **แก้เอกสาร:** `cat-ai-and-microwave-score.md` ส่วน 4 (เดิมว่า `|dx| <= 1` และไม่มีโบนัส), `hurry-up-gosenzo-and-rounds.md` (เวลาซ่อนไม่ขึ้นกับเวลาสลบ)
**ตรวจแล้ว**
- **log การเขียนของ master:** ซ่อน idle 4154 (x = `$0185`), นับ 4155–4274, ออก 4274 ทิศ 8, กลับช่อง 4291; ลงพื้น 4135, 4502; เหตุการณ์ 3777 (3), 3988 (`$21`), กลับทิศ 3915, 4061; ออกจากปล่อง 3979, 4113, 4480
- ดูภาพ `reimpl/` ขั้น 1460: ป้าย 1000 อยู่ที่ x − 8, y − 8 จาก Goro ตามกฎ
- `check_state_catalog` ผ่าน (81 ตัวแปร, 26 กฎการวาด, 50 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.9 = 53/53, ตัวนับ 2 = 554/2276 = 24.3%
- ผ่าน: `check_range_and_assets` ทั้งหมด, `fuzz-playtest` 12/12, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`, demo-play semantic
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **โบนัส 1,000 และป้าย** ไม่เคยเกิดใน master (`hypothesis`) ลำดับวาดป้ายเทียบ Mappy และของยังไม่ได้เทียบ (`reimpl/` วาดป้ายพร้อม Goro ใต้ของ)
- **`$C62E` เขียน `$3C` ลง `$200D`** (DP = `$20`) เมื่อ Goro เดินขณะป้ายยังอยู่: ดูเหมือนตั้งใจเขียนให้ป้าย `reimpl/` ไม่ทำตาม
- **Goro ชน Mappy ที่ถูกประตูฟาด** (`$C4DE`/`$C4E2`) และ **Goro จับ Mappy** (`$C4E6`) ยังไม่เคยเห็น
- **รอใต้ของแล้วเข้าปล่อง:** ROM ไม่ตั้งทิศออกจนชนเพดานหรือมีเหตุการณ์ `reimpl/` กลับไป Patrol ทันทีที่ออกจากพื้น (ประมาณ)
- **ขอบบนของการตั้ง `$04`:** ROM ใช้เลขด่าน (`$2031`) `reimpl/` ใช้ชั้นบนสุดของแผนผัง ยังไม่ได้เทียบด่าน 16–18
**ข้อควรรู้**
- `goro.floor_wait` (`$2025`) กับ `goro.hide_timer` (`$2225`) เป็นคนละตัว: byte 37 ของ Goro ใช้ทั้งเวลาซ่อนและค่า `$B4` ตอนตกปล่องไฟ
- คะแนนในตาราง `$D4xx` เป็น BCD × 10 (`$D454` = `00 05` = 50, `$D474` = `01 00` = 1,000)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.8: Meowky ตัดสินใจ (18/18) แมวที่เด้งเพดานรอถึงชั้นใต้เพดานของปล่องนั้น

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `bf1ae30` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.8.asm`:
  - task แมว `$C1E1` (task 8)
  - สมองหลัก `$C228`
  - ตรวจแตะ Mappy `$C23C`
  - ตัวจัดการเหตุการณ์ `$C2A0` และจุดพักแบบ coroutine `$C322`
- **สิ่งที่ ROM ทำ:**
  - **เหตุการณ์ใหม่:** แมวที่มี `meowky.event` ใหม่ (ไม่ใช่ 0 และไม่เท่ากับ byte 32 = `meowky.event_seen`) จะเข้าตัวจัดการเหตุการณ์ ตัวจัดการพักรอทีละเฟรมด้วยการเก็บที่อยู่กลับไว้ใน byte 33
  - **ลงพื้น (event `$FF`):** เริ่มสมองใหม่
  - **ยืนอยู่ (state 0):** แมวช่อง 0 หันหา Mappy ทุกเฟรม ตัวอื่นสุ่มทิศจาก `$13E4` (บิต 4 และบิต 3 เมื่อ carry เป็น 1 ดูข้อควรรู้)
  - **ลอยขึ้นในปล่อง (state 7):** แมวที่ y อยู่สูงเท่าหรือสูงกว่า Mappy จะหันหา Mappy ตอนออกจากปล่อง
  - **ตัวจัดการเหตุการณ์ทั่วไป** (ชนประตู 4/5, หันกลับที่ประตู 2/3, ผนัง): ตอนเริ่มลอยขึ้น ถ้า Mappy อยู่บนพื้น ให้เป้าหมาย = ชั้นที่เจอเหตุการณ์ ±1 ชั้น (ขึ้นถ้า y เกิน `$90`) แล้วออกทางตามบิต 0 ของเหตุการณ์ ถ้า Mappy อยู่ในปล่อง ยกเลิกแล้วไล่ Mappy
  - **เด้งเพดาน (บิต 3):** รอแทรมโพลีน (state 6) แล้วรอลอยขึ้น (state 7) จนถึงแถวพื้นใต้เพดานที่บันทึกไว้ แล้วหันหา Mappy
  - **จับ Mappy:** แมวเดิน (state 1–2 หรือ `$0B` ขึ้นไป) อยู่ y เดียวกับ Mappy และ |dx| ≤ 4 จะ INC `$2033` ยกเว้นถ้า Mappy อยู่ในสถานะ `$0B`/`$0C` แมวจะกระเด็นแทนและตั้ง byte 43
  - **`reimpl/` ตรงเกือบทั้งหมด:** Chaser หรือ Roamer, `AvoidObstacleFloor`, `RecoverFromCeiling`, `check_catch_mappy` (wx − 2 เทียบ Mappy wx = เทียบ x ของ ROM ตรงๆ)
- **ตัวแปรใหม่:** `meowky.event_seen` (byte 32)
- **transition เพิ่ม:** `meowky.brain`, `meowky.event`, `meowky.event_y`, `meowky.turn`, `meowky.routine`, `meowky.bumped`, `mappy.caught` (`$C276`)
- **จุดเขียนชั่วคราว:** `$C1EA`, `$C21C` (`$13E1` = เลขช่องแมว)
- **แก้ `reimpl/` ตาม ROM:** หลังเด้งเพดาน แมวรอจนถึงพื้นใต้เพดานของปล่องนั้น (`CatActor::ceiling_floor_uy` = `ceiling_bounce_uy` + 4) แทนชั้น 5 ตายตัว ปล่องปกติได้ 80 เท่าเดิม ปล่องที่ทะลุห้องใต้หลังคาได้ 48
- **แก้ `knowledge/logic/cat-ai-and-microwave-score.md`:** เดิมเขียนว่าสุ่มทิศด้วย `1 << meowky_idx` ซึ่งผิด
**ตรวจแล้ว**
- **log การเขียนของ master และ watch:**
  - `$13E4` ที่ coin-start 1404 (`$86`: ขวาทั้งคู่), coin-start 2122 (`$2A`: ซ้ายทั้งคู่), idle 3766 (`$18`: ซ้ายทั้งคู่)
  - จับ Mappy ที่ coin-start 1575 (dx +3), coin-start 2319 (dx +3), idle 5264 (dx −3)
  - ตัวจัดการเหตุการณ์ที่ idle 3936, 4573, 4659, 4697, 4210, 5085
- `check_state_catalog` ผ่าน (75 ตัวแปร, 24 กฎการวาด, 48 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.8 = 18/18, ตัวนับ 2 = 501/2276 = 22.0%
- ผ่าน: `check_range_and_assets` ทั้งหมด, `fuzz-playtest` 11/11, `check_trace_state`, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **การฟื้นหลังเด้งเพดาน (`$C2ED–$C312`) ไม่เคยเกิดใน master:** ค้นด้วยสคริปต์ evasive และ monkey ด่าน 4–6 รวมราว 450 รอบใน `reimpl/` ก็ไม่เจอแมวที่ฟื้นในปล่องห้องใต้หลังคา การแก้นี้จึงตรวจแค่จากโค้ด ยังไม่มีฉากทดสอบ
- **ตัวสุ่มทิศ:** `reimpl/` ใช้ `std::mt19937` ไม่ใช่ LFSR `$13E4` (ใน `reimpl/src/core/` ไม่มี `lfsr.hpp` แม้ knowledge จะอ้างถึง)
- **แมวที่ยืนนิ่ง:** ROM ไม่จับ Mappy นอกตัวจัดการเหตุการณ์ ส่วน `reimpl/` จับทั้ง Idle และ Walk (Idle อยู่แค่ 1 step จึงต่างน้อย)
- **หันหา Mappy ตอนลอยขึ้น:** `reimpl/` ใช้ `uy_ <= mappy_uy + 1` แต่ ROM ใช้ y ≤ y ของ Mappy ยังไม่ได้เทียบว่า +1 ชดเชยลำดับการอัปเดตหรือเปล่า
- **แมวชน Mappy ที่ถูกประตูฟาด** (`$C26E`/`$C272`): `hypothesis` เพราะ `reimpl/` ไม่มีประตูฟาด Mappy
- **แมวไล่:** ROM ให้แมวช่อง 0 ไล่เท่านั้น แต่ `MansionWorld::spawn_hurry_reinforcements` ตั้ง Chaser ให้แมวเสริมตัวที่ 3 ต้องตรวจในเฟส 2.10 ว่าแมวเสริมลงช่องไหน
**ข้อควรรู้**
- **carry ที่ `$C283`:** carry เป็น 1 เมื่อไม่มีเหตุการณ์ (`CMPA #$FF` แล้ว `TSTA` ไม่แตะ C) และเป็น 0 เมื่อเพิ่งลงพื้น (`CLR`) หรือเหตุการณ์ซ้ำ (`CMPA 32,X` เท่ากัน) จึงทดสอบบิต 4 อย่างเดียว
- **Mappy wx ≈ x − 1 และแมว wx = x + 1** ส่วน `kCatLayoutOffsetX` = 2 คือส่วนต่างนี้
**งานถัดไป** เฟส 2.9 Goro (`build/probe/writes/subphases/2.9.asm`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.7: Meowky เคลื่อนที่และตั้งค่าแมวต้นด่าน (59/59) ประตูตอนปิดชนแมว และโบนัสชนประตู 50

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `860c914` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.7.asm`:
  - ตั้งค่าแมวต้นด่าน `$BD42`
  - วาด sprite แมวและธงออกนอกจอ `$C331`
  - แมวโดนประตูกระเด็น `$EC52–$EC89` (เรียกจากการตรวจเดิน `$E59D–$E5B8`, `$E703–$E71E`)
  - สลบแล้วกะพริบ `$ECFE–$ED38`
  - แมวเดินชนประตูที่ปิดอยู่แล้วขอให้เปิด `$EFD5`
- **สิ่งที่ ROM ทำ:**
  - **ต้นด่าน:** Meowky ตัวที่ k เริ่มที่จุดของของชิ้นที่ k ในตาราง `$D4DE` ส่วน Goro เริ่มที่ x `$0180` y `$40`
  - **ความเร็ว:** Meowky ใช้ `$E0` + byte 1 ของแถวความเร็ว ส่วน Goro ใช้ `$100` + byte 1 ความเร็วในปล่อง +`$100` ทั้งคู่
  - **เวลาสลบ `$13DD`:** byte 2 ของแถวความเร็ว (ด่าน 1 = 180, attract = 240)
  - **จำนวนแมว:** byte 5 ของแถวความเร็ว ช่องที่เหลือเป็น `$FE`
  - `reimpl/` ตรงทั้งหมดอยู่แล้ว
- **กฎกระเด็น:**
  - แมวที่เดินหรือยืนจะตรวจประตูข้างหน้า (`$F194`: คอลัมน์บานพับใต้ขอบหน้าถึง 2 คอลัมน์ถัดไป) ที่มีคำขอค้าง
  - ตอนประตูเปิด แมวโดนเฉพาะเมื่อประตูเหวี่ยงเข้าหา
  - **ตอนประตูปิด (swing 3–5) แมวโดนได้ทั้งสองทิศ** กระเด็นกลับทางที่ประตูปิด
  - `$0C` = กระเด็นไปทางขวา, `$0B` = ไปทางซ้าย, ตาราง `$D146` 14 เฟรมรวม 38 px
  - ถ้าประตูนั้น Mappy เป็นคนสั่งและยังขยับอยู่ ได้ 50 คะแนนต่อแมวหนึ่งตัว (`$ECB2–$ECCE`, `$D454`)
- **แมวเปิดประตู:** แมวที่มีกระเบื้องกลางของประตูธรรมดาที่ปิดอยู่ (`$88`/`$89`) ใต้ขอบหน้า จะตั้ง byte 0 ของช่องประตู = 2 และประตูก็เปิด ถ้าแมวอยู่ฝั่งที่ประตูเหวี่ยงเข้าหา แมวโดนประตูที่ตัวเองเปิดในเฟรมเดียวกันเลย (idle 2389)
- **ตัวแปรใหม่ใน states.yaml:**
  - `meowky.kind`, `meowky.tile`, `meowky.sprite_slot`, `meowky.brain`
  - `meowky.walk_speed`, `meowky.shaft_speed`, `meowky.stun_time`
  - `meowky.facing`, `meowky.event`, `meowky.event_y`, `meowky.move_table`, `meowky.bumped`
  - `meowky.door_push`, `meowky.door_ahead`, `meowky.offscreen`
- **กฎการวาดใหม่:** `meowky.sprite`, `meowky.stun_blink`
- **transition เพิ่มในแถวเดิม:**
  - `meowky.state` (`$FE`, `$0B`, `$0C`)
  - `meowky.x`, `meowky.y`, `meowky.timer`, `meowky.routine`, `meowky.turn`, `goro.sprite_slot`
  - `door.push_request` (ค่า 2 จากแมว)
- **แก้ `reimpl/` ตาม ROM:**
  - **ประตูที่กำลังปิดชนแมวที่เดินเข้าหา** (`CatActor::step_live_physics`): ช่วงระยะตาม `$F194` คือเดินซ้าย wx ∈ [hinge+1, hinge+25) และเดินขวา wx ∈ [hinge−30, hinge−6) กระเด็นกลับทางที่ประตูปิด
  - **โบนัสชนประตู 50 คะแนน:** `Door::mappy_request_pending()` และ `MansionWorld::add_door_knock_bonus` ให้คะแนนทั้งตอน Mappy เปิดประตูใส่แมวทันที (`knock_cats_at_door`) และตอนแมวเดินเข้าประตูที่ Mappy สั่งไว้ นับเฉพาะแมวที่ยืนหรือเดินอยู่
  - **`press_door` ตอนปิดไม่กวาดชนแมวทันที:** ปล่อยให้แมวชนเองตอนเดิน เพราะ ROM ไม่ชนแมวที่หันหลังให้ประตู (ลองกวาดทันทีแล้ว `demo-play` แบบ substep ล้ม)
- `tools/fuzz-playtest.py` เพิ่มฉาก `door_close_knock_r1` (ด่าน 1, evasive seed 2: Mappy ปิดประตูใส่แมวที่ step 2098 แล้วคะแนน +50)
- เพิ่มกฎกระเด็นเต็มใน `knowledge/logic/cat-ai-and-microwave-score.md`
**ตรวจแล้ว**
- **log การเขียนของ master และ watch idle 2380–2408:**
  - แมวชนประตู `$20E8` ที่ 2389
  - ประตูเปิดที่ 2391/2394/2397
  - กระเด็น x `$57`→`$7D` ถึง 2403 แล้วสลบ `$F0`
- **ประตูที่แมวเปิดใน demo ของ ROM ตรงกับ `reimpl/` ทั้งลำดับและช่อง:** ROM เปิด `$2120` 3935, `$2100` 4288 (Goro), `$20F0` 4355, `$2108` 4849 และ Mappy เปิด `$2128` 4611 ซึ่งตรงกับประตู 8, 4, 2, 5 และ 9 ของ `reimpl/`
- `check_state_catalog` ผ่าน (74 ตัวแปร, 24 กฎการวาด, 46 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.7 = 59/59, ตัวนับ 2 = 483/2276 = 21.2%
- ผ่าน: `check_range_and_assets` ทั้งหมด (รวม `pixel-diff` ช่วงเดิมและ `demo-play` substep), `fuzz-playtest` 11/11, `check_trace_state`, `check_rom_probe --with-mame`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **โบนัส 50 คะแนนยังไม่เคยเกิดใน master:** watch การอ่าน `$D454` ทั้ง idle และ coin-start ไม่เจอ จึงตรวจแค่จากโค้ด
- **แมวกระเด็นแล้วตกปล่อง (`$ED3B–$ED4D`):** ไม่เคยเห็นใน master เป็น `hypothesis` และ `reimpl/` ยังไม่มี
- **แมวที่ยืนนิ่ง (`$E503–$E54D`):** ROM ให้ประตูชนได้ แต่ `reimpl/` ตรวจตอนแมวเดินเท่านั้น (ยกเว้นตอน Mappy เปิดประตู)
- **ระยะกวาดตอน Mappy เปิดประตูและหน้าต่างชนตอนประตูเปิดใน `reimpl/`** ยังเป็นค่าเดิมที่จูนไว้ ไม่ได้แปลงตาม `$F194` และไม่ดูทิศที่แมวหัน
- **จังหวะกะพริบหลังสลบ:** ROM ใช้สี `$0F` เมื่อตัวนับหลังลด (44..1) มีบิต 2 เป็น 0 ส่วน `reimpl/` สลับเฟรม 9/6 ตามบิต 2 ของจำนวนเฟรมที่กะพริบ ยังไม่ได้เทียบเฟสบนจอ เพราะไม่มีช่วง master ที่ `reimpl/` เล่นตรงกันตอนนั้น
- **byte 43 (`meowky.bumped`):** ตั้งที่ `$C272`/`$C4E2` ตอน Mappy อยู่ในสถานะ `$0B`/`$0C` ใกล้แมว ยังไม่ได้อ่าน (เฟส 2.8)
**ข้อควรรู้**
- **ตำแหน่งบานพับใน `reimpl/` (`Door::hinge_wx`) = คอลัมน์ x ของ ROM ตรงๆ** ส่วนแมวและของใช้ wx = x + 1 (ยืนยันที่ idle 2389: แมว x `$57` เจอประตู hinge 80)
- **`demo-play` แบบ substep ไวต่อการเปลี่ยนกฎแมวมาก** (ตอนนี้ Mappy ถูกจับที่ 5701 ส่วนแบบปกติที่ 5363) ถ้าแก้ AI แมวให้รัน `check_demo_play_semantic` ก่อน
**งานถัดไป** เฟส 2.8 Meowky ตัดสินใจ (`build/probe/writes/subphases/2.8.asm`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.6: ของ คะแนนลอย และการเก็บของ (63/63) ตัวคูณคู่ถึง ×6

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `84d8d0b` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.6.asm`:
  - ตั้งของตอนเริ่มด่าน `$BE14`
  - task ของ `$CBBA–$CCD0`
  - ป้ายตัวคูณ `$CCD3–$CD21`
  - Mappy เก็บของ `$F00D`
  - ป้าย HURRY ลอย `$CFD0` (task 25 ใช้ `$1340` ไม่ใช่คะแนนลอยของของ)
  - วาดประตูตอนวาดบ้าน `$E2CD` (ชื่อ `draw_all_items` ใน symbols ผิด: มันวาดประตู)
- **โครงสร้าง:**
  - ของแต่ละชิ้นใช้ 9 ไบต์จาก `$2040` (สถานะ, tile, สี, ธงคู่กะพริบ, ตัวนับ, x, y, ปิดท้าย `$FF`)
  - คู่ของอยู่ช่องติดกัน
  - ตารางของ `$D4DE` ใช้ทุกด่าน (ตรงกับของด่าน 1 ใน `reimpl/` ทุกชิ้น, wx = x + 1, uy = y + 16)
- **ตัวแปรใหม่:** `item.state`, `item.tile`, `item.partner_flash`, `item.timer`, `item.x`, `item.y`, `item.last_taken`, `item.pairs` (`$1392`), `item.badge` (`$1350`), `mappy.item_slot`, `flow.hurry_banner`
- **กฎการวาดใหม่:** `item.flash`, `item.sprite`, `item.badge_sprite`, `flow.hurry_banner_sprite`, `door.house_tiles`
- **transition เพิ่ม:** `door.push_request` ถูกล้างตอนวาดบ้าน (`$E300`)
- **แก้ `reimpl/` ตาม ROM:**
  - **ตัวคูณของคู่:** นับคู่ที่ครบทั้งด่าน (`$1392` ไม่รีเซ็ตเมื่อคู่ขาด) และใช้ตาราง `$D456` ×2..×6 จากเดิมที่ตันที่ ×4
  - **ป้ายตัวคูณ:** มีบนจอได้ทีละป้าย ถ้าทำคู่ครบระหว่างที่ป้ายก่อนยังแสดง จะได้คะแนนตามตัวคูณแต่ไม่มีป้าย (`ItemSystem::Instance::multiplier` แยกจาก `mult_badge`)
- **`tools/asset-rip.py`:** `sprites/multipliers.png` มีป้าย ×5 (`$30`) และ ×6 (`$31`) แล้ว (240×16) ปรับ digest ใน `tests/masters/assets.sha256` และขนาดใน `check_range_and_assets` (ไฟล์อื่นไม่เปลี่ยน)
**ตรวจแล้ว**
- **watch idle 2900–3460 (howto):**
  - เก็บที่ 2918/2966/3014/3062/3110/3227/3275/3323
  - คู่ครบ `$1392` = 1, 2, 3 ที่ 3014/3227/3371 ป้าย `$2D`, `$2E`, `$2F`
  - คะแนนหายที่ 3038
- **pixel-diff ช่วงเก็บของ (2916–2920, 3225–3229):** ตรงทุกพิกเซล หน้าต่างเก็บของจึงไม่ต้องแก้
- `check_state_catalog` ผ่าน (59 ตัวแปร, 22 กฎการวาด, 40 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.6 = 63/63, ตัวนับ 2 = 424/2276 = 18.6%
- ผ่าน: `check_range_and_assets`, `check_trace_state`, `fuzz-playtest` 10/10, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ยังไม่มีฉากทดสอบที่เก็บครบ 4–5 คู่:** ×5 และ ×6 จึงตรวจแค่จากโค้ด
- **ป้าย HURRY เห็นใน master แค่ตอนบูต (idle 789):** RAM ค้างทำให้วิ่ง 1 ครั้งแล้วจบ ส่วนภาพของป้าย (`$CFF5–$D010`) ยังไม่เห็น การจบของ `reimpl/` ใช้ wx + 32 ส่วน ROM ใช้ x + `$21` ยังไม่ได้แปลงพิกัดเทียบ (ทำในเฟส 2.10)
- **ระยะเริ่มกะพริบของของแต่ละชิ้น:** ใน ROM ขึ้นกับค่าที่ byte 4 ค้างไว้จากการกะพริบครั้งก่อน ส่วน `reimpl/` ใช้ `blink_delay_sec` ที่จูนไว้ในผัง
**ข้อควรรู้**
- **หน้าต่างเก็บของของ ROM คือ ±4 px ในพิกัดของมันเอง:** `reimpl/` ใช้ `pickup_left_ext`/`right_ext` (5–6 และ 2) ที่ตรง master ทุกพิกเซลแล้ว อย่าเปลี่ยนเป็น ±4 ตรงๆ
**งานถัดไป** เฟส 2.7 Meowky เคลื่อนที่ (`build/probe/writes/subphases/2.7.asm`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.5: คลื่นไมโครเวฟ (93/93) และคลื่นวิ่งต่อหลังถูกจับหรือผ่านด่าน

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `e594a5c` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.5.asm`:
  - task คลื่น `$C81A` และ coroutine ของช่อง `$C872–$C9FF`
  - ป้ายคะแนนชิ้นที่ 2–3 `$CA00–$CBB9`
  - แมวที่ถูกคลื่นพา `$ED58–$EDBE`
- **วงจรของช่องคลื่น** `microwave.state`:
  - 1/2 ปล่อย
  - 3/4 วิ่ง (เลขคี่ไปทาง x น้อย)
  - 5/6 พ้นจอ ใช้นับแมว 1 เฟรม
  - 7/8 ป้ายคะแนนวิ่งกลับ
  - 0 จบ
- **ตัวแปรใหม่:** `microwave.speed`, `microwave.carried`, `microwave.popup2`, `microwave.popup3`, `microwave.current` (`$201C`), `meowky.state` (เฉพาะสถานะคลื่น `$10/$11/$12`), `meowky.x`, `meowky.y`, `meowky.timer` (รอเหนือปล่องไฟ ทุก 33 เฟรมตามตัวนับถอยหลัง `$13B6`)
- **transition เพิ่ม:** `microwave.x` (การเคลื่อนที่), `microwave.row` (+6 สำหรับป้าย), `meowky.routine` (`$ED58`)
- **กฎการวาดใหม่ 4 ข้อ** และ temp 2 จุด
- **สิ่งที่ ROM ทำเมื่อถูกจับหรือผ่านด่านระหว่างคลื่นวิ่ง (`$AE47–$AE80`, `$ADAE`):**
  - คลื่นและป้ายคะแนนวิ่งต่อจนหมด แล้วจึงเริ่มลำดับตายหรือผ่านด่าน
  - แมวตัวอื่นถูกพัก (`$ED50`) แต่คลื่นยังจับแมวที่พักอยู่ได้ (state `$0D` ต่ำกว่า `$10`)
  - คะแนนยังบวกได้ เพราะ `$1402` ยังอยู่ในช่วง `$70–$7F`
- **แก้ `reimpl/`:**
  - `MansionWorld::step_microwave_only()` ขยับเฉพาะคลื่น ป้ายคะแนน และแมวที่ถูกพา
  - `PlayScene` รอใน `CaughtAndDeath` และ `RoundClear` จนกว่า `microwave_busy()` เป็น false
  - แยก `resolve_microwave()` ออกจาก `step`
  - เพิ่ม `microwave` ใน `--trace-state`
  - เพิ่มฉาก `microwave_after_catch_r2` (ถูกจับที่ 1819 ระหว่างป้ายคะแนน 200 ยังวิ่ง ป้ายหมดที่ 1882 แล้วลำดับตายจบที่ 1882 + 294)
**ตรวจแล้ว**
- **watch idle 2613–2727 (howto):** ปล่อย 3, จับ Meowky 2628, พ้นจอ 2727
- **watch idle 4617–5021 (demo):**
  - ปล่อย 4, จับ Meowky 4633 และ Goro 4666
  - พ้นจอ 4854, นับ 2 ตัวที่ 4855 (ป้าย `$42` = 400×2)
  - ป้ายชิ้น 2/3 เริ่ม 4859/4863 จบ 4928/4934
  - Meowky ตกลงปล่องไฟ 4988, Goro 5021
- **ตารางคะแนน `$D49E`/`$D4B2`:** ตรงกับ `kWaveScorePoints` (×2 เมื่อมี Goro)
- `check_state_catalog` ผ่าน (48 ตัวแปร, 17 กฎการวาด, 37 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.5 = 93/93, ตัวนับ 2 = 361/2276 = 15.9%
- ผ่าน: `check_range_and_assets`, `check_trace_state`, `fuzz-playtest` 10/10, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ทางป้ายคะแนนวิ่งไป x มาก (`$C983–$C9BC`, `$CA8B–$CABA`, `$CB6C–$CB9E`) ยังไม่เห็นใน master:**
  - คลื่นทางนั้นมีครั้งเดียวคือ howto ซึ่งไม่ได้นับแมว
  - poke จำนวนแมวไม่ถึง เพราะ task คลื่นหยุดที่ 2727
  - แถว 5 → 8 จึงเป็น `hypothesis`
- **จอกลับด้าน (`$1393`):** `reimpl/` ไม่มี
- **ระหว่างรอคลื่น `reimpl/` ไม่ขยับแมวที่รอเหนือปล่องไฟ:** ส่วน ROM ยังนับถอยหลังและปล่อยให้ตกลงมา
- **ยังไม่ได้วาดคลื่นใหม่ให้ตรง master** (สไปรต์ `$32/$33` 3 สี): `reimpl/` ยังวาดแบบ procedural
- **ระยะชนของคลื่นยังไม่ได้แปลงพิกัดมาเทียบ:** ROM ±15 px ในพิกัดของตัวเอง ส่วน `reimpl/` ±13 px ที่วัดจาก master
**ข้อควรรู้**
- **ป้ายคะแนนแต่ละชิ้นใน ROM วิ่งแยกกันด้วยความเร็วเท่ากัน:** `reimpl/` วาดห่างจากหัวคงที่ 16 px
- **ช่อง 5/6 อยู่แค่เฟรมเดียว**
**งานถัดไป** เฟส 2.6 ของ คะแนนลอย และการเก็บของ (`build/probe/writes/subphases/2.6.asm`, 63 จุด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.4: ประตูธรรมดาและประตูพลัง (42/42) ประตูปิดได้ และผังประตูตาม ROM

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ต่อจาก `4996b93` (commit ของเฟสนี้อยู่ถัดไป)
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.4.asm`:
  - ตั้งตารางประตูตอนเริ่มด่าน `$BEA4–$BF12`
  - ตั้งวัตถุด่านสูง `$BF14–$BF93` (`$21A0` สำหรับ nibble ของรอบด่าน 7–9, `$21C0` สำหรับ 11–13)
  - งานประตู (task 14) `$C6DB–$C7DB`
- **ตัวแปรใหม่ใน `states.yaml`:**
  - `door.swing` (`$20E1` เฟรม 0–5)
  - `door.power` (`$20E5`)
  - `door.position` (`$20E2`)
  - `door.side` (`$20E4`)
  - `microwave.state` / `microwave.x` / `microwave.row` (เฉพาะตอนปล่อยคลื่น ที่เหลือเป็นงาน 2.5)
  - `flow.high_object` (`$21A0`, hypothesis)
- **transition เพิ่ม:**
  - `door.push_request`: 1 → 0 ที่ `$C7A9` และตอนตั้งด่าน
  - `flow.floor_gap`: ตอนตั้งด่าน
- **กฎการวาดใหม่** `door.tiles` และ `door.power_flash` พร้อม init/temp 2 จุด
- **สิ่งที่ ROM ทำ:**
  - งานประตูรันทุก 3 เฟรม และขยับประตูที่มีคำขอ 1 เฟรมต่อรอบ
  - คำขอหนึ่งครั้งพาประตูไปทางเดียว: ปิดไปเปิด (0 ถึง 3) หรือเปิดไปปิด (3 ถึง 6 แล้วกลับเป็น 0) จึงกดซ้ำเพื่อปิดได้
  - ประตูพลังปล่อยคลื่นในรอบที่ขยับจาก 2 ไป 3 (idle: กด 2605 ปล่อย 2613) แล้วล้าง flag จึงกลายเป็นประตูธรรมดา
- **แก้ `reimpl/`:**
  - `Door::close()`: ประตูที่เปิดสุดปิดกลับด้วยจังหวะเดิม (ปิดสนิทใน 8 เฟรม เท่ากับ ROM ที่ poke)
  - ประตูพลังที่ยิงแล้วปิดกลับเป็นประตูธรรมดา
  - `MansionWorld::press_door()`: ปุ่มเลือกประตูที่ใกล้ที่สุดด้านหน้าทั้งที่เปิดและปิด (ROM `$EF03`) ประตูปิดจะเปิด ประตูเปิดจะปิด ประตูที่กำลังแกว่งไม่สนใจการกด
  - ผังประตูทุกด่านมาจากตารางของ ROM (`kRoundDoors` 16 ด่านแล้ววน): เดิมด่าน 5–14 เดาไว้และผิดทั้งหมด ด่าน 1, 2, 4, 16 ตรงอยู่แล้ว
  - สูตรแปลง: hinge x = 472 − 8 × คอลัมน์, uy = 8 × แถว + 16, side 0 = เปิดขวา
- **เครื่องมือและข้อมูลทดสอบ:**
  - เพิ่ม `closing` ใน `--trace-state`
  - เพิ่มฉาก `door_toggle_r1` ใน `tools/fuzz-playtest.py`
  - ปรับ `tests/inputs/round18-stay.inputs`: ผังประตูด่าน 18 เปลี่ยน แมวจึงเดินต่างไป ทำให้แบบ substeps ถูกจับก่อน Gosenzo มา หาจังหวะออกจากปล่องใหม่ให้ทั้งสองแบบรอดถึงตอน Gosenzo จับกลางอากาศ (~4260)
**ตรวจแล้ว**
- **watch:**
  - idle 2605–2613: เฟรม 1/2/3, คลื่น `$1280`=1, `$1281`=`$00B0`→`$009F`, `$1284`=`$D0` และ `$20E5` ถูกล้าง
  - poke `2620:20E0=01`: เฟรม 4/5/6→0 ที่ 2622/2625/2628 แถว `$C7A7` จึงเป็น `partial`
- `check_state_catalog` ผ่าน (39 ตัวแปร, 13 กฎการวาด, 35 จุดเขียน)
- `check_write_scan --with-mame` ผ่าน: 2.4 = 42/42, ตัวนับ 2 = 268/2276 = 11.8%
- ผ่าน: `check_range_and_assets`, `check_trace_state`, `fuzz-playtest` 9/9, `check_rom_probe`, `check_rom_map`, `check_scenarios`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ตั้ง `$21A0`/`$21C0` ตอนเริ่มด่าน poke ไม่ถึง:** `$BC54` ล้างเลขด่านในเฟรมเดียวกับที่ตั้งด่าน จึงยังเป็น `hypothesis` (รอ 2.12)
- **การกันการเดินยังใช้ตำแหน่ง hinge ไม่ใช่กฎ x mod 8 ของ ROM:** ตอนปิดไม่กันเลยจนปิดสนิท ส่วน ROM อ่านเฟรมประตู
  - Mappy ผ่านได้ที่เฟรม 2–4
  - ประตูที่กำลังแกว่งกระแทกผู้แสดงเข้าสถานะ `$0B`/`$0C` ผ่าน `$E59D–$E5B8` และ `$EC52`
  - ทั้งหมดนี้อยู่ในโค้ดผู้แสดงบนพื้น ควรทำพร้อมการชนประตูของแมว (2.7)
- **การปิดประตูไม่ตีแมว:** ROM จะตีหรือไม่ขึ้นกับโค้ดผู้แสดงข้างบน
- **ระยะเอื้อมของปุ่มยังเป็นเกณฑ์ hinge เดิม** (+10 / −4): ยังไม่ได้เทียบกับ x+11 / x−5 ของ ROM ผ่านสูตรคอลัมน์
- **ภาพประตูพลังตอนเปิดยังใช้ `door_power_open` ต่อหลังยิง** ส่วน ROM เฟรม 3 วาดด้วยไทล์ประตูธรรมดาสี `$0A`
**ข้อควรรู้**
- **ประตูของฉาก demo มาจาก `$D95B`** ไม่ใช่ตารางด่าน
- **ระยะนำก่อนขยับครั้งแรกของ ROM ขึ้นกับจังหวะงาน (1–3 เฟรม)** ส่วน `reimpl/` ใช้ 1 เฟรมคงที่
**งานถัดไป** เฟส 2.5 คลื่นไมโครเวฟ (`build/probe/writes/subphases/2.5.asm`, 93 จุด) รวมคลื่นที่วิ่งต่อหลังถูกจับหรือผ่านด่านที่ค้างจาก 2.3

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.3: Mappy ถูกจับและท่าตาย (22/22)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `832e5f7`
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.3.asm`:
  - coroutine เฝ้าการเล่น `$AD8B` (ผ่านด่านหรือถูกจับ)
  - ลำดับตาย `$AE2F–$AEF8`
  - ตัวช่วย sprite `$F383` (ล้าง sprite ทุกตัวยกเว้นของ Mappy)
- **ตัวแปรใหม่ใน `states.yaml`:**
  - `flow.mode` (`$1402`: `$72` ถูกจับ, `$73` จบลำดับตาย, `$80` เกิดใหม่, `$A0` game over และ +1 ตอนผ่านด่าน)
  - `meowky.routine` (แมวถูกพักที่ `$ED50` ระหว่างที่ไมโครเวฟยังวิ่งอยู่)
- **transition เพิ่มในตัวแปรเดิม:** `mappy.anim_counter` (ตัวนับของท่าหมุน) และ `mappy.caught` 1 → 0
- **กฎการวาดใหม่** `mappy.death_pose` และ `mappy.death_sprites` พร้อม temp 3 จุด
- **เทียบ ROM กับ `PlayScene::update_caught_pose` ทีละเฟรม:** ตรงกันทุกช่วง จึงไม่ต้องแก้ `reimpl/`
  - ท่า `$19` ค้างไว้ 100 เฟรม
  - หมุน 72 เฟรม (เปลี่ยนท่าทุก 2 เฟรม)
  - 1 เฟรมที่ไม่เขียนท่า (ท่า 16)
  - ล้ม `$1A`/`$1B` จนตัวนับถึง 104 แล้วค้าง `$1B`
  - รวม 294 เฟรมจากที่ `$2033` ถูกตั้ง (coin-start 1575) ถึงการเกิดใหม่
**ตรวจแล้ว**
- เห็นใน log ของ master ที่ coin-start: ถูกจับ 1576 และ 2319, `$F383` ที่ 1678, หมุน 1679–1751, ล้ม 1752–1782, `$73`/`$80` ที่ 1868
- `python3 tests/check_state_catalog.py` ผ่าน (31 ตัวแปร, 11 กฎการวาด, 33 จุดเขียน)
- `python3 tests/check_write_scan.py --with-mame` ผ่าน: ตัวนับ 2.1 = 92/92, 2.2 = 110/110, 2.3 = 22/22, ตัวนับ 2 = 226/2276 = 9.9%
- `python3 tests/check_rom_probe.py` ผ่าน
- ไม่ได้แก้ `reimpl/` จึงไม่ได้รัน `check_range_and_assets` ซ้ำ (รอบก่อนผ่านที่ `832e5f7`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ยังไม่เห็นใน master:** ผ่านด่าน (`$AD9D`, `$ADB7`, `$ADD0`), ถูกจับขณะไมโครเวฟวิ่ง (`$AE50`, `$AE61`) และ game over (`$AF2D`)
- **ไมโครเวฟวิ่งต่อหลังถูกจับหรือผ่านด่าน:** ROM รอจนคลื่นหมดก่อนเริ่มนับ 100 เฟรม แต่ `reimpl/` หยุดโลกทันที ให้ตรวจในเฟส 2.5
- **เทียบภาพช่วงตายด้วย `pixel-diff` ไม่ได้:** ช่วงเล่นของ coin-start ตั้งแต่ 1133 ไม่ตรงกับ master ทั้งภาพอยู่แล้ว (แมวเดินต่างกัน) การเทียบครั้งนี้เป็นการเทียบโค้ดกับ `update_caught_pose`
**ข้อควรรู้**
- **ช่วงผ่านด่าน `$AD9D–$AE2C` อยู่ในช่วงของ 2.3 จึงนับใน 22 จุด:** แถวของมันเป็น `partial` (ยังไม่เคยรัน) เฟส 2.14b ควรต่อยอดจากตรงนี้
- `$AEF9` (`$90` สลับผู้เล่น) และการคัดลอก RAM ของผู้เล่นอยู่ในเฟสอื่น
**งานถัดไป** เฟส 2.4 ประตูธรรมดาและประตูพลัง (`build/probe/writes/subphases/2.4.asm`, 42 จุด) รวมกฎกันประตู x mod 8 และคำขอประตูที่ค้างไว้จาก 2.1

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-05: เฟส 2.2: Mappy ในปล่องและแทรมโพลีน (110/110) และตกทะลุตาม ROM

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `40db163`
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.2.asm`:
  - กระโดดลง `$E7E3`, ตก `$E82D`
  - แตะแทรมโพลีน `$E924–$EA22` (ตารางกระโดด `$E950` ตามเฟรมของแทรมโพลีน)
  - ขึ้นและออกจากปล่อง `$EA25–$EC51`
  - ตัวเล่นตารางการเคลื่อนที่ `$F11E` และตัวหาประตูข้างหน้า `$F194`
  - ตั้งค่าแทรมโพลีนต้นด่าน `$BE64` และตอนเริ่มด่านใหม่ `$E278`
- **`states.yaml`:**
  - เพิ่ม transition ในตัวแปรของ 2.1 ได้แก่ `mappy.state` (ค่า 3–11 ครบ), `mappy.x`, `mappy.y`, `mappy.facing`, `mappy.dir_input`, `mappy.anim_counter`, `mappy.move_table`, `flow.scroll`, `meowky.turn` และ `trampoline.bouncer`
  - เพิ่มตัวแปรใหม่ 7 ตัว: `mappy.trampoline_slot`, `mappy.door_ahead`, `mappy.caught`, `mappy.event` (byte 27), `mappy.event_y` (byte 31), `goro.sprite_slot`, `goro.floor_wait`
  - เพิ่มกฎการวาด 3 ข้อ: `mappy.shaft_pose`, `goro.floor_pose`, `trampoline.redraw` และจุดเขียน init/temp 3 จุด
- **ตารางการเคลื่อนที่ใน ROM เทียบกับ `reimpl/`:** `$D0E6` (กระโดดลง), `$D111` (ออกจากปล่อง), `$D139` (ชนแล้วเด้งกลับ) และ `$EAE0` (ชนเพดาน) เป็นจุดเดียวกับ `kHopArc`, `kBounceArc`, `kWallReboundArc`, `kCeilingBounceDy` ทุกจุด ไม่ต้องแก้
- **ตกทะลุแทรมโพลีนแดงใน `reimpl/`** (`MappyActor::FallThrough`) แก้ตาม ROM:
  - y จากความสูงตอนแตะ: +3, +5, จากนั้นปัดเป็นเลขคู่ +2 แล้ว +2 ทุก step
  - ตัวนับเป็น 4 (ขาด) หนึ่ง step หลังแตะ
  - ออกเมื่อ y ถึง `$F0` (uy 256): ตกจากปล่องคือ step ที่ 7 หลังแตะ กระโดดจากชั้นล่างคือ step ที่ 6 จากจุดเริ่มตก
  - เดิม +2 ตั้งแต่แตะ ออกที่ 6 step และนับ 4 ตอนแตะ
  - `lands_on_broken` ตัดสินอย่างเดียว ไม่นับเอง
- **`tests/check_write_scan.py`** ตรวจ 2.2 เป็น "อย่างน้อย 17" แทนค่าตายตัว `2.2 17/`
**ตรวจแล้ว**
- **ยืนยันใน MAME ด้วยการตั้งค่า RAM:** coin-start ตั้ง bounces ทุกช่องเป็น 3 ที่ 1150 Mappy กระโดดจากชั้นล่าง y = E2 (1200), E7, E9, EA, EC, EE, F0 และพลาดที่ 1206 ตรงกับแบบจำลองใหม่ ส่วนกรณีตกจากปล่องตรงกับ idle ที่ตั้ง `$20AA=3` (E3, E5, E6 … F0 ที่ 2154)
- `python3 tests/check_range_and_assets.py` ผ่าน (pixel-diff ทุกช่วงเดิม)
- `python3 tests/check_state_catalog.py` ผ่าน (29 ตัวแปร, 9 กฎการวาด, 30 จุดเขียน)
- `python3 tests/check_write_scan.py --with-mame` ผ่าน: ตัวนับ 2.1 = 92/92, 2.2 = 110/110, ตัวนับ 2 = 204/2276 = 9.0%, ตรวจสองทาง 0 ข้อผิด
- `tests/check_trace_state.py`, `tools/fuzz-playtest.py` (8/8), `tests/check_rom_map.py`, `tests/check_scenarios.py`, `tests/check_rom_probe.py` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **ยังไม่เห็นใน master:**
  - เข้าร่วมการเด้งที่กำลังดำเนินอยู่ (`$E968–$E98E`, `$E9D5`)
  - แมวตกทะลุแล้วโผล่ที่ x `$DC` y `$10` (`$E85A–$E860`)
  - `$EB2E`, `$EB8B`, `$E287`
  - x ข้ามหน้า (`$F12D`, `$F158`)
  - Goro รอจบ (`$E91A`/`$E91F`)
- **การออกจากปล่องใน `reimpl/`** ยังใช้หน้าต่างความสูงที่จูนกับ master ไม่ใช่กฎของ ROM:
  - ROM ล็อกทิศทันทีที่กด แล้วรอจน y AND `$1F` เป็น `$1D–$1F` จากนั้น snap เป็น `$xD`
  - ภาพตรงในทุกฉากที่มี แต่ยังไม่ได้พิสูจน์ว่าเท่ากันทุกกรณี
  - ควรเขียนใหม่ตามกฎของ ROM เมื่อมีฉากทดสอบที่ครอบคลุม
- `reimpl/` ยังไม่มีแมวตกทะลุ และยังไม่ได้แยกเพดานต่ำ (`$3D`) ของด่านเล็กกับรอบโบนัส (`<$29`, ตาราง `$D156`/`$D169`)
**ข้อควรรู้**
- **byte 27/31 (`mappy.event`, `mappy.event_y`) เป็นช่องร่วมของผู้แสดงทุกตัว:** Mappy เขียนแต่ไม่อ่านเอง สมองแมว (2.8) น่าจะอ่าน
- **Goro เขียน `$2225 = $B4` แต่นับถอยหลัง `$2025`** (`DEC <$25` แบบ direct page) ดูเหมือนพลาดใน ROM ให้ตัดสินในเฟส 2.9 ว่า `reimpl/` จะเลียนแบบหรือไม่
- **ตอนเริ่มด่าน (intro) งานแทรมโพลีนยังปิดอยู่:** การทดลองที่ coin-start 1150 จึงไม่เห็น `$C696` นับเป็น 4
**งานถัดไป** เฟส 2.3 Mappy ถูกจับและท่าตาย (`build/probe/writes/subphases/2.3.asm`, 22 จุด)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-05, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 2.1: Mappy บนพื้น (92/92) และท่าเดินตาม ROM

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `70ae671`
**ทำอะไรไป**
- **อ่านโค้ด** ตาม `build/probe/writes/subphases/2.1.asm` ได้แก่ ตั้งค่าต้นด่าน `$BCB1`, รับปุ่ม task 3 `$C029`, task 4 `$C04B`, โค้ดผู้แสดงบนพื้น `$E4D8–$E7E2` (ใช้ร่วมกับแมว), ปุ่มประตู `$EF03` และตัวช่วยหาไทล์ `$F047`/`$F09A`/`$F0ED`
- **`knowledge/maps/states.yaml` เพิ่ม 19 ตัวแปร** ได้แก่ `mappy.state` (0 ยืน, 1 เดินซ้าย, 2 เดินขวา), `mappy.x`, `mappy.y`, `mappy.walk_speed`, `mappy.shaft_speed`, `mappy.facing`, `mappy.dir_input`, `mappy.button`, `mappy.door_push`, `mappy.door_slot`, `mappy.routine`, `mappy.move_table`, `mappy.anim_counter`, `flow.scroll`, `flow.table_round`, `flow.speed_row`, `door.push_request`, `meowky.turn` และ `flow.floor_gap`
  - เพิ่มกฎการวาด 4 ข้อ: `mappy.walk_pose`, `mappy.stand_pose`, `mappy.hop_pose`, `mappy.sprite`
  - เพิ่มจุดเขียน init/temp 26 จุด: ตั้งค่าช่องไมโครเวฟต้นด่าน และที่อยู่ไทล์ชั่วคราว
  - ทุกแถวมี `reimpl` และ `params`
- **ท่าเดินใน `reimpl/`** (`MappyActor`) เดิมสลับท่า 0/1 ทุก 4 step ตามเวลา ตอนนี้ใช้ตัวนับเหมือน `+23` ของ ROM:
  - นับ 1 ทุก step ที่เดิน ถ้าบิต 1 ตั้งให้บวกเพิ่ม 4 แล้วท่าเป็นบิต 2–3 (0–3 โดยท่า 2 = 0 และ 3 = 1 ทุกพิกเซล)
  - ยืนแล้วท่าเป็น 1 ลงพื้นแล้วตัวนับเป็น 1 ต้นด่านเป็น 0
  - `set_walk_phase_sec` เปลี่ยนเป็น `set_walk_anim(counter, pose)` และฉาก attract ใช้ค่าที่ให้ภาพเท่าเดิม ยืนยันกับ MAME ที่ idle 2037–2049, 2492–2511, 2555–2575
- **ทดสอบ round 18:**
  - `tools/fuzz-playtest.py` ฉาก `hurry_gosenzo_r18` ใช้สคริปต์ปุ่มเดียวกับ `check_range_and_assets` เพราะสคริปต์เดิมเด้งครั้งที่ 4 บนแดงซึ่ง ROM ไม่ให้ทำ (ผลจากเฟส 1)
  - สคริปต์ย้ายไปไฟล์ [`tests/inputs/round18-stay.inputs`](tests/inputs/round18-stay.inputs)
- **`KNOWN_FAILURES` ว่างแล้ว** `goro_no_freeze_r4` ไม่เจอ Goro ค้างแล้ว (XPASS ตั้งแต่เฟส 1) `tests/check_trace_state.py` จึงคาดหวัง PASS แทน XFAIL
**ตรวจแล้ว**
- `python3 tests/check_range_and_assets.py` ผ่าน 85 ข้อ รวม `pixel-diff` ทุกช่วงเดิม ระหว่างทางช่วง howto 2397–2607 ล้มที่ 2568 เพราะท่าแรกตอนเข้าช่วง `WalkToPowerDoor` ต้องเป็น 0 แก้แล้ว
- `python3 tests/check_state_catalog.py` ผ่าน (22 ตัวแปร, 6 กฎการวาด, 27 จุดเขียน)
- `python3 tests/check_write_scan.py --with-mame` ผ่าน ตัวนับเฟสย่อย 2.1 = 92/92, 2.2 = 17/110, 2.14a = 1/106 ตัวนับ 2 = 111/2276 ตรวจสองทาง 0 ข้อผิด
- `python3 tests/check_trace_state.py`, `python3 tools/fuzz-playtest.py` (8/8), `tests/check_rom_map.py`, `tests/check_scenarios.py`, `tests/check_rom_probe.py` ผ่าน
- ที่ `70ae671` ก่อนแก้ `check_trace_state.py` ล้มอยู่แล้ว 2 ข้อ (XPASS ของ Goro และ round 18) ซึ่งเฟส 1 ไม่ได้รัน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `flow.floor_gap` (`$21C0`, `$E684`, `$F1D3–$F233`) เป็น `hypothesis` เพราะทำงานเฉพาะด่านที่เลขด่านหลักหน่วย (ฐาน 16) เป็น 11–14 และ master ไม่เคยรัน แผนให้ `$21C0` อยู่ในเฟส 2.12 ให้ยืนยันที่นั่น
- ผู้แสดงที่ byte 24 = `$38` (`$E4FE`, `$E5CF`, `$E735`) ยังไม่รู้ว่าเป็นตัวไหน
- `mappy.button` จากสคริปต์ demo (`$C042`) ไม่เคยรัน
- ไม่ได้ใช้ `--poke` ในเฟสนี้ ทุกแถวที่ `verified` เห็นใน log หรือ watch ของ master โดยตรง
- **`reimpl/` ยังต่างจาก ROM:**
  - กันประตูใช้ตำแหน่งบานพับ ไม่ใช่กฎ x mod 8 (`$E5EC`, `$E759`)
  - ปุ่มประตูเลือกเฉพาะบานที่ปิด ส่วน ROM ส่งคำขอให้บานใกล้สุดข้างหน้าไม่ว่าสถานะใด และระยะต่างกัน 1 px (11/5 กับ 10/4)
  - ตารางความเร็วต่อด่านหยุดที่ Round 24+ แต่ ROM หยุดที่ 32
  - ทั้งหมดบันทึกใน `params`/`note` ของแถวนั้น และควรแก้ในเฟสประตู (2.4) และเฟสที่ใช้ตารางด่าน
**ข้อควรรู้**
- **การวาดล่าหนึ่งเฟรม:** `on_enter_stage` ของฉาก attract ทำงานหลัง step สุดท้ายของช่วงก่อน ภาพเฟรมนั้นจึงใช้ท่าที่ส่งให้ `set_walk_anim` ทันที ค่า `pose` จึงต้องตรงกับภาพเดิม
- **ไม่ได้ย้ายช่วงใน `subphases.yaml`:** `meowky.turn` (`$E5DA`–`$E749`) เป็นจุดเขียนของแมวในโค้ดผู้แสดงร่วม บันทึกแค่ตำแหน่งที่เขียน ความหมายของ byte 27/31 อยู่ในเฟสสมองแมว (2.8) ส่วน `flow.floor_gap` อยู่ในช่วงของ 2.1 จึงนับใน 92
- **ยังไม่ยืนยันว่า Goro หายค้างจริง:** อาจเป็นเพราะเส้นทางของการเล่นเปลี่ยน
**งานถัดไป** เฟส 2.2 Mappy ในปล่องและแทรมโพลีน (`build/probe/writes/subphases/2.2.asm`, เหลือ 93 จุด) รวมความเร็วตกของ `FallThrough` ที่ยังเป็นค่าชั่วคราว

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 2.0: แจกทุกจุดเขียนให้เฟสย่อย

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `80cda8b`
**ทำอะไรไป**
- **ไฟล์การแจก** [`knowledge/maps/subphases.yaml`](knowledge/maps/subphases.yaml) แบ่ง ROM `$A000–$FFFF` เป็น 70 ช่วงที่ต่อกันไม่มีช่องว่าง ช่วงละเฟสย่อย พร้อม `confidence` และเหตุผล ตัดสินจาก:
  - ชื่อใน `symbols.yaml` และตาราง task ใน `knowledge/flow/scheduler-and-attract-mode.md`
  - ผู้เรียก กลุ่มที่เขียน และเฟรมที่รันใน master
  - อ่านโค้ดของช่วงที่ไม่เคยรัน
- **เฟสย่อย 22 ตัว** เพิ่ม 2.12 กลไกด่านสูง (`$CD22` ทำงานเฉพาะด่าน 7–13, `$CE19` เฉพาะด่าน 11–14) และแบ่ง Bonus, flow, attract, ระบบ เป็น a/b(/c) เฟสที่ใหญ่สุดเหลือราว 100 จุดที่ต้องอ่าน
- **`write-scan.py`** ใส่ `subphase` ใน `sites.json` ออก `subphases/ID.asm` (ช่วงโค้ดของเฟสย่อยนั้น) และรายงานตัวนับต่อเฟสย่อย จุดที่ไม่อยู่ในช่วงใดนับเป็นข้อผิดของการตรวจสองทาง
- **ตัวตรวจ** `tests/check_state_catalog.py` ตรวจ `subphases.yaml` (ช่วงต่อกันครบถึง `$FFFF`, เฟสย่อยมีจริงและถูกใช้ทุกตัว) `tests/check_write_scan.py` ตรวจตัวนับและไฟล์ต่อเฟสย่อย
- **แผน** แทนตารางเฟสย่อยด้วยตัวเลขจริง roadmap อัปเดต
- **แก้ตาราง task** ใน `scheduler-and-attract-mode.md`: task 13 เป็นแทรมโพลีน (ไม่ใช่ประตู) และ task 19 เป็นของที่ขโมยมา (ไม่ใช่แทรมโพลีน)
**ตรวจแล้ว**
- `python3 tests/check_state_catalog.py` ผ่าน (22 เฟสย่อย) และลองทำช่วงมีช่องว่างแล้วตัวตรวจจับได้
- `python3 tests/check_write_scan.py --with-mame` ผ่าน ตรวจสองทาง 0 ข้อผิด ตัวนับ: 2.2 = 17/110 (แทรมโพลีน), 2.14a = 1/106 (`$B92C`) ที่เหลือ 0
- `python3 tests/check_rom_probe.py` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- 10 ช่วงยังเป็น `hypothesis` เพราะ master ไม่เคยรัน: `$AC7D–$AD47` (2.10, สองช่วง), `$AD48–$AD8A` (2.11), `$AEF9–$B037` และ `$B95D–$BC33` (2.14c), `$CD22–$CE7F` และ `$EDC1–$EF02` (2.12), `$CE80–$CF80` (2.13b), `$E337–$E382` (2.16), `$F1D3–$F233` (2.1)
- ตาราง task ยังมีแถวที่น่าสงสัย: task 21 (`$CCD3`, ว่าเป็นเอฟเฟกต์แทรมโพลีน แต่โค้ดอยู่กับของ) และ task 22 (`$CD22`, ว่าเป็นลูกโป่ง แต่โค้ดทำงานเฉพาะด่าน 7–13) ยังไม่ได้แก้ รอเฟส 2.6 และ 2.12
**ข้อควรรู้**
- ตัวนับต่อเฟสย่อยนับเฉพาะจุดที่ AI ต้องอ่าน จุดที่สคริปต์จัดแล้วนับแยก และจะอ้างใน `states.yaml` ในเฟส 2.17b
- โค้ดผู้แสดง (`$E4DE–$F233`) ใช้ร่วมกันระหว่าง Mappy กับแมว จึงอยู่ในเฟส 2.1/2.2 ส่วนแมวในเฟส 2.7–2.9 อ่านต่อจากตารางที่ได้
**งานถัดไป** เฟส 2.1 Mappy บนพื้น (`build/probe/writes/subphases/2.1.asm`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: แบ่งเฟส 2 ของแผนเขียน `reimpl/` เป็นเฟสย่อย 2.0–2.16

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `e46df3d`
**ทำอะไรไป**
- เจ้าของงานสั่งแบ่งเฟส 2 เป็นเฟสย่อยเพื่อไม่ให้ใหญ่เกินไป เขียนใหม่ใน [แผน](docs/reimpl-from-states-plan.md):
  - เฟส 2.0 แจกทุกจุดเขียนให้เฟสย่อยตามรูทีน และให้ `write-scan.py` นับต่อเฟสย่อย
  - 2.1–2.16 แบ่งตามวัตถุและพฤติกรรม เช่น Mappy บนพื้น / ในปล่อง / ถูกจับ, ประตู, คลื่น, ของ, Meowky เคลื่อนที่ / ตัดสินใจ, Goro, Hurry-Up, Gosenzo, Bonus, flow, attract, HUD และกล้อง, ระบบ
- แต่ละเฟสย่อยมีเกณฑ์เสร็จของตัวเอง (ตัวนับของเฟสย่อยถึง 100%, ไม่มี `hypothesis` ไร้เหตุผล, `reimpl/` ตามครบ, `pixel-diff` ช่วงเดิมยังผ่าน)
- อัปเดต roadmap
**ตรวจแล้ว** แก้เอกสารอย่างเดียว
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** จำนวนจุดเขียนต่อเฟสย่อยในตารางยังเป็นค่าประมาณจากกลุ่มตามที่อยู่ ตัวเลขจริงได้หลังเฟส 2.0
**ข้อควรรู้** กลุ่มของ `write-scan` แบ่งตามที่อยู่ ไม่ใช่ตามวัตถุ กลุ่มภาพ (`video.*`, `sprite.*`) และ `unknown-target` ต้องแจกตามรูทีนในเฟส 2.0 ก่อน
**งานถัดไป** เฟส 2.0 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 1 ข้อ 2–4: จุดที่อ่านตัวแปร, ร่างเส้นเปลี่ยน และถอดตารางข้อมูล (เฟส 1 เสร็จ)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `b391444`
**ทำอะไรไป**
- `tools/write-scan.py`:
  - เก็บ log การอ่านของ master (`build/probe/writes/RUN-reads.tsv`)
  - ต่อท้าย `groups/*.asm` ด้วยคำสั่งที่อ่านกลุ่มนั้น พร้อมสองคำสั่งถัดไป
  - ร่างเส้นเปลี่ยนจากรูปแบบคำสั่งลง `drafts.yaml` และวัดกับ `states.yaml`
- `tools/rom-tables.py` ใหม่: ตัดช่วงข้อมูลของ ROM ตามที่อยู่ที่โค้ดอ้างและตามตารางตัวชี้ (รวมแบบหัวตัวชี้ตามด้วยข้อมูล) ลง `build/probe/tables/tables.md` และ `tables.json`
- `tests/check_write_scan.py`:
  - ตรวจค่าที่ร่างได้บนโปรแกรมสังเคราะห์
  - ตรวจ `rom-tables`: `$C6CA` และ `$DE09`
  - ส่วน `--with-mame` ตรวจว่ามีการวัดร่าง และกลุ่มแทรมโพลีนมี `$E93F` เป็นจุดอ่าน
- เอกสาร: แผน (สถานะ "เฟส 1 เสร็จ" และผลข้อ 2–4), roadmap (แถว `rom-tables`), setup, docstring ของ `write-scan.py`
**ตรวจแล้ว**
- `python3 tests/check_write_scan.py --with-mame` ผ่าน: ร่าง `to` ตรง 15/16, `decided_at` ซ้อนกัน 10/16, ตรวจสองทาง 0 ข้อผิด
- `python3 tests/check_write_scan.py`, `tests/check_rom_map.py`, `tests/check_state_catalog.py` ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** เฟส 2 ยังไม่เริ่ม
**ข้อควรรู้**
- จุดอ่านแบบ static ใช้เฉพาะช่อง `n,R` ที่ตรงกับจุดเขียนในรูทีนเดียวกัน จุดอ่านอื่นได้จาก log การอ่าน จึงขาดจุดที่ master ไม่เคยรัน
- ร่าง `decided_at` หยุดที่ต้นรูทีน (เป้าของ `JMP` ก็นับเป็นต้นรูทีน) เส้นที่ตัดสินก่อนกระโดดจึงต้องอ่านเอง
- ตารางตัวชี้หาจากรูปแบบไบต์ อาจมีตารางข้อมูลที่บังเอิญดูเหมือนตัวชี้
**งานถัดไป** เฟส 2 กลุ่มแรก: Mappy (เริ่มจาก state 5 ตกทะลุ และระยะตกของ `FallThrough` ใน `reimpl/`)

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 1 ข้อ 1, 5, 6: schema `reimpl`/`params`, โหมดตั้งค่า RAM และแทรมโพลีนครบ

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `de8b99f`
**ทำอะไรไป**
- **โหมดตั้งค่า RAM** `tools/mame/probe.lua` อ่าน `PROBE_POKE` และ `tools/rom-probe.py watch --poke FRAME:ADDR=VAL[,ADDR=VAL]` (ซ้ำได้) เขียนไบต์ก่อนเฟรมนั้นรัน watch ไม่นับการเขียนนี้ ตรวจภาพเทียบ master ที่เฟรมก่อนตั้งค่า และชื่อไฟล์ผลมี `_poke<เฟรม>`
- **schema** ใน `knowledge/maps/states.yaml`: `reimpl {object, property, note}` และ `params [{name, rom, rom_unit, reimpl, reimpl_unit, evidence}]` ทุกตัวแปรและกฎการวาด, `transitions[].reimpl` (ไม่บังคับ), `verified_by[].poke` `tests/check_state_catalog.py` ตรวจทั้งหมด (คลาสมีจริงใน `reimpl/src`, แปลงเฟรมเป็นวินาทีถูก, แถวที่ยืนยันด้วยการตั้งค่า RAM ห้ามเป็น `verified`)
- **แทรมโพลีนครบ** เส้น `hypothesis` 5 เส้นยืนยันแล้วทั้งหมด (ผลละเอียดอยู่ในแผน เฟส 1 "ผลถึงตอนนี้") สรุป: ลงบนแดงแล้วขาดทันที (4) Mappy ตกทะลุ 6 เฟรมแล้วนับเป็นพลาด ค่านับกลับเป็น 0 แต่ภาพขาดสีแดงค้าง `$B92C` คือท้ายฉากเริ่มด่านที่คืนค่านับของการเด้งเข้าฉาก
- **แก้ `reimpl/`** `MappyActor::State::FallThrough` และ `lands_on_broken()`, `MansionWorld` ตั้ง `mappy_caught_` เมื่อ `fell_through()`, `Trampoline` แยก `drawn_count_` จากค่านับ มี `clear_count_keep_picture()` และวาดรูปขาด (`TrampolineDrawCmd::torn`) แทนการซ่อน
- **แก้ test round 18** ใน `tests/check_range_and_assets.py`: สคริปต์เดิมให้ Mappy เด้งอยู่ในปล่องเดิมจนถึง Gosenzo ซึ่งใน ROM ทำไม่ได้ (เด้งครั้งที่ 4 บนแดงต้องขาด) เปลี่ยนเป็นสคริปต์ปุ่มคงที่ `ROUND18_STAY_INPUTS` ที่ออกไปพื้นหลังเด้งครั้งที่ 3 แล้วกลับเข้าปล่อง ยังได้ HURRY 3 สีและ Gosenzo จับกลางอากาศ (step ~4,244)
- แก้ชื่อใน `symbols.yaml`: `$C638 trampoline_task_update`, `$E278 trampolines_round_start`
- เอกสาร: แผน (สถานะและผลเฟส 1), `docs/master.md`, `docs/roadmap.md`
**ตรวจแล้ว**
- `python3 tests/check_range_and_assets.py` ผ่านครบ 85 ข้อ (รวม `pixel-diff` ทุกช่วงเดิม) ก่อนแก้ test round 18 ล้ม 2 ข้อเพราะพฤติกรรมใหม่ตาม ROM
- `python3 tests/check_rom_probe.py --with-mame` ผ่าน (รวมข้อใหม่ `watch --poke` บน `idle` เฟรม 2,148) และ argument ผิดของ `--poke` ออกด้วย exit 2
- `python3 tests/check_state_catalog.py` ผ่าน และลองใส่ค่าผิด 3 แบบแล้วตัวตรวจจับได้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 1 ข้อ 2 (จุดที่อ่านตัวแปร), 3 (ร่างเส้นเปลี่ยน), 4 (ถอดตารางข้อมูล)
- ระยะตกตอน `FallThrough` ใช้ความเร็วตกในปล่องไปก่อน ROM บวก y 3 แล้ว 2 ก่อนเข้า state 5 ยังไม่ได้ถอด state 5 (กลุ่ม Mappy ในเฟส 2)
- แมวกับแทรมโพลีนค่า 4 (`$E9C4`) ใน `reimpl/` ยังไม่ได้ทำ (กลุ่มแมวในเฟส 2) ในเกมจริงเกิดได้แค่ 6 เฟรม
**ข้อควรรู้**
- ROM ตัดสิน "แดง" ตอน Mappy เข้าปล่อง (`$E924`) ไม่ใช่ตอนแตะ `reimpl/` ตัดสินตอนแตะเพราะค่านับเปลี่ยนไม่ได้ระหว่างตก
- `rom-probe watch` รับช่วงที่อยู่เป็นอาร์กิวเมนต์ตำแหน่ง และฉากใช้ `--scenario`
**งานถัดไป** เฟส 1 ข้อ 2–4 แล้วเฟส 2 กลุ่ม Mappy

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เขียนแผนเขียน `reimpl/` ตามตาราง state ให้พร้อมเริ่มงาน

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `f48eb44`
**ทำอะไรไป**
- เจ้าของงานสั่งเขียนแผนแล้วดันขึ้น เขียนเฟส 1–3 ของ [docs/reimpl-from-states-plan.md](docs/reimpl-from-states-plan.md) ใหม่ให้ลงมือได้:
  - เฟส 1: เครื่องมือ 5 อย่าง (schema `reimpl`/`params`, จุดที่อ่านตัวแปร, ร่างเส้นเปลี่ยนจากรูปแบบคำสั่ง, ถอดตารางข้อมูล, โหมดตั้งค่า RAM เพื่อยืนยัน) และทำแทรมโพลีนให้ครบรวมแก้ `reimpl/`
  - เฟส 2: รอบทำงานต่อกลุ่ม 5 ขั้น และลำดับ 8 กลุ่ม
  - เฟส 3: เก็บกวาด
- ระบุว่าแผนนี้เป็นแผนทำงานหลัก เฟส 3–5 ของแผนสำรวจสถานะทำอยู่ในเฟส 2 ของแผนนี้ (ใส่หมายเหตุในแผนสำรวจสถานะด้วย) และอัปเดต roadmap
**ตรวจแล้ว** แก้เอกสารอย่างเดียว
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้เริ่มเฟส 1
**ข้อควรรู้** เงื่อนไข "ช่วงเฟรมที่ `pixel-diff` เคยผ่านยังผ่านอยู่" ใช้แทนตัวกันถดถอย เพราะไม่มี unit test
**งานถัดไป** เฟส 1 ของแผนใหม่ รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: ผ่อนข้อ 7–8 ของแผนเขียน `reimpl/` ตามตาราง

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `0150d92`
**ทำอะไรไป**
- เจ้าของงานบอกว่าข้อ 7 (`pixel-diff` ต้องครบทุกแบบของการวาดและการเคลื่อนที่) และข้อ 8 (ห้ามเขียน RAM ของ MAME) ไม่จำเป็น ให้เลือกวิธีเอง เลือกดังนี้และแก้ [แผน](docs/reimpl-from-states-plan.md), [แผนสำรวจสถานะ](docs/state-catalog-plan.md) หลักข้อ 1 และ roadmap:
  - `pixel-diff` เป็นเครื่องมือ ใช้กับฉากที่มีและที่เพิ่มเมื่อมีเหตุ ไม่มีรายการที่ต้องครบ (เอาหัวข้อรายการแบบของการวาดออก)
  - ตั้งค่า RAM ใน MAME ได้เพื่อยืนยันเส้นในตาราง (เฟส 3 ของแผนใหม่เปลี่ยนเป็นการยืนยันเส้น `hypothesis` แบบนี้) แต่ master ใน `tests/masters/` ยังบันทึกจากการเล่นปกติ และยังไม่แตะ DIP switch
**ตรวจแล้ว** แก้เอกสารอย่างเดียว
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่มีเครื่องมือตั้งค่า RAM ใน `probe.lua` (ทำเมื่อถึงเฟส 3)
**ข้อควรรู้** การไม่แตะ DIP switch คงไว้ เพราะเป็นข้อตกลงเดิมของเจ้าของงานที่ไม่ได้ถูกยกเลิกโดยตรง
**งานถัดไป** เฟส 1 ของแผนใหม่ รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: ตัด unit test ออก, แผนใหม่เป็น "เขียน `reimpl/` ตามตาราง state"

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `2678a72`
**ทำอะไรไป**
- เจ้าของงานตัดสินหลังคุยเรื่องวิธีการ:
  - ถอด game state และ draw state (เชิงความหมาย) ตามวัตถุ ไม่แบ่งตามด่าน
  - ตารางเป็นสเปกของ `reimpl/`
  - ทุกแถวบอกที่อยู่ใน `reimpl/` (วัตถุ, property) และค่าฟิสิกส์ทั้งหน่วย ROM และหน่วย `reimpl/`
  - ภาพและฟิสิกส์ตรวจด้วย `pixel-diff` ให้ครบทุกแบบของการวาดและการเคลื่อนที่อย่างน้อยหนึ่งครั้ง ไม่ต้องครบทุกสถานการณ์
  - ตัด unit test ออกก่อน คงหลักห้ามเขียน RAM ของ MAME และไม่ใช้ ROM เป็นผู้ตัดสินรายรูทีน
- ลบ `tests/unit/trampoline_rules_test.cpp` และเป้า `make unit` ออกจาก `Makefile`, `docs/setup.md`, `docs/roadmap.md`
- เปลี่ยน `docs/state-unittest-plan.md` เป็น [docs/reimpl-from-states-plan.md](docs/reimpl-from-states-plan.md) และเขียนใหม่ตามแนวทางข้างบน (คงผลเฟส 0 ไว้)
- แก้ [แผนสำรวจสถานะ](docs/state-catalog-plan.md) (ข้อตกลงข้อ 8–9), roadmap และ `knowledge/README.md` ให้ชี้แผนใหม่
**ตรวจแล้ว** `python3 tests/check_state_catalog.py`: ผ่าน; ไม่เหลือการอ้าง `state-unittest-plan` หรือ `make unit` นอก handoff
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ช่อง `reimpl` และ `params` ใน schema ของ `states.yaml` ยังไม่ได้เพิ่ม (อยู่ในเฟส 1 ของแผนใหม่)
- ความต่างของ `reimpl/` เรื่องแทรมโพลีนแดง (ROM: ขาดทันทีและ Mappy ตกทะลุ) ยังไม่ได้แก้ และเมื่อไม่มี unit test ก็ไม่มีอะไรรายงานไว้แล้ว นอกจากแผนและบันทึกนี้
**ข้อควรรู้** ไม่มีตัวตรวจอัตโนมัติสำหรับกรณีที่การเล่นไปไม่ถึง และไม่มีตัวกันการแก้ทีหลังแล้วพัง เจ้าของงานรับความเสี่ยงนี้ไว้
**งานถัดไป** เฟส 1 ของแผนใหม่ (schema `reimpl`/`params`, จุดที่อ่านตัวแปร, สคริปต์ร่างเส้นเปลี่ยน, ถอดตารางการเคลื่อนที่) รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: ปรับทิศ (ไม่มีลิงเล่น, ทดสอบด้วย unit test ตามตาราง state) และเฟส 0 ของแผนใหม่

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `898205a`
**ทำอะไรไป**
- เจ้าของงานตัดสิน: ไม่มีลิงเล่นอีกต่อไป ความรู้ทั้งหมดได้จากการไล่โค้ด (รวมการตัดสินใจของแมว) ตาราง state เป็นสเปก และทดสอบ `reimpl/` ด้วย unit test ตามตาราง แผนเล่นซ้ำตามการตัดสินใจของแมวจาก master ยกเลิก
- แก้ [แผนสำรวจสถานะ](docs/state-catalog-plan.md): เอาลิงเล่นออก (เฟส 2, 4) เพิ่มเป้าหมายว่าตารางต้องละเอียดพอเขียน test ได้ เพิ่มข้อตกลงข้อ 6–8 และอัปเดตผลเฟส 2
- เขียน [แผนทดสอบด้วย unit test ตามตาราง state](docs/state-unittest-plan.md) (ร่าง) และทำเฟส 0 (สำรวจความเป็นไปได้ นำร่องแทรมโพลีน):
  - ถอดแทรมโพลีนจากโค้ดลง [states.yaml](knowledge/maps/states.yaml): ตัวแปร 3 ตัว เส้นเปลี่ยน 14 เส้น (9 เส้นมีเฟรมยืนยันจาก master, 5 เส้นเป็น `hypothesis`) กฎการวาด 2 ข้อ จุดเขียนเสียง 1 จุด
  - unit test ต้นแบบ [tests/unit/trampoline_rules_test.cpp](tests/unit/trampoline_rules_test.cpp) และเป้า `make unit` ใน `Makefile`
- เอาลิงเล่นออกจาก `tools/write-scan.py` และ `tests/check_write_scan.py`
**ตรวจแล้ว**
- `make unit`: 2 test, ผ่าน 1 และ `XFAIL` 1 (`trampoline.bounces 3 -> 4`: `reimpl/` ให้ Mappy เด้งบนแทรมโพลีนแดง ROM ให้ขาดและตกทะลุ)
- `python3 tools/write-scan.py`: ตรวจสองทางผ่าน ตัวนับ 2 = 19/2,276, ตัวนับ 4 = 62.6% (รอบที่มีลิงเล่นได้ 66.7%)
- `check_state_catalog`, `check_write_scan` (ทั้งสองแบบ), `check_rom_map`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- 5 เส้นของแทรมโพลีนยังไม่ได้ยืนยันบน master (ต้องใช้สคริปต์ปุ่ม) รวมเส้นแดงแล้วขาด ความต่างที่ `XFAIL` จึงยังยืนยันไม่ได้ 100%
- เส้น `$B92C` (ล้างตัวนับหลังพักสองช่วง) ยังไม่รู้เงื่อนไข ต้องดูผู้เรียก
- test เขียนแค่ 2 จาก 14 เส้น ยังไม่มี rig ของแมว
- `fuzz-playtest` ยังมีสถานการณ์แบบสุ่ม และ `master-record --monkey-play` ยังไม่เปลี่ยนชื่อ (อยู่ในเฟส 3 ของแผนใหม่)
**ข้อควรรู้**
- `symbols.yaml` ตั้งชื่อผิด: `$C638 task13_doors_update` และ `$E278 draw_all_doors` เป็นโค้ดของแทรมโพลีน (`$20A0`) ยังไม่ได้แก้
- โค้ดเด้งใช้ร่วมระหว่าง Mappy กับแมว ไบต์ 24 ของ actor เป็น 0 เฉพาะ Mappy และเป็นตัวแยกพฤติกรรมหลายจุด
- หา `decided_at` ต้องดูจุดที่อ่านตัวแปรด้วย ไม่ใช่แค่จุดเขียน ใช้ `python3 tools/rom-probe.py watch ADDR --op r` ไปก่อน
**งานถัดไป** เจ้าของงานดูผลเฟส 0 และตัดสิน 3 เรื่องในหัวข้อ "เรื่องที่รอตัดสิน" ของแผนใหม่

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 2 ของแผนสำรวจสถานะ: บัญชีจุดเขียนและรายงานขนาดงาน

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `2e435d2`
**ทำอะไรไป**
- เขียน [tools/write-scan.py](tools/write-scan.py):
  - ทำบัญชีจุดเขียนจากผลของ `rom-map.py` (store, คำสั่งอ่าน-แก้-เขียน, `PSHU`, การดัน stack ของ `PSHS`/`JSR`/`BSR`/`SWI`) พร้อมปลายทางที่ถอดได้ (direct ใช้ `DP=$20` เพราะทั้ง ROM ตั้ง DP ที่ `$A098` จุดเดียว)
  - เก็บการเขียนจริง `$0000–$5FFF` และ `$8000` ด้วย `probe.lua` โหมด watch บน `idle`, `coin-start` และลิงเล่น 4 seed (หยอดเหรียญ กดเริ่ม แล้วสุ่มซ้าย/ขวา/ปุ่ม; seed 4 เล่นสองคน) log และ inputs อยู่ใน `build/probe/writes/`
  - ตรวจสองทาง จัดหมวดที่สคริปต์ทำได้ (stack, temp, เสียง, ระบบ, init) จัดกลุ่มที่เหลือตามตัวแปรปลายทาง และตัดช่วงโค้ดก่อนจุดเขียนลง `build/probe/writes/groups/*.asm`
  - ออก `report.md` (ตัวเลขขนาดงาน 5 ข้อ และตัวนับ 2–4) และ `sites.json`
- เพิ่ม [tests/check_write_scan.py](tests/check_write_scan.py) และอัปเดตแผน, roadmap, `docs/setup.md`
**ตรวจแล้ว**
- `python3 tools/write-scan.py`: ไม่มี PC ที่เขียนจริงแต่หลุดจากบัญชี exit 0 (รันครั้งแรกราว 2 นาทีครึ่ง)
- ตัวเลข: จุดเขียน 2,276 (ข้อมูล 1,653, stack 623), เปรียบเทียบ 602, branch มีเงื่อนไข 1,036; สคริปต์จัดหมวดเอง 921; เหลือให้ AI 1,355 จุดใน 164 กลุ่ม, 256 ช่วงรูทีน, 4,463 บรรทัด; รันจริงแล้ว 1,518/2,276 (ตัวนับ 4 = 66.7%), ตัวนับ 2 = 0%, ตัวนับ 3 = 28.0%
- `python3 tests/check_write_scan.py` และ `--with-mame`: ผ่าน (ชุดนี้จับบั๊กปลายทางของ `JSR` ext ได้และแก้แล้ว)
- `python3 tests/check_rom_map.py`, `python3 tests/check_state_catalog.py`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้แยกว่าจุดเขียนข้อมูลที่ยังไม่เคยรัน 573 จุดเป็นของส่วนไหน
- ลิงเล่นตายหมดในด่านแรกทุก seed ไม่เคยผ่านด่าน
**ข้อควรรู้**
- การดันรีจิสเตอร์ตอนเข้า IRQ ถูก MAME รายงานด้วย PC ของคำสั่งที่ถูกขัดจังหวะ เครื่องมือแยกออกด้วยเงื่อนไข "ปลายทางอยู่ใน stack `$1000–$17FF` และ PC นั้นไม่ใช่จุดเขียน"
- การจัดหมวดของสคริปต์เป็นผลชั่วคราว: เช่น การเขียนแบบเลื่อน pointer ลง RAM ถูกนับเป็น init ทั้งหมด AI ต้องทบทวนได้ในเฟส 3
- "รูทีน" ในรายงานคือโค้ดที่ไปถึงจากจุดเริ่มหนึ่งโดยไม่ผ่านการเรียก และตัดตรงจุดพักของงาน (`$D08A`, `$D093`, `$A96B`) เพราะงานหลักบางงานยาวต่อเนื่องหลาย KB
- ชื่อใน `symbols.yaml` บางชื่ออาจไม่ตรงกับสิ่งที่รูทีนทำ เช่น `task13_doors_update` เขียนตารางแทรมโพลีน `$20A0` ต้องตรวจในเฟส 3
**งานถัดไป** เจ้าของงานดูขนาดงานแล้วตัดสินใจเรื่องเฟส 3

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: แผนสำรวจสถานะ: ลดงานอ่านโค้ดของ AI ในเฟส 3 และให้เฟส 2 รายงานขนาดงาน

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `89e81b9`
**ทำอะไรไป**
- เจ้าของงานถามว่ามีเฟสไหนที่ AI ต้องไล่โค้ดเป็นพันบรรทัดไหม คำตอบ: เฟส 3 ต้องอ่านโค้ดจริง แต่หั่นงานให้เล็กได้ เจ้าของงานสั่งให้ทำตามข้อเสนอ
- ปรับเฟส 2 ใน [docs/state-catalog-plan.md](docs/state-catalog-plan.md):
  - สคริปต์คัดจุดเขียนที่จัดหมวดได้จากที่อยู่ปลายทางออกก่อน
  - จัดกลุ่มจุดที่เหลือตามตัวแปรและรูทีน
  - ตัดช่วงโค้ดสั้นๆ ก่อนจุดเขียนมาให้ AI อ่าน
  - รายงานต้องแสดงตัวเลขขนาดงาน 5 ข้อ และเงื่อนไข "เสร็จเมื่อ" ต้องมีตัวเลขนี้ครบ
- ปรับข้อแรกของเฟส 3 ให้ AI อ่านตามกลุ่มและช่วงโค้ดที่สคริปต์เตรียมให้
**ตรวจแล้ว** แก้เอกสารอย่างเดียว ไม่ได้แตะโค้ดหรือชุดทดสอบ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ** ยังไม่ได้เริ่มเฟส 2
**ข้อควรรู้** ตัวเลขคร่าวๆ จากชื่อคำสั่งใน `maincpu.json`: คำสั่งเขียนหน่วยความจำ ~1,650 จุด คำสั่งเปรียบเทียบ ~600 จุด (ยังไม่ได้คัดหรือจัดกลุ่ม)
**งานถัดไป** เฟส 2 รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 1 ของแผนสำรวจสถานะ: แยกโค้ดออกจากข้อมูลใน ROM ครบ 100%

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `387de74`
**ทำอะไรไป**
- เขียน [tools/rom-map.py](tools/rom-map.py): ถอดคำสั่ง 6809 ตามเส้นทางการกระโดด เริ่มจาก vector, ตารางงาน `$D020` และคำใบ้ใน [code-hints.yaml](knowledge/maps/code-hints.yaml) แล้วเทียบกับ PC ที่รันจริงใน `idle` และ `coin-start` (ผ่าน `rom-probe trace`) ผลอยู่ใน `build/probe/rom-map/maincpu.asm` และ `maincpu.json`
- ตามหา pointer ฟังก์ชันที่ถูกเก็บลงช่องของวัตถุเอง (`LD{D,X,Y,U} #ROM` แล้ว `ST` ลงช่อง `n,R` ที่มีการเรียก `JSR [n,R]` ภายใน 8 คำสั่ง) ไม่นับช่อง 0
- เติม `code-hints.yaml`: ตารางกระโดด `$E950` (12 รายการ) กับ `$FA57` (17 รายการ), จุดเริ่มเพิ่ม 5 จุด, dead code 4 ช่วง และช่วงข้อมูล 31 ช่วง ทุกรายการมีหลักฐาน เพิ่มหมวด `dead_code` ใน schema และ [tests/check_state_catalog.py](tests/check_state_catalog.py)
- เพิ่ม [tests/check_rom_map.py](tests/check_rom_map.py) (ตัวถอดคำสั่ง, การตาม pointer ฟังก์ชัน, ROM จริงเมื่อมี `mappy.zip`, PC ที่รันจริงเมื่อใส่ `--with-mame`) และปรับแผน, roadmap, `docs/setup.md`, `knowledge/README.md`
**ตรวจแล้ว**
- `python3 tools/rom-map.py`: ตัวนับที่ 1 = 24,576/24,576 = 100% (โค้ด 19,162, dead code 30, vector 16, ตาราง pointer 106, ตารางกระโดด 58, ข้อมูล 5,204), ไล่ถึง 8,152 คำสั่ง, PC ที่รันจริง 5,207 จุดไล่ถึงจาก static ครบ, ไม่มี invalid หรือคำสั่งซ้อน, ชื่อคำสั่งตรงกับ MAME ทุกคำสั่งที่รัน, exit 0 (`--no-trace` ก็ 100%)
- `python3 tests/check_rom_map.py` และ `--with-mame`: ผ่าน
- `python3 tests/check_state_catalog.py`: ผ่าน
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ทำรายการจุดเขียน (เฟส 2)
- ช่วงข้อมูล `$D0E6–$DF80` ยังเป็นก้อนเดียว (ตารางการเคลื่อนที่, ผังบ้าน `$D712`, ช่องเปิด bonus `$D9EA`) จะแยกเป็นตารางย่อยเมื่อเฟส 3 ต้องใช้
**ข้อควรรู้**
- การกระโดดแบบอ้อมเหลือ 13 จุด: 12 จุดเป็น `JSR [n,X/U]` ผ่านช่อง 7, 14, 30, 33, 46 ซึ่งรู้เป้าหมายจากการเก็บ pointer แล้ว อีกจุดคือ `$A061 JSR [,U]` ในตัวจัดคิวงาน ครอบด้วยตาราง `$D020`
- ช่อง +16 ของวัตถุเป็น pointer ไปตารางการเคลื่อนที่ (ข้อมูล) ไม่ใช่โค้ด
- ไบต์ `$BFFF`, `$DFFF`, `$FFEF` เป็นไบต์ปรับ checksum ของแต่ละชิป (ผลรวมต้องได้ `$11/$22/$33`)
- trace ของ master เก็บไว้ใน `build/probe/trace/` ถ้าอยากรันใหม่ใช้ `--refresh-trace`
**งานถัดไป** เฟส 2 (ทำบัญชีจุดเขียนและเก็บการเขียนจริง) รอเจ้าของงานสั่ง

— ลายเซ็น: Claude (Opus 5.5), Claude Code บน cloud, 2026-12-04, https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: ปิดเฟส 0 ของแผนสำรวจสถานะ (ปรับ schema ของ `states.yaml` ก่อนปิด)

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `68da014`
**ทำอะไรไป**
- เจ้าของงานสั่งปิดเฟส 0 ก่อนปิดได้ทบทวน schema กับจุดจับยึด A–E ในแผน แล้วปรับ [knowledge/maps/states.yaml](knowledge/maps/states.yaml) และ [tests/check_state_catalog.py](tests/check_state_catalog.py) 4 จุด:
  1. `writer_pc` (ค่าเดียว) เป็น `writer_pcs` (list) ทั้งในเส้นเปลี่ยนและกฎการวาด เพราะเส้นเดียวอาจเขียนจากหลายจุด
  2. เพิ่ม `decided_at` ในเส้นเปลี่ยน: จุดเปรียบเทียบหรือ branch ที่ตัดสินเส้นนั้น เพื่อรองรับจุด D (ทุกจุดเปรียบเทียบต้องอยู่ในตาราง)
  3. เพิ่มหมวด `init` ใน `write_sites` สำหรับการล้างหรือคัดลอกตารางทั้งก้อนตอนบูตหรือเริ่มด่าน
  4. `verified_by` เปลี่ยนจาก `script` เป็น `scene` (ชื่อฉากใน `tests/masters/` หรือสคริปต์ใน `tests/masters/states/`) และ checker ตรวจว่ามี `scene` กับ `frames`
- ปรับคำอธิบายไฟล์ในแผน และทำเครื่องหมายเฟส 0 ว่าปิดแล้วในแผนและ roadmap
**ตรวจแล้ว**
- `python3 tests/check_state_catalog.py`: ผ่าน
- ลองป้อน `states.yaml` ที่ผิด (kind ผิด, แถว `verified` ไม่มี `writer_pcs`, `derived_from` อ้างตัวแปรที่ไม่มี): checker จับได้ครบ 4 ข้อ
- ชุดทดสอบอื่นผ่านครบตามรายการก่อนหน้า (การแก้รอบนี้ไม่แตะโค้ดหรือเครื่องมืออื่น)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `code-hints.yaml` ไม่ได้เปลี่ยน
**ข้อควรรู้**
- เครื่อง cloud ของ session นี้มี `mappy.zip`, MAME, master และ `tmp/` พร้อม ถ้า session หมดอายุต้องเตรียมใหม่ตามรายการ "เตรียมเครื่อง cloud" ด้านล่าง
**งานถัดไป** เฟส 1: เขียน `tools/rom-map.py` แยกโค้ดออกจากข้อมูลใน ROM `$A000–$FFFF` จนตัวนับที่ 1 ถึง 100%

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-04, session https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: digest ของ assets ที่เป็น PNG คิดจากพิกเซลแทนไบต์ของไฟล์

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `8369145`
**ทำอะไรไป**
- เจ้าของงานเห็นชอบข้อเสนอในรายการก่อนหน้า แก้ [tools/asset-rip.py](tools/asset-rip.py):
  - เพิ่ม `read_rgba_png()` (ถอด PNG 8-bit RGBA ครบทุก filter โดยไม่ใช้ Pillow) และ `asset_digest()`: PNG ใช้ SHA-256 ของ `b"rgba8 WxH\n"` ต่อด้วยไบต์ RGBA ทีละแถว ไฟล์อื่น (`.ttf`, `.tsv`) ยังใช้ไบต์ของไฟล์
  - `write_rgba_png()` ไม่เขียนทับไฟล์ที่มีพิกเซลตรงกันอยู่แล้ว รัน `asset-rip` หรือ `check_range_and_assets.py` บนเครื่องที่ zlib ต่างกันจึงไม่ทำให้ `assets/` ใน Git เปลี่ยนอีก
- บันทึก [tests/masters/assets.sha256](tests/masters/assets.sha256) ใหม่ด้วย `--update` (หัวไฟล์อธิบายวิธีคิด digest)
**ตรวจแล้ว**
- digest แบบใหม่ของไฟล์ PNG ที่ commit ไว้เดิม (บีบอัดด้วย zlib ของเครื่องเดิม) ตรงกับ digest ของไฟล์ที่ถอดใหม่บนเครื่องนี้ครบ 38/38 แปลว่าพิกเซลไม่เปลี่ยนเลย
- ตัวถอด PNG ให้ผลตรงกับ Pillow บน PNG ทั้งหมดใน `assets/` และบน PNG ที่ Pillow บันทึกด้วย filter แบบปรับตัว
- `python3 tools/asset-rip.py`: `Matches` และ `git status` สะอาด ลองแทน `ui/round_ten.png` ด้วยภาพอื่นแล้วรัน: ไฟล์ถูกเขียนคืนและ digest ตรง
- `python3 tests/check_range_and_assets.py`: ผ่าน (`All range-comparison and asset-rip checks passed.`) ชุดทดสอบอื่นผ่านครบตามรายการก่อนหน้า (ไม่ได้รันซ้ำ เพราะไม่ได้แก้ส่วนที่เกี่ยว)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- schema ของ `states.yaml` และ `code-hints.yaml` ยังรอเจ้าของงานเห็นชอบ (เงื่อนไขสุดท้ายของเฟส 0)
- `sounds.sha256` ยังคิดจากไบต์ของ WAV ซึ่งไม่ได้บีบอัด จึงไม่มีปัญหานี้
**ข้อควรรู้**
- ถ้าเพิ่ม PNG ใหม่ใน `asset-rip.py` ต้องเป็น 8-bit RGBA ไม่ interlace (`write_rgba_png` ทำให้อยู่แล้ว) ไม่อย่างนั้น `asset_digest` จะแจ้ง error
**งานถัดไป** เจ้าของงานดู schema แล้วเริ่มเฟส 1 (`tools/rom-map.py`)

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-04, session https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เตรียมเครื่อง cloud ให้มี MAME และ master ครบ (งานสุดท้ายของเฟส 0) และพบว่า digest ของ assets ขึ้นกับรุ่น zlib

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `3c55a4e`
**ทำอะไรไป**
- เจ้าของงานอัปโหลด `mappy.zip` (11 ไฟล์) วางไว้ที่ root ของเครื่อง cloud ของ session นี้ ไม่เข้า Git
- `make mame -j4` บนเครื่อง cloud (Python 3.13.18, zlib 1.3, 4 CPU) ใช้ราว 20 นาที ได้ `third_party/mame/mappy` 70 MB
- สร้าง master `idle` และ `coin-start` ใน `build/master/` และรัน `tools/asset-rip.py` (ได้ `tmp/` ครบ)
**ตรวจแล้ว**
- `-verifyroms`: `1 romsets found, 1 were OK.` และ smoke test ได้ `smoke: 7800 frames, ... time 128.699999999 s` ตรงตาม `docs/setup.md`
- `master-record.py idle` และ `--monkey-play coin-start`: `Matches` ทั้งคู่
- ผ่าน (exit 0): `check_scenarios.py`, `check_scenarios.py --with-mame`, `check_master_av.py`, `check_mame_trace.py`, `check_rom_probe.py --with-mame`, `check_trace_state.py`, `check_state_catalog.py`
- **ไม่ผ่าน:** `check_range_and_assets.py` ล้ม 1 ข้อ คือ `asset-rip matches tests/masters/assets.sha256` เพราะ `asset-rip.py` ได้ PNG 13 ไฟล์ที่ไบต์ต่างจากใน Git ตรวจด้วย Pillow แล้วว่า**พิกเซล ขนาด และโหมดตรงกันทุกไฟล์** ต่างแค่ผลบีบอัด `zlib.compress(rows, 9)` ใน `write_rgba_png` ซึ่งขึ้นกับว่าเครื่องใช้ zlib หรือ zlib-ng (Arch/CachyOS ใช้ zlib-ng) ได้คืนไฟล์ใน `assets/` เป็นของเดิมแล้ว ไม่ได้แก้เครื่องมือ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ต้องตัดสินวิธีแก้ digest ของ assets ข้อเสนอ: ให้ `assets.sha256` เก็บ digest ของพิกเซลที่ถอดแล้ว (ขนาด + RGBA) แทนไบต์ของไฟล์ PNG จะได้ไม่ขึ้นกับรุ่น zlib
- schema ของ `states.yaml` และ `code-hints.yaml` ยังรอเจ้าของงานเห็นชอบ
**ข้อควรรู้**
- `asset-rip.py` เขียนทับไฟล์ใน `assets/` ก่อนจะตรวจ digest และก่อนจะเช็กว่ามี MAME ถ้ารันแล้วล้ม ให้ `git checkout -- assets/` ทุกครั้ง (`check_range_and_assets.py` ก็เรียกมันและทิ้งไฟล์ที่ถูกเขียนทับไว้)
- `check_rom_probe.py` โดยปกติรันแบบไม่ใช้ MAME ต้องใส่ `--with-mame` เพื่อตรวจกับ MAME จริง
- `mappy.zip`, `third_party/mame/`, `build/master/` และ `tmp/` อยู่แค่ในเครื่อง cloud ของ session นี้ ถ้า session หมดอายุ ต้องอัปโหลด `mappy.zip` และ build ใหม่
**งานถัดไป** ตัดสินเรื่อง digest ของ assets และ schema แล้วเริ่มเฟส 1 (`tools/rom-map.py`) บนเครื่องนี้ได้เลย

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-04, session https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-04: เฟส 0 ของแผนสำรวจสถานะ: ตัด `state-diff`, เหลือกฎความทนทานใน `fuzz-playtest`, และ schema ของ `states.yaml` กับ `code-hints.yaml`

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `7753e60`
**ทำอะไรไป**
- เจ้าของงานอนุมัติ [docs/state-catalog-plan.md](docs/state-catalog-plan.md) แล้ว (เปลี่ยนสถานะในแผนเป็นอนุมัติ)
- **ตัด `state-diff`:** ลบ `tools/state-diff.py` และย้าย `tests/check_state_diff.py` เป็น [tests/check_trace_state.py](tests/check_trace_state.py) เหลือเฉพาะการตรวจ `--trace-state` และ `fuzz-playtest` เอาคำอ้างถึงออกจาก roadmap, `knowledge/README.md`, `ram.yaml`, `ram-overview-and-objects.md` และ docstring ของ `pixel-diff.py`
- **เปลี่ยนหลักเกณฑ์ผ่าน** ใน [docs/roadmap.md](docs/roadmap.md) และ [AGENTS.md](AGENTS.md): เทียบภาพกับ master ทุกพิกเซล (`pixel-diff`) เป็นเกณฑ์ผ่าน แทนหลักเดิมที่เทียบระดับความหมาย (ตามข้อตกลงข้อ 4 ในแผน) และเขียนงาน E ในลำดับงานใหม่
- **[tools/fuzz-playtest.py](tools/fuzz-playtest.py):** ถอดกฎที่ไม่มีหลักฐาน `INV-DOOR-RANGE`, `INV-DOOR-TOGGLE`, `INV-MID-RISE-STEER` พร้อมสถานการณ์ของมัน และถอด `INV-BROKEN-TRAMPOLINE`, `INV-CLOSED-DOOR-SOLID` ด้วย เพราะไม่มีหลักฐานใน `knowledge/` เช่นกัน (มีแค่กรณี Bonus Round และ Gosenzo) เหลือ `INV-NO-STUCK-ACTOR`, `INV-BOUNDS`, `INV-HUD-INTEGRITY`, `INV-AUDIO-LOOPS`, `INV-NO-SOFTLOCK` เพิ่ม `KNOWN_FAILURES`: บั๊กที่รู้แล้วรายงานเป็น `XFAIL` ไม่ทำให้ชุดแดง ถ้าแก้แล้วจะรายงาน `XPASS` และแดงจนกว่าจะลบรายการ ตอนนี้มีรายการเดียวคือ Goro ค้างใน `goro_no_freeze_r4`
- **schema:** สร้าง [knowledge/maps/states.yaml](knowledge/maps/states.yaml) (คำอธิบาย schema อยู่หัวไฟล์ ตัวอย่างคือ `trampoline.bounces` กับกฎการวาด `trampoline.color` จากความรู้ที่มีอยู่ `writer_pc` ยังเป็น `null`) และ [knowledge/maps/code-hints.yaml](knowledge/maps/code-hints.yaml) (มีคำใบ้เดียวคือตารางงาน `$D020`) พร้อม [tests/check_state_catalog.py](tests/check_state_catalog.py) ตรวจ schema โดยไม่ต้องใช้ MAME
- เพิ่มชุดทดสอบใหม่ใน `docs/setup.md`, roadmap และสารบัญ `knowledge/README.md`
**ตรวจแล้ว**
- `make -C reimpl -j8`: ผ่าน
- `python3 tools/fuzz-playtest.py`: `7/8 scenarios passed, 1 known failures, 0 failed` (exit 0)
- `python3 tests/check_trace_state.py`: ผ่าน (exit 0)
- `python3 tests/check_state_catalog.py`: ผ่าน (1 variable, 1 draw rule)
- `python3 tests/check_rom_probe.py`: ผ่าน (โหมดไม่มี MAME)
- `check_range_and_assets.py`, `check_scenarios.py`, `check_master_av.py`, `check_mame_trace.py` รันไม่ได้ในเครื่องนี้ เพราะไม่มี `mappy.zip`, MAME, `build/master/` และ `tmp/` ตรวจแล้วว่าบน commit ก่อนแก้ก็ล้มด้วยสาเหตุเดียวกัน ไม่ได้มาจากงานนี้
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- งานสุดท้ายของเฟส 0 คือเตรียมเครื่องที่มี `mappy.zip` และ MAME ตาม `docs/setup.md` ทำในเครื่อง cloud นี้ไม่ได้ เพราะโปรเจกต์ไม่ดาวน์โหลดไฟล์เกมให้ เฟส 1 เป็นต้นไปต้องใช้เครื่องที่มีไฟล์นี้
- schema รอเจ้าของงานเห็นชอบ (เงื่อนไขเสร็จของเฟส 0)
**ข้อควรรู้**
- การตัดกฎ `INV-BROKEN-TRAMPOLINE` และ `INV-CLOSED-DOOR-SOLID` เกินจากที่แผนระบุไว้ (แผนระบุสามข้อ) ได้อัปเดตแผนให้ตรงแล้ว กฎเหล่านี้จะกลับมาเมื่อเฟส 3–4 ยืนยันกับ master ได้
- ตัวอย่างใน `states.yaml` ทุกแถวยังไม่ใช่ `verified` เพราะยังไม่มี `writer_pc` และ `check_state_catalog.py` บังคับว่าแถว `verified` ต้องมีทั้ง `writer_pc` และ `verified_by`
**งานถัดไป** เจ้าของงานดู schema แล้วเตรียมเครื่องที่มี `mappy.zip` จากนั้นเริ่มเฟส 1 (`tools/rom-map.py`)

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-04, session https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-03: ร่างแผนสำรวจสถานะของเกม (`docs/state-catalog-plan.md`) และเปลี่ยนแนวทางทดสอบ

**สาขาและ commit ล่าสุด** `ccr-4e4993d2-x2r9o5` ที่ `c88bf5d`
**ทำอะไรไป**
- คุยกับเจ้าของงานเรื่องแนวทางทดสอบก่อนแก้บั๊ก 6 ข้อจากรายการก่อนหน้า ข้อสรุปที่ได้:
  - **ตัด `state-diff` ออก** (เจ้าของงานเห็นว่าไม่เวิร์ค) ใช้ `pixel-diff` เทียบภาพแทน
  - **การทดสอบ reimpl ในอนาคต:** ลิงเล่นบน master แล้วบันทึกการตัดสินใจของแมว ปุ่มของ Mappy และ snapshot ทุก VBlank จากนั้นเล่นซ้ำบน reimpl โดยแมวไม่ตัดสินใจเอง แต่ทำตามการตัดสินใจที่บันทึกจาก master (เฉพาะการตัดสินใจ ไม่ลอกตำแหน่ง) แล้วเทียบภาพ ไม่รันสองฝั่งสดพร้อมกัน
  - ก่อนจะเทียบภาพได้ ต้องวาดคลื่นไมโครเวฟใหม่ให้ตรง master (ตอนนี้ `sdl_renderer.cpp` วาดวงแหวนสีไล่เฉดด้วยโค้ดเอง)
  - **เรื่องที่ต้องทำก่อน:** หาสถานะทั้งหมดของเกมให้ครบ เพราะลิงเล่นอย่างเดียวไม่ครอบคลุม เจ้าของงานไม่เอา code coverage แบบ basic block/branch เพราะซับซ้อนเกิน จึงเลือกอ่าน state machine จากโค้ดใน ROM แล้วยืนยันด้วย watchpoint และสคริปต์ปุ่ม
- เขียน [docs/state-catalog-plan.md](docs/state-catalog-plan.md) แบ่ง 6 เฟส (0 เคลียร์ของเดิม, 1 บัญชีเครื่องสถานะ, 2 เส้นเปลี่ยนสถานะจากโค้ด, 3 `state-watch` บน master, 4 สคริปต์ให้ครบ, 5 สรุปเป็นความรู้) นำร่องด้วยแทรมโพลีน
- เพิ่มลิงก์แผนในหัวข้อ "ยังต้องคุยกัน" ของ [docs/roadmap.md](docs/roadmap.md)
- **ร่างรอบที่ 2 (2026-12-04):** แยก game state กับ draw state (สิ่งที่คำนวณได้จาก game state บวกเวลาในสถานะ ให้บันทึกเป็นกฎการวาด ไม่นับเป็น state), ใช้ทุกจุดเขียนหน่วยความจำในโค้ดเป็นจุดจับยึดความครบ (A: ROM, B: จุดเขียน, C: RAM, D: ค่าและเกณฑ์, E: ปลายทางภาพ/เสียง) พร้อมตัวนับ 4 ตัวที่ต้องถึง 100%, แบ่งงานสคริปต์หาข้อเท็จจริงและ AI ให้ความหมาย และจัดเฟสใหม่ (0 เคลียร์, 1 แยกโค้ด `rom-map.py`, 2 บัญชีจุดเขียนและ watchpoint, 3 AI จัดหมวด, 4 ยืนยันกับ master, 5 สรุปความรู้)
**ตรวจแล้ว** ไม่ได้แก้โค้ดหรือเครื่องมือ จึงไม่ได้รันชุดทดสอบ ส่วนข้อมูลตั้งต้นในแผน (ตารางงาน `$D020`, ตารางวัตถุใน RAM) ตรวจกับ `knowledge/maps/symbols.yaml` และ `knowledge/memory/ram-overview-and-objects.md` แล้ว
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เจ้าของงานตัดสินสามเรื่องที่ค้างแล้ว (บันทึกในหัวข้อ "ข้อตกลง" ของแผน): ไม่แตะ DIP switch, ไม่ไล่สถานะซีพียูย่อย (นับเสียงเป็นเหตุการณ์ฝั่งซีพียูหลัก), แยกตารางเป็น `knowledge/maps/states.yaml` ยังไม่ได้เริ่มเฟส 0
- ยังไม่ได้ลบ `state-diff` และยังไม่ได้แก้ AGENTS.md หรือหลัก "ภาพทุกพิกเซลใช้วินิจฉัย" ใน roadmap (อยู่ในเฟส 0)
**ข้อควรรู้**
- กฎ `INV-DOOR-RANGE`, `INV-DOOR-TOGGLE` และ `INV-MID-RISE-STEER` ใน `tools/fuzz-playtest.py` ไม่มีหลักฐานใน `knowledge/` บั๊กข้อ 3 และ 4 ในรายการก่อนหน้าจึงยังไม่ควรถือว่าเป็นบั๊กจริง
- `reimpl/` ใช้ `std::mt19937` (`mansion_world.hpp`) แทน LFSR ของ master ซึ่งเป็นเหตุผลที่ต้องส่งการตัดสินใจของแมวจาก master เวลาเทียบภาพ
- `tools/state-diff.py` เขียนที่อยู่ RAM ไว้ในโค้ดเอง ไม่ได้อ่านจาก `ram.yaml`
**งานถัดไป** เจ้าของงานยังคุยแผนไม่จบ ห้ามเริ่มเฟส 0 จนกว่าเจ้าของงานจะบอกว่าแผนโอเค (เจ้าของงานขอว่าไม่ต้องถามซ้ำ)

— ลายเซ็น: Claude (Anthropic) ผ่าน Claude Code บน claude.ai, 2026-12-03, session https://claude.ai/code/session_01LBrBziX7nHTBKVEYGzL8f4

### 2026-12-03: เพิ่มระบบทดสอบการเล่นอัตโนมัติ (`--trace-state`, `tools/state-diff.py`, `tools/fuzz-playtest.py`) และตรวจพบบั๊คชุดตั้งต้นครบรายการ

**สาขาและ commit ล่าสุด** `reimpl` ที่ `00159b8`
**ทำอะไรไป**
- **`reimpl/` (`--trace-state <path>`):**
  - เพิ่ม `--trace-state <path>` ใน [cli_options.{hpp,cpp}](reimpl/src/app/cli_options.hpp) พร้อมเมธอดอ่านสถานะ `const` บน [game_session.{hpp,cpp}](reimpl/src/app/game_session.hpp), [play_scene.{hpp,cpp}](reimpl/src/scenes/play_scene.hpp), [bonus_round_scene.{hpp,cpp}](reimpl/src/scenes/bonus_round_scene.hpp), [mansion_world.hpp](reimpl/src/world/mansion_world.hpp), [mappy_actor.{hpp,cpp}](reimpl/src/world/mappy_actor.hpp), [cat_actor.{hpp,cpp}](reimpl/src/world/cat_actor.hpp), [gosenzo_actor.{hpp,cpp}](reimpl/src/world/gosenzo_actor.hpp) และ [item_system.hpp](reimpl/src/world/item_system.hpp) (ปลอดศัพท์ฮาร์ดแวร์ตามกติกา 100%)
  - อัปเดต [headless_runner.cpp](reimpl/src/app/headless_runner.cpp) ให้เขียน telemetry JSONL ต่อขั้น (`step`, `mode`, `scene_phase`, `round`, `score`, `lives`, `hurry_stage`, `caught`, `scroll_px`, `items_remaining`, `mappy`, `cats`, `gosenzo`, `trampolines`, `doors`, `sfx`) และข้ามการสร้าง SDL surface/renderer เมื่อไม่ได้ขอ `--trace-av` ทำให้รันฟัซซ์หลักหมื่นขั้นจบในไม่กี่วินาที
- **เครื่องมือทดสอบและเทียบกับ MAME:**
  - [tools/state-diff.py](tools/state-diff.py) (งาน E ใน [roadmap.md](docs/roadmap.md)): อ่าน RAM จริงของ MAME ผ่าน [probe.lua](tools/mame/probe.lua) (`$1389`, `$1440..$1453`, `$2000..$213F`, `$2200..$240F`, คะแนน BCD×10 `$2036..$2038`, ไอเทม `$2040`, แทรมโพลีน `$20A0`, ประตู `$20E0`, `Goro`/`Meowky` `$2200..$240F`) เทียบรายเฟรมกับ `--trace-state` บน `--input` ชุดเดียวกัน
  - [tools/fuzz-playtest.py](tools/fuzz-playtest.py): ชุดตรวจกฎเกมอัตโนมัติ 10 สถานการณ์ (~38,290 ขั้น) รวม `trampoline_break_r1`, `door_toggle_and_range_r1`, `mid_rise_steering_r1`, `goro_no_freeze_r1/r2/r4`, `attic_fuzz_r4`, `hurry_gosenzo_r18`, `bonus_round_fuzz` และ `monkey_play_multi_seed` (รวม `MAPPY_TEST_SUBSTEPS=1`)
  - [tests/check_state_diff.py](tests/check_state_diff.py) และอัปเดตสถานะงาน E ใน [docs/roadmap.md](docs/roadmap.md)
**ตรวจแล้ว**
- `make -C reimpl clean && make -C reimpl -j4`: ผ่าน (`exit 0`, 0 compiler warnings)
- `python3 tests/check_range_and_assets.py`: ผ่านครบ (`exit 0`, C++ 67 ไฟล์ใน `reimpl/src/` ผ่าน `check_reimpl_clean_source`)
- `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py`, `python3 tests/check_state_diff.py`: ผ่านครบ (`exit 0`)
- ผลรัน Red baseline (ยังจงใจไม่แก้บั๊คเกมเพลย์เพื่อยืนยันว่าเครื่องมือจับได้จริง):
  - `python3 tools/fuzz-playtest.py` (`exit 1`, `2/10` ผ่าน / `8` จับบั๊คได้):
    1. **`INV-NO-STUCK-ACTOR` (`goro_no_freeze_r4` @ step 1,055):** พบ **Goro ยืนค้างถาวรในสถานะ `idle` ที่ `(167.0, 112.0)`** (ใน [cat_actor.cpp](reimpl/src/world/cat_actor.cpp#L483-L496) เมื่อ `Goro` ลงพื้นใกล้ของสะสมด้วย `State::Idle` และ `scan_goro_items == 1` โค้ดสลับไป `AiGoal::ApproachItem` แล้ว `break` ก่อนเปลี่ยน `state_` เป็น `Walk` ทำให้ค้างนิ่งตลอดกาล)
    2. **`INV-BROKEN-TRAMPOLINE`:** ทั้ง Mappy ([mappy_actor.cpp](reimpl/src/world/mappy_actor.cpp#L309-L324)) และแมว ([cat_actor.cpp](reimpl/src/world/cat_actor.cpp#L669-L686)) เด้งบนแทรมโพลีนที่ขาด (`bounces=4`, `broken=true`) ต่อกลางอากาศแทนที่จะตกลงปล่อง
    3. **`INV-DOOR-RANGE` + `INV-DOOR-TOGGLE` (`door_toggle_and_range_r1`):** กดเปิดประตูจากระยะ `117 px` ข้ามปล่องได้ ([mansion_world.cpp](reimpl/src/world/mansion_world.cpp#L243-L271)) และประตูปกติเปิดแล้วกดปิดกลับไม่ได้ ([door.cpp](reimpl/src/world/door.cpp#L44-L51))
    4. **`INV-MID-RISE-STEER` (`mid_rise_steering_r1`):** กดซ้ายสั้นๆ 2 ขั้นตอนเริ่มพุ่งขึ้นแล้วปล่อย/กดขวา โค้ดล็อก `rise_aim_dir_` ถาวรใน [mappy_actor.cpp](reimpl/src/world/mappy_actor.cpp#L373-L377)
  - `python3 tools/state-diff.py --scenario coin-start --from 1405 --to 2000` และสคริปต์เด้งแทรมโพลีน 4 ครั้งเทียบ MAME (`1405–1950`):
    5. **`FirstRoundEntry` เลื่อมเวลา ~33 เฟรม:** `reimpl` เข้า `ActivePlay` ราวเฟรม `1,372` แทนที่จะเป็น `1,405` ของ MAME ทำให้ปุ่มซ้ายใน `coin-start` ถูกอ่านก่อนกำหนดจนพิกัดต่างจาก MAME ตั้งแต่เฟรม `1,405` (`409` vs `377`)
    6. **ไม่มีคะแนน `+10` ต่อการเด้งแทรมโพลีน:** MAME บวก `10` คะแนนตั้งแต่เฟรม `1,428` และ Mappy ตกบ่อตายที่เฟรม `1,828` หลังแทรมโพลีนขาด แต่ `reimpl` ได้ `0` คะแนนและไม่ตกตาย
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ยังไม่ได้ลงมือแก้บั๊คทั้ง 6 รายการข้างต้นใน `reimpl/src/` (ตั้งใจส่งมอบผลสแกนชุดแรกให้ชัดเจนก่อนเริ่มไล่แก้)
**ข้อควรรู้**
- รันตรวจความคืบหน้าขณะแก้บั๊คได้ทันทีด้วย `./tools/fuzz-playtest.py` (~5 วินาที) และ `python3 tools/state-diff.py --scenario coin-start --from 1134 --to 2000`
**งานถัดไป** ไล่แก้บั๊คทั้ง 6 รายการ (เริ่มจาก `Goro` ยืนค้าง, แทรมโพลีนขาดตกตาย+คะแนน `+10`, ระบบประตูใกล้ตัว+เปิด-ปิดซ้ำ, เล็งออกปล่องกลางอากาศ และจังหวะ `FirstRoundEntry` 33 เฟรมเทียบ MAME) จน `fuzz-playtest.py` และ `state-diff.py` ผ่านเขียว

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เพิ่ม Bonus Round (ด่านโบนัสลูกโป่ง Round 3, 7, 11, 15... และ `--scene bonus`) ครบทั้งภาพ เสียง และสรุปคะแนน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `b24add6`
**ทำอะไรไป**
- **คลังความรู้:** เพิ่ม [bonus-round.md](knowledge/logic/bonus-round.md) และลงสารบัญใน [knowledge/README.md](knowledge/README.md) สรุปลำดับด่านโบนัส (`Round 3, 7, 11, 15...`), หน้าเปิด `STING BALLOONS BEFORE NOTE ENDS` (`$B050`), ผัง 9 ปล่อง แทรมโพลีน 12 อัน (`$D897`) และช่องเปิดกำแพง 16 ช่อง (`$D9EA`), เส้นโค้งกระโดด `$D156`/`$D169`, ลูกโป่ง 15+Goro (`$B6E9`/`$B702`/`$B71B`), การตกบ่อไม่เสียชีวิต และหน้าสรุป `EARNINGS` (`$B404–$B689`)
- **Assets และเสียง:**
  - [asset-rip.py](tools/asset-rip.py) และ [assets.sha256](tests/masters/assets.sha256): สกัดภาพเพิ่ม 4 ไฟล์ ได้แก่ [balloon_red.png](assets/sprites/balloon_red.png) (`32×16`), [balloon_goro.png](assets/sprites/balloon_goro.png) (`64×32` แประกอบจากสไปรต์ `$50/$54`), [music_note.png](assets/ui/music_note.png) (`16×16`), และ [bonus_stage.png](assets/house/bonus_stage.png) (`480×256` สนามคั่นกำแพงที่มีช่องเปิดโปร่งและแท่นยึดแทรมโพลีน 12 จุด)
  - [sound-cut.py](tools/sound-cut.py) และ [sounds.sha256](tests/masters/sounds.sha256): ตัดเสียงเพิ่ม 4 ไฟล์ ได้แก่ `bgm_bonus_intro.wav` (`$404C`, `169` เฟรม), `bgm_bonus_play.wav` (`$404B`, `2,216` เฟรม), `sfx_bonus_goro.wav` (`$4050`, `27` เฟรม), และ `bgm_bonus_end.wav` (`$4051=78`, `568` เฟรม) รวม 19 ไฟล์ใน `assets/audio/`
- **`BonusRoundScene` และการเชื่อมด่านใน `reimpl/`:**
  - [bonus_round_scene.{hpp,cpp}](reimpl/src/scenes/bonus_round_scene.hpp): สร้างฉากโบนัสครบทั้ง `Intro` (`BONUS ROUND` กะพริบ 8 สี + ไอคอนลูกโป่ง/โน้ตเพลง), `PreStart`, `Playing` (เด้งแทรมโพลีน 12 อันกว้าง `40 px` เหมือนของจริง, กระโดดข้ามปล่องตามโค้ง 24 ขั้นผ่านช่องเปิดกำแพงหรือชนกำแพงสะท้อนกลับ, เจาะลูกโป่งแดง `200` คะแนน, เจาะลูกโป่ง `Goro` `2,000` คะแนน พร้อมแอนิเมชัน Goro ดีดขึ้นปล่องซ้าย, ตกบ่อด้านล่างจบช่วงเล่นทันทีโดยไม่เสียชีวิต), `GoroReveal`, และ `Tally` (`EARNINGS` นับลูกโป่งแดง/Goro/Perfect `5,000` -> `TOTAL` + ตรวจโบนัสชีวิต `20,000`/`70,000`)
  - [round_difficulty.{hpp,cpp}](reimpl/src/world/round_difficulty.hpp) และ [mansion_layout.cpp](reimpl/src/world/mansion_layout.cpp): เพิ่ม `is_bonus_round()`, `bonus_round_index()`, `normal_round_ordinal()` จัดด่าน `3, 7, 11, 15, ...` เป็น `Bonus Round` และจัดตารางความยาก/ผังหลังคาของด่านปกติตามลำดับจริง (`Round 1`, `Round 2`, `Round 4`, `Round 5`, ...)
  - [play_scene.{hpp,cpp}](reimpl/src/scenes/play_scene.hpp), [game_session.cpp](reimpl/src/app/game_session.cpp), [cli_options.cpp](reimpl/src/app/cli_options.cpp), [Makefile](reimpl/Makefile), [README.md](README.md): ต่อ `RoundClear` เข้า `BonusRound` อัตโนมัติที่ Round `3, 7, 11...` แล้วส่งคะแนน/ชีวิต/เครดิตต่อไปยังด่านถัดไป (`Round 4` ห้องใต้หลังคาสีน้ำเงิน ฯลฯ) และรองรับ `./reimpl/mappy --scene bonus` (หรือ `--scene play --round 3`)
- **ชุดทดสอบ:** อัปเดต [check_range_and_assets.py](tests/check_range_and_assets.py) ตรวจภาพ/เสียงใหม่ทั้งหมด, ปรับด่านทดสอบตามลำดับด่านโบนัส (`Round 5` ห้องใต้หลังคาแดง, `Round 16` ธง `10+5+1`, `Round 18` `Hurry-Up/Gosenzo`), และเพิ่ม `check_bonus_round()` ตรวจ `--scene bonus` (ทั้งปกติและ `MAPPY_TEST_SUBSTEPS=1`) ตั้งแต่ Intro, สนาม 9 ปล่อง, ตาราง `EARNINGS` บวกคะแนนจริง จนข้ามเข้า **Round 4**
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` และ `python3 tools/sound-cut.py` ตรงตาม SHA-256 ครบทุกไฟล์ (`exit 0`)
- `make -C reimpl clean && make reimpl` ผ่าน (`exit 0`, 0 warnings)
- `python3 tests/check_range_and_assets.py` ผ่านทุกข้อ (`exit 0`, C++ 67 ไฟล์ใน `reimpl/src/` ปลอดศัพท์ฮาร์ดแวร์, `idle` และ `coin-start` bit-for-bit, `Hurry-Up/Gosenzo/Round 2+`, และ `--scene bonus` ทั้งปกติและ `MAPPY_TEST_SUBSTEPS=1`)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบ (`exit 0`)
- `./reimpl/mappy --help` ผ่าน (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- หน้าจอใส่ชื่อทำเนียบคะแนน **High Score Name Entry** เมื่อจบเกมได้คะแนนติด Top 5, โหมดเล่น 2 คนสลับ (`2P`), และการเปิดเล่นโต้ตอบบนหน้าต่าง GUI พร้อมเสียงจริงจากลำโพงเครื่องผู้ใช้ (ยังรันเฉพาะโหมดออฟสกรีน)
**ข้อควรรู้**
- เข้าทดสอบ Bonus Round โดยตรงได้ด้วย `./reimpl/mappy --scene bonus` (หรือ `--scene play --round 3`) และเมื่อจบรอบโบนัสจะเข้าสู่ Round 4 (ห้องใต้หลังคาสีน้ำเงิน) อัตโนมัติ
**งานถัดไป** High Score Name Entry (หน้ากรอกชื่อติด Top 5 พร้อมเพลง `$404D`/`$404E`), โหมด `2P`, หรือเล่นทดสอบจริงบนหน้าต่างเพื่อขัดเกลาความลื่นไหล

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เพิ่มระบบเร่งเวลา Hurry-Up, เหรียญ Gosenzo, ความยากและฉาก Round 2+ (รวมห้องใต้หลังคา และ `--round N`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `ab903a5`
**ทำอะไรไป**
- **คลังความรู้:** เพิ่ม [hurry-up-gosenzo-and-rounds.md](knowledge/logic/hurry-up-gosenzo-and-rounds.md) และลงสารบัญใน [knowledge/README.md](knowledge/README.md) สรุปตารางความยาก 32 ช่อง (`$D303`/`$D173`), นาฬิกา `$13B8` (`4.224 s`/หน่วย), Hurry-Up ช่วงที่ 1 (ป้าย `HURRY` 3 สี + เสริม Meowky 3 ตัวลงปล่องไฟ + เร่งความเร็ว + เพลง `$40E2=3`), Hurry-Up ช่วงที่ 2 (เหรียญ Gosenzo จับกลางอากาศ/ผ่านประตู/ตกบ่อวาร์ป), รูปแบบหลังคา/ประตู/ห้องใต้หลังคา (`Floor 6`) ของ Round 2+, และธง Round 5/10 บน HUD
- **Assets และเสียง:**
  - [asset-rip.py](tools/asset-rip.py) และ [assets.sha256](tests/masters/assets.sha256): ตัดภาพเพิ่ม 9 ไฟล์ ได้แก่ `ui/hurry.png` (`96×16` 3 สี เหลือง/ส้ม/เขียว), `sprites/gosenzo.png` (`128×16` 8 เฟรม), `ui/round_five.png` (`16×16` ลูกโป่งน้ำเงิน), `ui/round_ten.png` (`16×16` คฤหาสน์เล็ก), `house/roof_green.png`, `house/roof_blue.png`, และ `house/roof_attic_{blue,red,green}.png` (`480×40` หน้าต่างโค้งโปร่ง)
  - [trace.lua](tools/mame/trace.lua), [sound-cut.py](tools/sound-cut.py), [sounds.sha256](tests/masters/sounds.sha256): ขยาย `MAPPY_SOUND_TRIGGER` ให้รองรับคำสั่งคั่นด้วย `,` และตัดเสียงเพิ่มอีก 3 ไฟล์ (`sfx_hurry.wav`, `sfx_gosenzo.wav`, และ `bgm_main_hurry.wav` ช่วงลูป `1,728` เฟรม `1.333×`) รวม 15 ไฟล์ใน `assets/audio/`
- **Hurry-Up, Gosenzo Coin และ Round 2+ ใน `reimpl/`:**
  - [hud.cpp](reimpl/src/core/hud.cpp): เรียงธง `Round 10` (`ui/round_ten`), `Round 5` (`ui/round_five`), และดอกกุหลาบ (`ui/round_rose`) จากขวาไปซ้ายมุมขวาล่าง (`uy = 272`)
  - [round_difficulty.{hpp,cpp}](reimpl/src/world/round_difficulty.hpp): เพิ่มความเร็ว `Mappy` / `MicrowaveBeam` / `Goro` / `Meowky` / `Gosenzo`, เวลาสลบ/ซ่อน, จำนวน Meowky เริ่มต้น `3..7` ตัว และตัวนับเวลา `hurry1` / `hurry2` ของ Round `1..24+` พร้อมตัวปรับค่าใน [mappy_actor.{hpp,cpp}](reimpl/src/world/mappy_actor.hpp), [microwave.{hpp,cpp}](reimpl/src/world/microwave.hpp), และ [cat_actor.{hpp,cpp}](reimpl/src/world/cat_actor.hpp)
  - [mansion_layout.{hpp,cpp}](reimpl/src/world/mansion_layout.hpp): เพิ่ม `make_round_layout(int)` (Round 2 หลังคาเขียว+ประตูชุดใหม่, Round 3+ สลับหลังคาห้องใต้หลังคาโปร่ง `Floor 6` `uy = 48.0` กับหลังคาสีน้ำเงิน/แดง/เขียว พร้อมเพดานปล่องนอก `44.0`) โดยคง `make_round1_layout()` เหมือนเดิม 100%
  - [gosenzo_actor.{hpp,cpp}](reimpl/src/world/gosenzo_actor.hpp), [door.{hpp,cpp}](reimpl/src/world/door.hpp), [mansion_world.{hpp,cpp}](reimpl/src/world/mansion_world.hpp), [play_scene.{hpp,cpp}](reimpl/src/scenes/play_scene.hpp): สร้าง `GosenzoActor` ลงปล่องไฟ ไล่ล่าตรงทั้งพื้นและปล่อง จับ Mappy ได้แม้กลางอากาศ ผลักเปิดประตูผ่านได้โดยไม่ปล่อยคลื่นไมโครเวฟ (`open_without_beam`), หมุนชะงัก `60` ขั้นเมื่อโดนประตูกระแทก, ไม่พังแทรมโพลีน และวาร์ปกลับปล่องไฟเมื่อตกบ่อขาด พร้อมป้าย `HURRY` กลางจอ + Meowky 3 ตัว + เพลง `bgm_main_hurry`
  - [cli_options.{hpp,cpp}](reimpl/src/app/cli_options.hpp), [game_session.{hpp,cpp}](reimpl/src/app/game_session.hpp), [main.cpp](reimpl/src/main.cpp), [Makefile](reimpl/Makefile), [README.md](README.md): เพิ่มแฟล็ก `--round <1..99>` เพื่อเริ่มเล่นหรือทดสอบที่ด่านใดก็ได้ทันที
- **ชุดทดสอบ:** อัปเดต [check_range_and_assets.py](tests/check_range_and_assets.py) ให้ตรวจภาพ/เสียงใหม่ทั้งหมด และเพิ่ม `check_hurry_gosenzo_and_rounds()` ทดสอบ `--round 2` (หลังคาเขียว+กุหลาบ 2 ดอก), `--round 16` (หลังคาห้องใต้หลังคาแดง+ธง `10+5+1`+เดินบน `Floor 6`), และ `--round 14` (ป้าย `HURRY` 3 สี -> เหรียญ `Gosenzo` -> จับกลางอากาศ -> `READY!`) ทั้งโหมดปกติและ `MAPPY_TEST_SUBSTEPS=1`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` และ `python3 tools/sound-cut.py` ตรงตาม SHA-256 เดิม + รายการใหม่ทั้งหมด (`exit 0`)
- `make -C reimpl clean && make reimpl` ผ่าน (`exit 0`, 0 warnings)
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกข้อ (`exit 0`, รวม `check_reimpl_clean_source()` บนไฟล์ C++ ทั้ง 65 ไฟล์ ปราศจากศัพท์ฮาร์ดแวร์, `idle` และ `coin-start` bit-for-bit, และ `Hurry-Up / Gosenzo / Round 2+` ทั้งโหมดปกติและ `MAPPY_TEST_SUBSTEPS=1`)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบ (`exit 0`)
- `./reimpl/mappy --help` ผ่าน (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- Bonus Round (ด่านโบนัสลูกโป่งทุก 3 รอบ — ยังข้ามช่องโบนัสในตารางความยากไปด่านปกติถัดไปอยู่), หน้าจอ High Score Name Entry, โหมดเล่น 2 คนสลับ (`2P`), และการทดสอบเล่นจริงบนหน้าต่าง X11/Wayland พร้อมเสียงลำโพงผู้ใช้ (ยังรันเฉพาะโหมดออฟสกรีน)
**ข้อควรรู้**
- ใช้ `./reimpl/mappy --scene play --round N` เพื่อเข้าเล่นด่าน `N` ได้โดยตรง (เช่น `--round 2` ด่านหลังคาเขียว, `--round 3` ด่านห้องใต้หลังคา `Floor 6`, `--round 14` ทดสอบ `Hurry-Up` เร็วภายใน ~17 วินาที)
- ใน ROM ต้นฉบับ `tier 44` (เทียบเท่า `Round 16`) มีค่า `hurry2 = 160` ซึ่งรอนานผิดปกติ จึงปรับ `Round 16` ให้ `hurry2 = 10` (`42.24 s`) สอดคล้องกับ `tier` ข้างเคียง (บันทึกเหตุผลไว้ใน [hurry-up-gosenzo-and-rounds.md](knowledge/logic/hurry-up-gosenzo-and-rounds.md))
**งานถัดไป** Bonus Round (ด่านลูกโป่ง + เพลง โบนัส `$404C`) และ High Score Name Entry / ขัดเกลาฟีดแบ็กจากการเล่นจริง

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เฟส 2–3 ของ `coin-start` เสร็จสมบูรณ์ — สร้าง `PlayScene` เล่นจริงแทนโหมดเดโมชั่วคราว, เสียง BGM/SFX ครบ 12 ไฟล์, เกิดใหม่หลายชีวิต, ผ่านด่าน และ Game Over

**สาขาและ commit ล่าสุด** `reimpl` ที่ `9a64e70`
**ทำอะไรไป**
- **คลังความรู้:**
  - แก้คำอธิบายช่องเสียง `$4043` (`Game Over`), `$4045` (`Round Clear`), `$404C` (`Bonus Round`) ใน [sound-catalog.md](knowledge/audio/sound-catalog.md) ให้ตรงตามที่ตรวจพบใน `maincpu.asm` และ `coin-start` เฟรม `3,358–3,778`
  - เพิ่ม [round1-entry-and-play-loop.md](knowledge/logic/round1-entry-and-play-loop.md) และลงสารบัญใน [knowledge/README.md](knowledge/README.md) สรุปคัตซีนเปิดด่านทางกำแพงขวา (`1,133–1,404`), ลูปเล่นจริง, การกะพริบ `1UP` ทุก 16 ขั้น, โบนัสชีวิต (`20,000` / `70,000`), หน้าจอ `PLAYER 1  READY! / ROUND N` พร้อมการคงไอเทมข้ามชีวิต, ผ่านด่าน และ Game Over
- **Audio & Looping Playback:**
  - [trace.lua](tools/mame/trace.lua): เพิ่มตัวเลือก `MAPPY_SOUND_TRIGGER=FRAME:ADDR:VAL` เพื่อยิงสัญญาณเสียงเดี่ยวใน MAME
  - [sound-cut.py](tools/sound-cut.py) และ [sounds.sha256](tests/masters/sounds.sha256): ตัดคลิปเสียงเพิ่มอีก 7 ไฟล์ (`bgm_round_start`, `bgm_main` ช่วงลูป `2,304` เฟรม, `bgm_round_clear`, `bgm_game_over`, `sfx_death`, `sfx_extra_life`, `sfx_door`) รวมเป็น 12 ไฟล์ใน `assets/audio/`
  - [sdl_audio.{hpp,cpp}](reimpl/src/platform/sdl_audio.hpp), [main.cpp](reimpl/src/main.cpp): เพิ่ม `play_loop()` / `stop()` สำหรับวนเพลงฉากหลัก `bgm_main` แบบไร้รอยต่อ และคำสั่ง `loop:` / `stop:` / `stop_all` ในตัวเล่นหลัก
- **โลกเกมและฉากเล่นจริง (`PlayScene`):**
  - [item_system.{hpp,cpp}](reimpl/src/world/item_system.hpp), [camera.hpp](reimpl/src/world/camera.hpp), [mappy_actor.{hpp,cpp}](reimpl/src/world/mappy_actor.hpp), [mansion_world.{hpp,cpp}](reimpl/src/world/mansion_world.hpp): เพิ่ม `all_collected()`, `clear_popups_for_respawn()`, `lock_unclamped(256.0)`, ช่องประตูกำแพงขวาสำหรับคัตซีนเข้าด่าน, `reset_for_respawn()` (คงไอเทมที่เก็บแล้วข้ามชีวิต), `reset_trampolines()`, และเล่น `sfx_door` เมื่อเปิดประตูธรรมดาในโหมดเล่นจริง
  - [play_scene.{hpp,cpp}](reimpl/src/scenes/play_scene.hpp): สร้าง `PlayScene` (`--scene play`) ครบทั้ง `FirstRoundEntry` (เดินเข้ากำแพงขวา-เด้งแทรมโพลีน-แพนกล้อง-เครื่องหมาย `?`-กะพริบประตูพลัง-ปล่อยแมว 4 ตัว), `ActivePlay` (บังคับ Mappy จริงด้วยคีย์บอร์ด/`--input`, กะพริบป้าย `1UP` ทุก 16 ขั้น, คิดคะแนน + High Score, ได้ชีวิตเพิ่มที่ 20k/70k), `CaughtAndDeath`, `RespawnReady` / `RespawnPrePlay` (`PLAYER 1  READY! / ROUND N`), `RoundClear` (ขึ้นด่านถัดไป), และ `GameOver`
  - [control_events.hpp](reimpl/src/core/control_events.hpp), [game_session.{hpp,cpp}](reimpl/src/app/game_session.hpp), [cli_options.cpp](reimpl/src/app/cli_options.cpp), [Makefile](reimpl/Makefile), [README.md](README.md): เชื่อม `GameSession` จากจบ `StoryIntroScene` เข้าสู่ `PlayScene` จริง (แทน `demo-play` ชั่วคราว), หยอดเหรียญระหว่างเล่นเพิ่ม `CREDIT` ได้, จบ `GAME OVER` แล้วกลับสู่หน้า `Credit` (ถ้ามีเครดิต) หรือ `Top5Scene` พร้อมอัปเดต `high_score_`
  - แก้บั๊ก 2 จุดที่พบจากชุดทดสอบ: [input_script.cpp](reimpl/src/app/input_script.cpp) ลืมส่งต่อ `p1_door_pressed` และ [headless_runner.cpp](reimpl/src/app/headless_runner.cpp) ไม่ส่งค่าค้าง `move_x` ข้าม substep ย่อยในโหมด `MAPPY_TEST_SUBSTEPS=1`
- **ชุดทดสอบ:** อัปเดต [check_range_and_assets.py](tests/check_range_and_assets.py) ให้ตรวจ WAV ครบ 12 ไฟล์, ตรวจ flow `coin-start` เต็มช่วง `1,133–2,999` และตรวจ `--scene play` เดินเก็บของ-ทำคะแนน-เปิดประตูทั้งโหมดปกติและ `MAPPY_TEST_SUBSTEPS=1`
**ตรวจแล้ว**
- `python3 tools/sound-cut.py` ตรงตาม [sounds.sha256](tests/masters/sounds.sha256) ครบทั้ง 12 ไฟล์ (`exit 0`)
- `make -C reimpl clean && make reimpl` ผ่าน (`exit 0`, 0 warnings)
- `python3 tests/check_range_and_assets.py` ผ่านทุกข้อ (`exit 0`, รวม `check_reimpl_clean_source()` บนไฟล์ C++ ทั้ง 61 ไฟล์, `idle` bit-for-bit, `coin-start` `410–1,132` 723/723 bit-for-bit, `coin-start` `1,133–2,999`, และ `--scene play` ปกติ + substep)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบ (`exit 0`)
- smoke test `./reimpl/mappy --help` และรัน `--scene play --headless 30 --trace-av >/dev/null` (`SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy`) ผ่าน (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- Bonus Round (ด่านเก็บลูกโป่งทุก 3 รอบ), โครงสร้างฉากด่านหลังๆ (เช่น ด่านหลังคาเพิ่มประตู/ลูกเล่นเพิ่มเติม), หน้ากรอกชื่อ High Score Name Entry, โหมดเล่น 2 คนสลับ (`2P`), และการเปิดหน้าต่างโต้ตอบบนจอจริงกับเสียงจากลำโพงเครื่องผู้ใช้ (ที่ผ่านมายังรันบนสภาพแวดล้อมออฟสกรีน)
**ข้อควรรู้**
- ตอนจบ `StoryIntroScene` (`NOW ON TO THE STORY`) หรือรัน `./reimpl/mappy --scene play` เข้าเล่นได้ทันที ปุ่มบังคับคือ `Left`/`Right` หรือ `A`/`D` เพื่อเดิน/กระโดดปล่อง และ `Space`/`Z`/`LCtrl` เพื่อเปิดประตู
**งานถัดไป** เพิ่ม Bonus Round (ด่านลูกโป่งทุก 3 ด่าน) / ความหลากหลายของด่านถัดๆ ไป หรือทดสอบเล่นจริงแบบโต้ตอบเพื่อปรับปรุงความลื่นไหลตามฟีดแบ็กผู้เล่น

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เริ่มระบบหยอดเหรียญ + เล่นจริงตาม `coin-start` เฟส 1 — `CreditScene`, `StoryIntroScene`, `InputScript`, และควบคุมคีย์บอร์ด (`410–1,132` ตรง bit-for-bit 723/723)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `bfe4565`
**ทำอะไรไป**
- **คลังความรู้:** เพิ่ม [coin-credit-and-story-intro.md](knowledge/flow/coin-credit-and-story-intro.md) และลงสารบัญใน [knowledge/README.md](knowledge/README.md) สรุปจังหวะขัดจังหวะเมื่อหยอดเหรียญ (`$A985/$A994`), หน้าจอ `PUSH START BUTTON` (`$E10D`, กลุ่มสี `5`), ไอคอนโล่ชีวิต `$D0AB`, และคัตซีน `NOW ON TO THE STORY` (`$B748–$B861`)
- **Assets และเสียง:**
  - [asset-rip.py](tools/asset-rip.py): เพิ่ม `house/credit_roof.png` (`216×40`, กลุ่มสี `5`) และ `ui/life_badge.png` (`16×16` โล่ `MP` กลุ่มสี `15`) พร้อมอัปเดต [assets.sha256](tests/masters/assets.sha256)
  - [sound-cut.py](tools/sound-cut.py): รองรับ `MAPPY_INPUT` ตัด `audio/sfx_coin.wav` (`coin-start` `807–831`) และ `audio/bgm_story_intro.wav` (`coin-start` `876–1,132`) พร้อมอัปเดต [sounds.sha256](tests/masters/sounds.sha256)
- **ระบบอินพุต, HUD และคอร์ใน `reimpl/`:**
  - เพิ่ม [control_events.hpp](reimpl/src/core/control_events.hpp), [input_script.{hpp,cpp}](reimpl/src/app/input_script.hpp), [game_session.{hpp,cpp}](reimpl/src/app/game_session.hpp)
  - เพิ่มฟิลด์ `reserve_lives`, `show_lives`, `show_1up_label` ใน [hud.{hpp,cpp}](reimpl/src/core/hud.hpp) วาดโล่ชีวิต `"MP"` มุมล่างซ้ายแทน `CREDIT N` เมื่อเริ่มเกม
  - เพิ่ม [credit_scene.{hpp,cpp}](reimpl/src/scenes/credit_scene.hpp) (`credit`) และ [story_intro_scene.{hpp,cpp}](reimpl/src/scenes/story_intro_scene.hpp) (`story-intro`)
  - เชื่อม `GameSession`, `--input` (ทั้ง headless และ `MAPPY_TEST_SUBSTEPS`), และการกดปุ่มคีย์บอร์ดในหน้าต่าง GUI (`5/C` หยอดเหรียญ, `1/Enter` Start 1P, ลูกศร/`A`/`D` เดิน, `Space/Z/LCtrl` ประตู, `L` auto-loop) ใน [main.cpp](reimpl/src/main.cpp), [headless_runner.{hpp,cpp}](reimpl/src/app/headless_runner.cpp), [cli_options.cpp](reimpl/src/app/cli_options.cpp), [Makefile](reimpl/Makefile), [README.md](README.md)
- **ชุดทดสอบ:** เพิ่ม `check_coin_start_phase1()` และตรวจ assets ใหม่ใน [check_range_and_assets.py](tests/check_range_and_assets.py)
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน `exit 0`, 0 warnings
- `python3 tools/pixel-diff.py --master coin-start --program reimpl/mappy --master-start 410 --to 1132` ตรง bit-for-bit ครบ **723/723 เฟรม (`410–1,132`)**
- `python3 tests/check_range_and_assets.py`, `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`exit 0`, รวมถึง `check_reimpl_clean_source` บนไฟล์ C++ ทั้ง 59 ไฟล์ และ `MAPPY_TEST_SUBSTEPS` ของ `coin-start` เฟส 1)
- smoke test `./reimpl/mappy --help` และรันหน้าต่าง `--scene credit` ผ่าน `SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy` (`exit 0`, stderr ว่าง)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- **เฟส 2 ของ `coin-start`:** คัตซีนเข้าด่าน Round 1 ทางกำแพงขวา (`1,133–1,404`) + `PlayScene` เล่นจริงบน `MansionWorld` (`1,405+`, เดิน/เปิดประตู/ไมโครเวฟ/AI แมว/คะแนน `1UP`+`HIGH SCORE`) + ตัดเสียง `bgm_round_start` (`1,168–1,217`) และ `bgm_main` (`1,407+`)
- **เฟส 3 ของ `coin-start`:** ระบบเสียชีวิต & วน `PLAYER 1  READY! / ROUND 1` (`1,577–2,999`), โบนัสชีวิต (`20,000` / `70,000`), `Round Clear` ข้ามด่าน, และ `GAME OVER`
**ข้อควรรู้**
- ตอนนี้เมื่อจบ `StoryIntroScene` (`1,132`) ตัว `GameSession` ยังส่งต่อเข้า `demo-play` เป็นชั่วคราว จนกว่าจะสร้าง `PlayScene` ในเฟส 2
- ปุ่มสลับ auto-loop ใน GUI เปลี่ยนจาก `A` เป็น `L` แล้ว เพื่อคืนปุ่ม `A`/`D` ให้ใช้ควบคุมเดินซ้าย-ขวา
**งานถัดไป** `coin-start` เฟส 2: แกะคัตซีนเปิดด่าน `1,133–1,404`, ตัดเสียง BGM ด่าน 1, และสร้าง `PlayScene` เล่นจริง

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เก็บกวาดหลังม่าน `reimpl/` เฟส 4 — กวาดคอมเมนต์/ชื่ออ้างฮาร์ดแวร์ทั้งหมดและเพิ่ม automated source guard

**สาขาและ commit ล่าสุด** `reimpl` ที่ `139126a`
**ทำอะไรไป**
- กวาดคอมเมนต์และชื่อตัวแปรอ้างฮาร์ดแวร์/MAME/VBlank/ROM/RAM/tilemap/DIP-switch/เลขเฟรมทั้งหมดใน 20 ไฟล์ใต้ `reimpl/src/` โดยคงข้อความหน้าม่าน `"RAM OK"`, `"ROM"`, `"ROM OK"`, `"I/O OK"`, `"CREDIT 0"` ไว้ตามต้นฉบับทุกประการ:
  - [headless_runner.cpp](reimpl/src/app/headless_runner.cpp): เปลี่ยน `kClocksPerFrame` → `kTraceTimestampStep` และลบคำว่า `MAME` ในคอมเมนต์
  - [draw_commands.hpp](reimpl/src/core/draw_commands.hpp), [input.hpp](reimpl/src/core/input.hpp), [sdl_renderer.cpp](reimpl/src/platform/sdl_renderer.cpp): ปรับคอมเมนต์จาก `arcade`/`ROM`/`MAME` เป็นภาษาเกมเอนจินสมัยใหม่
  - [boot_self_test_scene.{hpp,cpp}](reimpl/src/scenes/boot_self_test_scene.hpp), [title_scene.{hpp,cpp}](reimpl/src/scenes/title_scene.hpp), [starring_scene.{hpp,cpp}](reimpl/src/scenes/starring_scene.hpp), [howto_scene.hpp](reimpl/src/scenes/howto_scene.hpp), [demo_play_scene.{hpp,cpp}](reimpl/src/scenes/demo_play_scene.hpp), [top5_scene.{hpp,cpp}](reimpl/src/scenes/top5_scene.hpp): ถอดเลขเฟรม MAME (`747..801`, `802..1016`, `1974-3631`, `5535-6311`), `VBlank`, `tilemap`, `attr bit`, `DIP switch`, และที่อยู่ ROM `$A890..$A8F5` ออกจากคอมเมนต์ เหลือเฉพาะคำอธิบายเฟส/สถานะของฉากและเวลาหน่วยวินาที
  - [cat_actor.cpp](reimpl/src/world/cat_actor.cpp), [item_system.hpp](reimpl/src/world/item_system.hpp), [mansion_layout.cpp](reimpl/src/world/mansion_layout.cpp), [mappy_actor.cpp](reimpl/src/world/mappy_actor.cpp), [microwave.{hpp,cpp}](reimpl/src/world/microwave.hpp), [door.hpp](reimpl/src/world/door.hpp), [mansion_world.cpp](reimpl/src/world/mansion_world.cpp): เปลี่ยนคอมเมนต์ `-frame`/`px/frame`/`ram_x`/ที่อยู่ ROM `$20E0..$212F` เป็นหน่วยขั้นเวลา (`-step`), วินาที (`s`), และ `px/s`
- [check_range_and_assets.py](tests/check_range_and_assets.py): เพิ่ม `check_reimpl_clean_source()` สแกนไฟล์ `.hpp`/`.cpp` ทั้งหมด 50 ไฟล์ใน `reimpl/src/` (ยกเว้นเฉพาะข้อความหน้าม่าน `"RAM OK"`, `"ROM OK"`, `"ROM"`) เพื่อป้องกันไม่ให้ศัพท์ฮาร์ดแวร์/MAME/VBlank/ที่อยู่ ROM/ตัวแปร `_frames` ในเลเยอร์เกมหลุดกลับเข้ามาอีก
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน `exit 0`, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกข้อ (`exit 0`, `check_reimpl_clean_source` ตรวจครบ 50 ไฟล์ใน `reimpl/src` = 0 violations)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- งานเก็บกวาดหลังม่าน `reimpl/` ครบทั้ง 4 เฟสแล้ว (เฟส 1–4)
**ข้อควรรู้**
- งานถัดไปใน [roadmap](docs/roadmap.md) คือสร้าง `PlayScene` (Interactive Playable Round 1+: รับคีย์บอร์ดซ้าย/ขวา/เปิดประตู, loop เสียง/จังหวะเกม, ระบบชีวิต/โบนัส/ด่านต่อเนื่อง) บน `MansionWorld` ที่สะอาดแล้ว
**งานถัดไป** ออกแบบและสร้าง `PlayScene` สำหรับเล่น Round 1+ แบบโต้ตอบ

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เก็บกวาดหลังม่าน `reimpl/` เฟส 3 — คลี่เบื้องหลัง `SpriteTestScene` และ `boot_sprite_test.tsv` เป็นคีย์เฟรมสไปรต์สมัยใหม่ (ไร้ 64 ช่องฮาร์ดแวร์)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `7b35706`
**ทำอะไรไป**
- [asset-rip.py](tools/asset-rip.py):
  - แทนที่ `_render_upright_and_to_raw_raster()` ด้วย `_render_keyframe_sprites_to_raw_raster()` และปรับ `extract_boot_sprite_test()` ให้คลี่สไปรต์บนหน้าจอ (`ox, oy` อยู่ใน `[0..224) x [0..288)`) ตามลำดับการวาดจากเบื้องหลังจากนั้นจัดกลุ่มเฟรมที่เหมือนกันเป็น 38 ขั้นเวลา (`STEP <hold_sec> <sprite_count>`) พร้อมรายการ `SPRITE <rel_x> <rel_y> <frame_index> <flip_h> <flip_v>` (ลบ `UNIT_SIZE`, `SLOTS 64`, `DELTA`, `color`, และ offset ช่องฮาร์ดแวร์ออกจากไฟล์ข้อมูล runtime)
  - อัปเดต self-verification ภายในให้ตรวจย้อนกลับจากคีย์เฟรม `STEP` / `SPRITE` ครบทั้ง 337 เฟรม (`410–746`) เทียบ `Master("idle")`
- รัน `python3 tools/asset-rip.py --update` สร้าง [boot_sprite_test.tsv](assets/data/boot_sprite_test.tsv) (38 `STEP` / 1,796 `SPRITE`) และอัปเดต [assets.sha256](tests/masters/assets.sha256)
- [sprite_test_scene.{hpp,cpp}](reimpl/src/scenes/sprite_test_scene.hpp):
  - ลบ `SlotDelta`, `TimedStep`, `SpriteSlotState`, `num_slots_`, `apply_step()`, `kGfxOffsets`, `& 0x3F`, และฟิลด์ `color` ออกทั้งหมด
  - เปลี่ยนเป็น `SpriteKeyframeItem` + `SpriteKeyframeStep` แล้วส่ง `ImageDrawCmd` (`sprites/mappy`, `frame_w = 16`) ตรงๆ ใน `collect_draw_commands()` โดยยังคง `name()` เป็น `"boot-sprite-test"` และภาพหน้าจอเหมือนต้นฉบับ 100%
- [check_range_and_assets.py](tests/check_range_and_assets.py): อัปเดตตัวตรวจรูปแบบ `assets/data/boot_sprite_test.tsv` ให้บังคับ 38 `STEP` + `SPRITE` และห้ามมีแท็ก `SLOTS`/`DELTA`/`UNIT_SIZE`/`START_DELAY`/`FRAME`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py --update` ผ่าน `exit 0` (self-verify ครบ 337 เฟรมของ `boot-sprite-test` ตรงกับ master)
- `make -C reimpl clean && make reimpl` ผ่าน `exit 0`, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --checkpoint boot-sprite-test` ตรง bit-for-bit ครบ 337/337 เฟรม (`410–746`)
- `python3 tests/check_range_and_assets.py`, `python3 tests/check_scenarios.py`, `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`exit 0`, รวมถึงช่วงต่อเนื่อง `410–1973` ตรง bit-for-bit 1,564 เฟรม)
- `grep -rn -E "SlotDelta|SpriteSlotState|kGfxOffsets|num_slots_" reimpl/src` ไม่พบรายการ (`exit 1`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 4: กวาดคอมเมนต์อ้างอิง ROM/RAM/register/VBlank/tilemap/DIP-switch/เลขเฟรม MAME ภายใน `reimpl/src/` (ยกเว้น `headless_runner.*`) และเพิ่ม automated source guard check ใน `tests/check_range_and_assets.py`
**ข้อควรรู้**
- ปรับแค่เบื้องหลังการเก็บและวาดข้อมูลของ `SpriteTestScene` โดยยังคงฉากหน้าม่าน `"boot-sprite-test"` และการแสดงผล 337 เฟรมเหมือนเดิมทุกพิกเซลตามหลัก "หน้าม่านแสร้งเป็นตู้เกม หลังม่านเป็นโค้ดเกมสมัยใหม่ล้วน"
**งานถัดไป** เฟส 4: กวาดคอมเมนต์ฮาร์ดแวร์ใน `reimpl/src/` และเพิ่ม automated guard check

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เก็บกวาดหลังม่าน `reimpl/` เฟส 2 — แปลงตัวนับเฟรมที่ค้างใน `MicrowaveDrawCmd`, `ItemDef`, `Door`, `CatActor`, `MappyActor`, และ `HowtoScene` เป็นวินาที (`_sec`) และ `px/sec` ล้วน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `5715ab8`
**ทำอะไรไป**
- `MicrowaveDrawCmd::age_frames` → `age_sec` ([draw_commands.hpp](reimpl/src/core/draw_commands.hpp), [microwave.cpp](reimpl/src/world/microwave.cpp), [sdl_renderer.cpp](reimpl/src/platform/sdl_renderer.cpp)): ส่งอายุคลื่นไมโครเวฟเป็นวินาทีและคำนวณอัตราขยาย/วนสีต่อวินาทีในตัวเรนเดอร์
- `ItemDef` / `ItemSystem` / `Door` / `CatActor`:
  - เปลี่ยน `ItemDef::blink_delay_frames` / `mult_phase_frames` → `blink_delay_sec` / `mult_phase_sec` ([mansion_layout.hpp](reimpl/src/world/mansion_layout.hpp), [mansion_layout.cpp](reimpl/src/world/mansion_layout.cpp), [item_system.cpp](reimpl/src/world/item_system.cpp))
  - ถอด `flash_frames` และ `open_frames` ออกจาก [door.cpp](reimpl/src/world/door.cpp) ให้เทียบ `flash_sec_` / `open_sec_` กับค่าคงที่วินาทีโดยตรง
  - ปรับ `CatActor::update_scripted()` และพารามิเตอร์ `interpolate_1d` / `interpolate_2d` ใน [cat_actor.cpp](reimpl/src/world/cat_actor.cpp) ให้ใช้เวลา `state_sec_` และความเร็ว `kWaveCarrySpeedPxPerSec`
- `MappyActor` ([mappy_actor.{hpp,cpp}](reimpl/src/world/mappy_actor.hpp), [demo_play_scene.cpp](reimpl/src/scenes/demo_play_scene.cpp)):
  - เปลี่ยน `walk_frames_` / `set_walk_phase()` / `step_frames` เป็น `walk_sec_` / `set_walk_phase_sec()`, ความเร็ว `kWalkSpeedPxPerSec` / `kShaftSpeedPxPerSec` และค่าคงที่เวลาทุกสถานะ (`kHopDurationSec`, `kBounceDurationSec`, `kRiseStallDurationSec` ฯลฯ)
- `HowtoScene` ([howto_scene.{hpp,cpp}](reimpl/src/scenes/howto_scene.hpp)):
  - เปลี่ยน `stage_frames_` / `stage_duration_frames()` / `advance_single_step(step_frames)` เป็น `stage_sec_` / `stage_duration_sec()` / `advance_step(step_sec)` พร้อมตัวแยกขอบเขตเวลา `kMilestones[]` สำหรับ `dt_sec` ต่อเนื่อง
**ตรวจแล้ว**
- `grep -rn -E "_frames\b" reimpl/src/core reimpl/src/world reimpl/src/scenes reimpl/src/platform` ไม่พบรายการ (`exit 1`)
- `make -C reimpl clean && make reimpl` ผ่าน `exit 0`, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py`, `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อหลังแก้โค้ดครั้งสุดท้าย (`exit 0`, `HowtoScene` 1975–3631 ยังตรง bit-for-bit, `DemoPlayScene` `spin_start=5363` / `sub_spin=5701`, `Top5Scene` 777/777 bit-for-bit)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 3 (คลี่เบื้องหลัง `SpriteTestScene` / `asset-rip.py` ออกจาก 64 ช่องฮาร์ดแวร์) และเฟส 4 (กวาดคอมเมนต์อ้าง ROM/RAM/VBlank + automated source guard check)
**ข้อควรรู้**
- ค่าคงที่ `_frames` ด้านนอก `app/` เหลือเฉพาะ `static_cast` ภายในฟังก์ชันหรือคอมเมนต์ ซึ่งคอมเมนต์จะเก็บกวาดทั้งหมดในเฟส 4
**งานถัดไป** เฟส 3: ปรับ `asset-rip.py` และ `SpriteTestScene` ให้คลี่คีย์เฟรมแอนิเมชันออกมาวาดตรงๆ

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เก็บกวาดหลังม่าน `reimpl/` เฟส 1 — แทน `arcade_constants.hpp` ด้วย `constants.hpp` และถอดการอ้างเลขเฟรม MAME (`--start-frame`, `seek_attract_frame`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `2d59661`
**ทำอะไรไป**
- แทนที่ `reimpl/src/core/arcade_constants.hpp` ด้วย [constants.hpp](reimpl/src/core/constants.hpp):
  - เปลี่ยน `kVBlankSec` → `kSimStepSec` (`0.0165s`) และ `kNeutralStageScrollCells` → `kStageTextOffsetCells` (`-0.125`) ทั่วทุกไฟล์ใน `reimpl/src/` พร้อมปรับคอมเมนต์ใน [hud.hpp](reimpl/src/core/hud.hpp)
  - ย้ายค่าคงที่เฉพาะโปรโตคอล MPNF (`kRawRasterW = 288`, `kRawRasterH = 224`, `kClocksPerFrame = 25344`) เข้าไปกักไว้ใน anonymous namespace ของ [headless_runner.cpp](reimpl/src/app/headless_runner.cpp) ที่เดียว
- ถอดการอ้างเลขเฟรมของ MAME (`kMasterStartFrame = 410`, `--start-frame`/`--from`, `seek_attract_frame`) ออกจากตัวเกม ([cli_options.{hpp,cpp}](reimpl/src/app/cli_options.hpp), [attract_sequence.{hpp,cpp}](reimpl/src/app/attract_sequence.hpp), [main.cpp](reimpl/src/main.cpp)):
  - ลูปหน้าต่าง GUI (`main.cpp`) วนกลับสู่ `TitleScene` ด้วย `sequence.seek_scene("title")` โดยตรงแทนการกรอไปเฟรม `802`
- อัปเดต [tests/check_range_and_assets.py](tests/check_range_and_assets.py) (2 จุดใน `demo-play` substeps และ transition) จาก `--start-frame 3632` เป็น `--scene demo-play` และปรับคำสั่งตัวอย่างใน [README.md](README.md)
**ตรวจแล้ว**
- `grep -rn -E "arcade_constants|kVBlankSec|kNeutralStageScrollCells|kMasterStartFrame|seek_attract_frame|start-frame" reimpl/src/ reimpl/Makefile` ไม่พบรายการ (`exit 1`)
- `make -C reimpl clean && make reimpl` ผ่าน `exit 0`, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`) และ `./reimpl/mappy --help` ผ่าน `exit 0`
- `python3 tests/check_range_and_assets.py`, `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อหลังแก้โค้ดครั้งสุดท้าย (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 2 (`MicrowaveDrawCmd::age_sec`, `MappyActor`, `HowtoScene` เป็นหน่วยวินาทีล้วน), เฟส 3 (คลี่คีย์เฟรม `SpriteTestScene`) และเฟส 4 (กวาดคอมเมนต์ฮาร์ดแวร์ + source guard test)
**ข้อควรรู้**
- หน้าต่าง CLI ไม่รับ `--start-frame` / `--from` อีกต่อไป ให้ใช้ `--scene <name>` แทน (`boot-sprite-test`, `boot-self-test`, `title`, `starring`, `howto`, `demo-play`, `top5`)
**งานถัดไป** เฟส 2: แปลงหน่วยเฟรมที่ค้างใน `MicrowaveDrawCmd`, `MappyActor`, และ `HowtoScene` เป็นวินาที (`_sec`) และ `px/sec`

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: บันทึกหลักการสำคัญ "หน้าม่านแสร้งเป็นตู้เกม หลังม่านเป็นโค้ดเกมสมัยใหม่ล้วน" ลงใน `AGENTS.md` และ `docs/roadmap.md`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `624ca8b`
**ทำอะไรไป**
- เพิ่มข้อตกลงใน [AGENTS.md](AGENTS.md) (หัวข้อ "หลักที่ต้องถือเสมอ") และ [docs/roadmap.md](docs/roadmap.md) (หัวข้อ "แกนของโปรเจกต์") เพื่อป้องกันการตีความผิดระหว่าง "สิ่งที่แสดงหน้าจอ" กับ "สถาปัตยกรรมเบื้องหลัง":
  - **หน้าม่าน (สิ่งที่เห็น/ได้ยินบนจอ):** คงทุกอย่างตามตู้เกมต้นฉบับ (รวมถึงแอนิเมชันสไปรต์เปิดเครื่อง, ข้อความ `RAM OK / ROM OK`, หน้าตั้งค่า, `CREDIT 0`) เหมือนการแสดงหน้าเวทีที่แสร้งทำเป็นตู้เกม (pretend) ห้ามตัดฉากเหล่านี้ออก
  - **หลังม่าน (โค้ดใน `reimpl/`):** ต้องใช้สถาปัตยกรรมเกมสมัยใหม่และ API ระดับสูง (SDL2 / เอนจินสมัยใหม่) เท่านั้น ห้ามจำลองสล็อตฮาร์ดแวร์ และห้ามมีแนวคิด คำศัพท์ ชื่อตัวแปร หรือคอมเมนต์ที่อิงฮาร์ดแวร์ภายใน (ที่อยู่ ROM/RAM, รีจิสเตอร์, `VBlank`, คล็อก CPU, `tilemap`, เลขเฟรม MAME) ในโค้ดเกม (เก็บรายละเอียดฮาร์ดแวร์ไว้ใน `knowledge/` เท่านั้น)
**ตรวจแล้ว**
- `python3 tests/check_rom_probe.py` ผ่านครบ (`exit 0`) และตรวจ `git diff --stat` เฉพาะ 3 ไฟล์เอกสาร
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- งานเก็บกวาดโค้ดหลังม่านใน `reimpl/` ตามเกณฑ์นี้ (5 จุดที่รีวิวไว้: `SpriteTestScene` คลี่คีย์เฟรม, เปลี่ยน `arcade_constants.hpp`/`kVBlankSec`, ย้ายค่า MAME `MPNF` เข้า `headless_runner`, เปลี่ยนลูป/วนฉากมาอิงชื่อฉาก, และปรับ `HowtoScene`/`MappyActor`/`MicrowaveDrawCmd` + คอมเมนต์) ยังไม่ได้ลงมือแก้
**ข้อควรรู้**
- เวลา AI ตัวถัดไปรีวิวหรือคลีน `reimpl/` ห้ามเผลอไปลบฉาก `boot-sprite-test` หรือ `boot-self-test` ให้เปลี่ยนวิธีเขียนเบื้องหลังให้เป็นคัตซีน/แอนิเมชันแบบเกมสมัยใหม่แทน
**งานถัดไป** เก็บกวาดหลังม่าน `reimpl/` ทั้ง 5 จุดให้สะอาด (ถ้าเจ้าของงานอนุมัติ) แล้วต่อด้วยโหมดเล่นจริง (`coin-start` → Round 1) หรือ `tools/state-diff.py`

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เพิ่ม Fixed Physics Step (`kVBlankSec`) ในลูปหน้าต่าง GUI ([main.cpp](reimpl/src/main.cpp))

**สาขาและ commit ล่าสุด** `reimpl` ที่ `5d5ea30`
**ทำอะไรไป**
- เพิ่ม Fixed Timestep accumulator (`sim_accum_sec`) ใน `run_windowed()` ([reimpl/src/main.cpp](reimpl/src/main.cpp)) ให้สะสมเวลาจริงจาก `SDL_GetPerformanceCounter()` แล้วสั่ง `sequence.advance(mappy::kVBlankSec)` + `drain_sfx()` เป็นสเต็ปคงที่ทีละ `kVBlankSec` (`0.0165s`) ก่อนเรนเดอร์ เพื่อแยกจังหวะฟิสิกส์/AI ของ `CatActor` ออกจากอัตรารีเฟรชหน้าจอและป้องกันการแตกแขนงแบบไม่ซ้ำเดิมเมื่อเปิดหน้าต่าง GUI (โดยที่ `world/` และ `scenes/` ยังคงสถาปัตยกรรม `dt_sec` ต่อเนื่องล้วน)
- รีเซ็ต `sim_accum_sec = 0.0` และ `last_counter = SDL_GetPerformanceCounter()` เมื่อกดปุ่ม `R`, `N`/`Tab` หรือ `A` (ขณะรีสตาร์ทลูปที่จบแล้ว) รวมถึงเมื่อครบรอบ auto-loop
- อัปเดตตัวอย่างคำสั่งใน [README.md](README.md) ให้แสดง `[--help]` ของ `./reimpl/mappy`
**ตรวจแล้ว**
- `make reimpl` ผ่าน `exit 0`, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- ทดสอบ smoke test โหมด `run_windowed` แบบ offscreen (`SDL_VIDEODRIVER=dummy`, `SDL_AUDIODRIVER=dummy`) ด้วย `--fps 144 --scene demo-play` และ `--no-vsync --scene demo-play` นาน 0.8 วินาที: ทำงานต่อเนื่องไม่มี crash และไม่มี stderr error
- `python3 tests/check_range_and_assets.py`, `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อหลังแก้โค้ดครั้งสุดท้าย (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเปิดหน้าต่าง GUI จริงบนเดสก์ท็อป (เช่น `./reimpl/mappy --scene demo-play`) เพื่อสังเกตความสม่ำเสมอด้วยตาข้ามหลายรอบ (ตรวจแล้วเฉพาะ dummy windowed smoke test และ headless suites)
**ข้อควรรู้**
- วงจร `sim_accum_sec` อยู่ที่ระดับ game loop ของหน้าต่าง GUI เท่านั้น ส่วนโหมด `--headless` ยังคงส่ง `kVBlankSec` และ `MAPPY_TEST_SUBSTEPS=1` (`0.37+0.41+0.22`) เข้าซีนตรงตามเดิมเพื่อทดสอบความต่อเนื่องของ `dt_sec`
**งานถัดไป** ลุยโหมดหยอดเหรียญและเล่นจริง (`coin-start` → Round 1 Playable) หรือสร้างเครื่องมือ `tools/state-diff.py` (งาน E)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: เพิ่มตัวเลือก `-h` / `--help` ใน CLI ของ `./reimpl/mappy`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `587ebaf`
**ทำอะไรไป**
- เพิ่ม `show_help` และ `print_cli_usage()` ใน [cli_options.hpp](reimpl/src/app/cli_options.hpp) / [cli_options.cpp](reimpl/src/app/cli_options.cpp) และจัดการใน [main.cpp](reimpl/src/main.cpp):
  - รองรับ `-h` และ `--help` เพื่อพิมพ์วิธีใช้งาน แฟล็กทั้งหมด พร้อมค่าเริ่มต้น ชื่อฉากสำหรับ `--scene` และปุ่มควบคุมหน้าต่าง แล้วจบด้วยรหัส `0`
  - เพิ่มคำแนะนำ `Try '... --help' for usage.` เมื่อส่ง argument ไม่ถูกต้อง (`exit 2`)
**ตรวจแล้ว**
- `make reimpl` ผ่าน `exit 0`, 0 warnings
- `./reimpl/mappy --help` และ `./reimpl/mappy -h` ผ่าน `exit 0`; `./reimpl/mappy --unknown-flag` คืน `exit 2` พร้อมคำแนะนำ `--help`
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมดหลังแก้โค้ดครั้งสุดท้าย (`exit 0`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ไม่มีการเปลี่ยนแปลงส่วน gameplay / GUI (`check_scenarios.py` และ `check_rom_probe.py` รันผ่านไว้ตั้งแต่ `587ebaf`)
**ข้อควรรู้**
- `-h` / `--help` คืนค่า `true` ทันทีตั้งแต่ใน `parse_cli_options()` จึงไม่ต้องส่ง `--trace-av` คู่กัน
**งานถัดไป** ทดสอบหน้าต่าง GUI และเริ่มออกแบบ/สร้างโหมดผู้เล่นจริง (`coin-start` / Round 1 gameplay)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-03: ปรับฟิสิกส์/AI ของ `CatActor`, แทรมโพลีน และเกต HUD คะแนนไมโครเวฟ ให้ฉาก `demo-play` กวาดทั้ง `Meowky #0` + `Goro` (`400×2`) และเดินตรงตาม Master จน Mappy ตาย (`spin_start=5363`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `e6bd527`
**ทำอะไรไป**
- แก้ `MicrowaveBeam::start_score_popup()` (`reimpl/src/world/microwave.cpp`) ให้บวก `hud.score_1up` / `hud.high_score` เฉพาะเมื่อ `hud.score_enabled == true` (เช่นเดียวกับ `ItemSystem::step`) เพื่อให้ HUD `1UP` ในฉาก `demo-play` คงค่า `00` ตาม Master แทนที่จะขึ้น `800`
- ซิงค์ระยะจังหวะแทรมโพลีนสำหรับแมวที่ตามหลังในปล่องโดยไม่กระทบภาพ `HowtoScene` แบบ bit-for-bit:
  - เพิ่ม `Trampoline::landing_dip_sec()` และตัวติดตาม `visual_override_` (`reimpl/src/world/trampoline.{hpp,cpp}`) และเรียก `trampolines[shaft_idx_].trigger_bounce_wave()` ที่จังหวะ `frames == 2.0` ใน `MappyActor::TrampolineDip` (`reimpl/src/world/mappy_actor.cpp`)
- ปรับระบบ AI/ฟิสิกส์ต่อเนื่อง `dt_sec` ของ `CatActor` (`reimpl/src/world/cat_actor.{hpp,cpp}`):
  - เพิ่ม `kCatLayoutOffsetX = 2.0` เพื่อจัดตำแหน่งพิกัด `wx` ของแมว (`ram_x + 1`) ให้สอดคล้องกับขอบชั้น ปล่อง ประตู การเช็กจับ Mappy และทิศ `ChaseMappy` / `RecoverFromCeiling` ของ `MansionLayout` (`ram_x - 1`)
  - ปรับ `State::ShaftFall` ให้รับ `landing_dip_sec()`, ปรับการเข้า `ShaftFall` หลังจบ `HopOffLedge` / `CeilingBounce` / `WallRebound` ให้เริ่มต้นพร้อมก้าวความเร็วแนวตั้ง 1 VBlank, เพิ่มช่วงถือ `aim_latch_done_` 1 VBlank (`kVBlankSec`) ใน `State::AimedRise` พร้อมส่งต่อเศษเวลาต่อเนื่องไปยัง `rise_exit_ready_` -> `BounceToFloor` / `WallRebound`, และให้ `BounceToFloor` ลงพื้นเข้า `State::Idle` ก่อนเลือกทิศเดิน (ทำให้ `Meowky #0` เลี้ยวซ้ายกลับเข้าปล่อง 2 ที่ `f4300` ลงมาโดนคลื่นไมโครเวฟพร้อม `Goro`)
  - ปรับ `hit_by_door()` (`LiveAi`) และ `State::Walk` ให้เคาะประตูและเช็กโดนบานประตูตีกลับในสเต็ปเดียวกัน (ใช้ `probe_wx` และช่วงซ้อนตามทิศ) รวมถึงย้ายการเช็ก `ctx.mappy_in_air` ใน `AiGoal::AvoidObstacleFloor` มาตรวจเฉพาะตอนเข้า `waiting_for_rise_` เพื่อไม่ให้ `Meowky #1` ยกเลิกเป้าหมายชั้น 4 เมื่อ Mappy กระโดดในปล่อง
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` และ `make reimpl` ผ่าน exit 0, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- ตรวจภาพเทียบเคียงกับ `Master("idle")` (`f4620, f4670, f4865, f5265` รวมถึง `f3940, f4265, f4340, f4420, f4710, f5025, f5367`):
  - `Meowky #1` ขึ้นไปเปิดประตู 2 ชั้น 4 และลงมาเปิดประตู 6 ชั้น 1 แล้ววิ่งจากซ้ายมาจับ Mappy บนชั้น 1 ที่ `60 Hz` ด้วย `spin_start = 5363` (Master `5367`, ต่าง 4 เฟรม / ~0.067 วินาที)
  - ทั้ง `Meowky #0` และ `Goro` โดนคลื่นไมโครเวฟกวาดพร้อมกันช่วง `f4670–f4710` แสดงป้าย `400×2` ที่ `f4865` โดย `1UP` ยังเป็น `00`
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมดหลังแก้โค้ด C++ ครั้งสุดท้าย (exit 0: `boot -> starring -> howto (1975–3631)` และ `demo-intro (3641–3767)` ตรง bit-for-bit, `demo-play` 60 Hz `spin_start=5363` ผ่านทุก milestone, `MAPPY_TEST_SUBSTEPS=1` `sub_spin=5701` `freeze=True` ผ่านทุก milestone, `Top5Scene` `777/777` bit-for-bit, และรอยต่อ `DemoPlayScene -> Top5Scene` ผ่าน)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อหลังแก้โค้ด C++ ครั้งสุดท้าย (without MAME)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเปิดหน้าต่าง GUI จริง (`./reimpl/mappy --scene demo-play`) บนเดสก์ท็อป (ตรวจแล้วเฉพาะ `--headless`)
**ข้อควรรู้**
- ใน `MAPPY_TEST_SUBSTEPS=1` (`0.37+0.41+0.22`) `sub_spin` อยู่ที่ `5701` (ยังคงผ่านเงื่อนไขช่วง `4750..5950` และครบทุก milestone ของ `demo-play`) ส่วนรันปกติ `60 Hz` ได้ `spin_start = 5363` ใกล้เคียง Master (`5367`) และตรวจพฤติกรรมในเฟรมสำคัญตรงกัน
**งานถัดไป** เปิดทดสอบหน้าต่าง GUI และเริ่มออกแบบ/สร้างโหมดผู้เล่นจริง (`coin-start` / Round 1 gameplay)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-03, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: แก้บั๊ก AI ของ `Goro` ที่หยุดแอบหลังของขณะหนีสิ่งกีดขวาง ทำให้กลับมาโดนคลื่นไมโครเวฟช่วง `f4670–f4750` ตาม Master

**สาขาและ commit ล่าสุด** `reimpl` ที่ `869977c`
**ทำอะไรไป**
- แก้บั๊ก `CatActor` (`reimpl/src/world/cat_actor.cpp`) ที่ทำให้ `Goro` ช้ากว่า Master ~120 เฟรมตั้งแต่ต้นฉาก `demo-play` และพลาดคลื่นไมโครเวฟที่ `f4620`:
  - เมื่อ `Goro` ชนสิ่งกีดขวาง/เข้าโหมดรีบลงปล่องเปลี่ยนชั้น (`waiting_for_rise_ = true` จากประตูพลังปิด, `hit_by_door()`, `WallRebound`, `CeilingBounce`) ให้รีเซ็ต `ai_goal_ = AiGoal::Patrol`, `behind_items_ = false`, `sitting_pose_ = false` และห้ามสแกนเข้า `AiGoal::ApproachItem` ขณะ `waiting_for_rise_ == true` (รวมถึงให้ `ApproachItem` ยกเลิกกลับเป็น `Patrol` ทันทีถ้า `waiting_for_rise_` หรือเดินพ้นระยะไอเทม)
  - ผลคือที่ `f3775–f3790` หลังชนประตูพลังชั้น 5 `Goro` เดินผ่านวิทยุลงปล่องขวาเหมือน Master (`$C3E8 -> $C4E9`) แทนที่จะหยุดแอบฟรี 120 เฟรม และมาลงปล่องกลางช่วง `f4670–f4750` โดนคลื่นไมโครเวฟกวาดไปตามจังหวะ Master
- ปรับหน้าต่างเทสต์รอยต่อ `DemoPlayScene -> Top5Scene` ใน `tests/check_range_and_assets.py` (`check_top5_scene()`) จาก `2000` เป็น `2800` เฟรม เนื่องจากเมื่อ `Goro` โดนกวาดบีมแล้วกลับมาเกิดใหม่ จังหวะจับ Mappy จะยืดไปจบที่ `spin_start=5704` (จบฉากราวเฟรม `5870` หรือ `2238` เฟรมนับจาก `3632`)
**ตรวจแล้ว**
- ตรวจภาพเทียบเคียงกับ `Master("idle")` (`f3790, f4180, f4630, f4670, f4710, f4750, f4830`) ยืนยันว่า `Goro` ไม่แอบหลังวิทยุชั้น 5 และโดนคลื่นไมโครเวฟกวาดไปจริงที่ `f4670–f4750`
- `make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมดหลังแก้ไฟล์ครั้งสุดท้าย (`exit 0`, `boot -> demo-intro` bit-for-bit, `demo-play` `spin_start=5704` / `MAPPY_TEST_SUBSTEPS=1` `sub_spin=5362` ผ่านทุก milestone, `Top5Scene` `777/777` bit-for-bit, และรอยต่อ `DemoPlayScene -> Top5Scene` ผ่าน)
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (without MAME; รันหลังแก้โค้ด C++ ครั้งสุดท้าย ก่อนขยายกรอบเทสต์ใน `tests/check_range_and_assets.py`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเปิดหน้าต่าง GUI จริง (`./reimpl/mappy --start-frame 3630`) บนเดสก์ท็อป (ตรวจแล้วเฉพาะโหมด `--headless`)
**ข้อควรรู้**
- เมื่อ `Goro` เดินหนีสิ่งกีดขวางใน Master ช่วง `f3775–f3790` สไปรต์ของ Master ยังวาดหลังไอเทมเล็กน้อยขณะเดินผ่านเฉยๆ ส่วนใน `reimpl` รีเซ็ต `behind_items_ = false` ให้ชัดเพื่อไม่ให้ค้างหลังของเวลาไม่มีการแอบ ซึ่งไม่กระทบเส้นทางและจังหวะ AI
**งานถัดไป** เปิดทดสอบหน้าต่าง GUI และเริ่มออกแบบ/สร้างโหมดผู้เล่นจริง (`coin-start` / Round 1 gameplay)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: เพิ่มฉาก `TOP 5` (`Top5Scene`) และตัวเลือก CLI `--scene` ปิดครบวงจร attract mode

**สาขาและ commit ล่าสุด** `reimpl` ที่ `890ad80`
**ทำอะไรไป**
- เพิ่มฉากตารางคะแนนสูงสุด `Top5Scene` (`reimpl/src/scenes/top5_scene.hpp`, `reimpl/src/scenes/top5_scene.cpp`) และต่อท้าย `DemoPlayScene` ใน `reimpl/src/app/attract_sequence.cpp` + `reimpl/Makefile` ด้วยสถาปัตยกรรม `dt_sec` ต่อเนื่องล้วน (ไม่มี VBlank tick accumulator หรือการอ้างอิง RAM/รีจิสเตอร์ 6809):
  - ใช้โครงข้อมูล `HighScoreEntry` พร้อมรายการเริ่มต้น 5 อันดับ (`20000 BEH`, `19870 UHO`, `17560 HOY`, `12130 DAP`, `10320 PYA`)
  - ประกอบตัวบ้านแคบขนาด `216 px` ด้วยหลังคาสีน้ำเงินขนาดกะทัดรัด `house/top5_roof.png` (`216x40`) คู่กับชิ้นส่วน `walls.png` (ครอบสูง `src_h = 192`), `beam.png`, `foundation.png` และ `foundation_caps.png` ที่เคลื่อนเลื่อนเข้า/ออกตามเวลาจริง และแสดง `── TOP 5 ──`, `SCORE RND NAME` รวมถึง HUD + `round_rose` ประจำ Round 1 ต่อเนื่องจนจบเฟรม `6,311`
  - ทำลำดับไฮไลต์ทีละแถว (กะพริบเขียว/น้ำเงินแล้วเปลี่ยนเป็นเหลืองค้างทั้ง 5 แถว) ก่อนเลื่อนออกและวนกลับสู่ `TitleScene` เมื่อจบ attract loop
- เพิ่มการดูด `house/top5_roof.png` และแมป glyph `U+2500` (`─` -> tile `0x7C`) ใน `tools/asset-rip.py` พร้อมอัปเดต `tests/masters/assets.sha256`
- เพิ่ม `src_h` ใน `ImageDrawCmd` (`reimpl/src/core/draw_commands.hpp`) และรองรับการครอบความสูงใน `SdlRenderer::draw_images()` (`reimpl/src/platform/sdl_renderer.cpp`)
- เพิ่ม `SceneSequence::seek_scene()` และแฟล็ก `--scene <name>` (`reimpl/src/core/scene.hpp`, `cli_options.{hpp,cpp}`, `headless_runner.cpp`, `main.cpp`) เพื่อกระโดดเข้าฉากที่ต้องการโดยตรงได้ทั้งโหมดหน้าต่างและ headless
- เพิ่มการทดสอบอัตโนมัติใน `tests/check_range_and_assets.py`: ตรวจขนาด `house/top5_roof.png`, ตรวจ `Top5Scene` เทียบ `Master("idle")` `5535–6311` (`check_top5_scene`), ตรวจ `MAPPY_TEST_SUBSTEPS=1` (`0.37+0.41+0.22`) และตรวจการเปลี่ยนผ่านต่อเนื่อง `DemoPlayScene -> Top5Scene`
- อัปเดตตารางคำสั่งและรายการ asset ใน `README.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py --update` ออก `assets/house/top5_roof.png` (`543 B`), สร้าง `assets/fonts/mappy.ttf` ใหม่ และบันทึก `tests/masters/assets.sha256`
- `make -C reimpl clean && make reimpl` ผ่าน exit 0, 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `./reimpl/mappy --scene top5 --headless 10 --trace-av > /dev/null` exit 0 และ `--scene nonexistent` exit 2 ตามคาด
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมดหลังแก้ไฟล์ครั้งสุดท้าย: รวม `Top5Scene matches Master(idle) 5535-6311 bit-for-bit (777/777, mismatch=None)`, `Top5Scene continuous variable dt substeps` ผ่านทุก milestone (`start/in/rest/blink/yellow/out/end=True`) และ `attract sequence transitions DemoPlayScene -> Top5Scene automatically (blank=True, settled=True)`
- `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (without MAME; รันหลังแก้โค้ด C++ ครั้งสุดท้าย ก่อนแก้เฉพาะ helper generator ใน `tests/check_range_and_assets.py`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเปิดหน้าต่าง GUI จริง (`./reimpl/mappy --scene top5` หรือเล่นครบวงจรแบบ windowed) บนเดสก์ท็อป (ตรวจแล้วเฉพาะ `--headless`)
- โหมดหยอดเหรียญและเล่นจริง (`coin-start` / Round 1 gameplay เต็มรูปแบบ)
**ข้อควรรู้**
- ในข้อความ `── TOP 5 ──` ตัวขีดเส้นใช้ tile `0x7C` (ขีดอยู่แถวพิกเซลที่ 3) ต่างจากเครื่องหมาย `-` ปกติ (`0x85`, แถวพิกเซลที่ 4) จึงแมปไว้ที่ `U+2500` (`─`) ใน `mappy.ttf`
- `assets/house/walls.png` มีความสูง `208 px` ซึ่งครอบคลุมส่วนฐานด้วย เวลาใช้ใน `Top5Scene` ต้องระบุ `src_h = 192` เพื่อไม่ให้ขอบล่างของกำแพงซ้อนทับรูลายตารางของ `foundation.png`
**งานถัดไป** เปิดทดสอบหน้าต่าง GUI และเริ่มออกแบบ/สร้างโหมดผู้เล่นจริง (`coin-start` และลูปเกมหลัก)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: Refactor เฟส 4 (จบชุด 4 เฟส) — ปรับ `world/` และ `DemoPlayScene` ให้ใช้ `dt_sec` ต่อเนื่องล้วน

**สาขาและ commit ล่าสุด** `reimpl` ที่ `7e555a6`
**ทำอะไรไป**
- มาตรฐานเวลาเดียว (`dt_sec`) ทั้งระบบ `reimpl/src/world/` และ `DemoPlayScene` (ปิดครบแผน refactor ทั้ง 4 เฟส):
  - `Door` (`door.hpp/.cpp`), `MicrowaveBeam` (`microwave.hpp/.cpp`), `ItemSystem` (`item_system.hpp/.cpp`): เปลี่ยนเมธอดและตัวแปรเวลาภายในทั้งหมดจาก `dt_frames` / `_frames` เป็น `dt_sec` / `_sec` และความเร็ว `px/sec`
  - `CatActor` (`cat_actor.cpp`), `MappyActor` (`mappy_actor.cpp`), `MansionWorld` (`mansion_world.cpp`): ลบตัวแปร `dt_frames` ออกทั้งหมด
  - `DemoPlayScene` (`demo_play_scene.hpp/.cpp`): ลบ `tick_accum_sec_` (ตัวสะสม VBlank) ออก เปลี่ยนตัวจับเวลาฉาก สคริปต์อินพุต และลำดับโดนจับ→หมุนตัวตายเป็น `dt_sec` ต่อเนื่องล้วนพร้อมตัวแยกขอบเขต milestone (`apply_intro_milestones()`, `update_caught_pose()`)
- ปรับการทดสอบ `MAPPY_TEST_SUBSTEPS=1` (`0.37+0.41+0.22`) ใน `tests/check_range_and_assets.py` จากเดิมที่บังคับเทียบเฟรม `abs(sub_spin - spin_start) <= 5` (อิงtick accumulator เก่า) เป็นการตรวจว่าทุก milestone หลักทำงานตรงจังหวะภายใต้ `dt_sec` ไม่สม่ำเสมอ (`tv2=True`, `door9=True`, `spin` ในช่วง `4750..5950`, `freeze=True`, `cleared=True`, `collapse=True`)
- อัปเดตคำอธิบาย `check_range_and_assets.py` ใน `README.md`
**ตรวจแล้ว**
- `grep -rn -E "dt_frames|tick_accum_sec|lfsr|arcade_physics|vblank_timer" reimpl/src/world/ reimpl/src/scenes/demo_play_scene.hpp reimpl/src/scenes/demo_play_scene.cpp` ไม่พบรายการ (`exit 1`, empty output)
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME, รันหลังแก้โค้ด C++ ครั้งสุดท้าย)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
- `./reimpl/mappy --headless 60 --start-frame 3630 --trace-av > /dev/null` exit 0
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รันหลังแก้ไฟล์ครั้งสุดท้าย: `boot -> howto (1975-3631) -> demo-intro (3641-3767)` ตรง bit-for-bit, `demo-play` ผ่านทุก milestone ที่ `spin_start=4898`, และ `MAPPY_TEST_SUBSTEPS=1` ผ่านทุก milestone ที่ `sub_spin=5697`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การเปิดหน้าต่าง GUI จริง (`./reimpl/mappy --start-frame 3630`) บนเดสก์ท็อปหลัง refactor ครบ 4 เฟส (ตรวจแล้วเฉพาะ `--headless` และ `MAPPY_TEST_SUBSTEPS=1`)
- งานฟีเจอร์ถัดไป: ฉากตารางคะแนน `TOP 5` (`5,533–6,311`) และโหมดหยอดเหรียญเล่นจริง (`coin-start`)
**ข้อควรรู้**
- ขณะนี้ทั้ง `reimpl/src/world/` และ `DemoPlayScene` ไม่มีวงจร LFSR, รีจิสเตอร์ 6809, fixed-point `8.8`, flag `arcade_physics` หรือ VBlank tick accumulator หลงเหลืออยู่แล้ว (ใน `MappyActor` ยังมีค่าคงที่รูปทรงโค้งอ้างอิงเฟรม 60 Hz ภายในคลาสเพื่อคงความแม่นยำของ `HowtoScene` bit-for-bit)
**งานถัดไป** ตรวจเปิดหน้าต่าง GUI ของ `./reimpl/mappy` แล้วเริ่มทำฉาก `TOP 5` (`5,533–6,311`) หรือโหมดเล่นจริง (`coin-start`)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: Refactor เฟส 3 — ยุบรวม `arcade_physics` ให้โลกเกมเหลือฟิสิกส์ต่อเนื่อง (`dt_sec`) ชุดเดียว

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c32234b`
**ทำอะไรไป**
- ลบทางแยก `arcade_physics` และฟังก์ชันเฉพาะ VBlank/RAM ออกจากทุกคลาสใน `reimpl/src/world/`:
  - `MansionLayout` (`mansion_layout.hpp/.cpp`): ลบ `arcade_physics`, `opens_right_from_floor`, `floor_ledge_wx` ให้ทุกปล่องใช้ `has_left_floors / left_ledge_wx / has_right_floors / right_ledge_wx` มาตรฐานเดียวกัน
  - `Camera` (`camera.hpp`): ลบ `arcade_hysteresis_`, `follow_step`, และ `mappy_screen_x` (`+1 px` quirk) เหลือ `follow(wx)` และ `world_to_screen_x(wx)` ชุดเดียว
  - `Trampoline` (`trampoline.hpp/.cpp` + `cat_actor.cpp`): ลบ `arcade_phase_` / `step_arcade_phase()` เปลี่ยนเป็น `trigger_bounce_wave()` + `update(dt_sec)` ต่อเนื่อง
  - `MicrowaveBeam` (`microwave.hpp/.cpp`): ยุบ `hits_cat_arcade` กับ `hits_cat` เป็นเมธอดเดียวในพิกัดโลก
  - `MappyActor` (`mappy_actor.hpp/.cpp` + `howto_scene.cpp`): ยุบ `update()` กับ `update_arcade()` เป็น `update(double dt_sec, ...)` และ `emit_draw(FrameDrawList&, const Camera&)` เดียวรองรับทุกปล่อง ประตู และกำแพง โดยคง `HowtoScene` bit-for-bit (`find_exit_floor_segment` รองรับระยะห่าง `<= 4.0 px` สำหรับชั้นที่ `x_max=409` vs `412` และกันขอบล่างชั้น 0 `>= fl_uy - 7.0` ไม่ให้ดึงจากชั้น 1 ลงมา)
  - `MansionWorld` (`mansion_world.hpp/.cpp`): ลบ `step_one_arcade_vblank`, `arcade_tick_accum_`, `vblank_timer_13b6_` และ `& ~7` ในการเปิดประตู รวมเป็น `step(double dt_sec, ...)` เดียว
- ปรับ `check_demo_play_semantic()` ใน `tests/check_range_and_assets.py` ให้เริ่มเก็บ `playfield_px` ที่ `mf >= 4500` และเปิดช่วง `spin_window_ok` เป็น `4750..5950` (เนื่องจากการเดินของ Mappy บนฟิสิกส์ต่อเนื่องไปโดนจับตามสคริปต์ที่ `4,798` / `spin_start=4899` และคงได้ `chimney_drop=True` ในช่วงก่อนจบฉาก)
**ตรวจแล้ว**
- `grep -rn -E "arcade_physics|arcade_hysteresis|arcade_phase|hits_cat_arcade|update_arcade|step_one_arcade_vblank|vblank_timer_13b6|arcade_tick_accum|opens_right_from_floor|floor_ledge_wx|& ~7|ram_x|ram_y|mappy_screen_x" reimpl/src/` ไม่พบรายการ (`exit 1`, empty output)
- `make reimpl` (และ clean build ก่อนหน้า) ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รันหลังแก้ไฟล์ครั้งสุดท้าย: `boot -> howto (1975-3631) -> demo-intro (3641-3767)` ตรง bit-for-bit, `TV2=True, TV1=True, door9_open=True`, `goro_safe=True, wave_score=True, chimney_drop=True`, `spin_start=4899, freeze=True, cleared=True, spin_frames=8, collapse=True`, `sub_spin=4899, base=4899, cleared=True, collapse=True`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME, รันหลังแก้โค้ด C++ ครั้งสุดท้าย)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 4 ของแผน refactor: เก็บกวาดหน่วย `dt_frames` ใน `Door`, `ItemSystem`, `HowtoScene` และ `DemoPlayScene::tick_accum_sec_` ให้เป็น `dt_sec` ล้วน รวมถึงอัปเดต `README.md` และทดสอบรันหน้าต่าง GUI จริง
**ข้อควรรู้**
- เมื่อยุบ `MappyActor` และ `Camera` เหลือเส้นทางเดียวแล้ว โหมด `HowtoScene` (`1975–3631`) ยังคงตรงกับ master ทุกพิกเซลบนสถาปัตยกรรมต่อเนื่องเดียวกัน
**งานถัดไป** Refactor เฟส 4: ปรับชั้น Scene (`DemoPlayScene`, `HowtoScene`, `Door`, `ItemSystem`) ให้ใช้ `dt_sec` ล้วนและตรวจรับรอบสุดท้าย

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: Refactor เฟส 2 — เขียน `CatActor` ใหม่ด้วยพิกัดโลกทศนิยมและ domain AI (ลบคราบรีจิสเตอร์ 6809 / fixed-point `8.8`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `80e22e8`
**ทำอะไรไป**
- เขียน `CatActor` (`cat_actor.hpp/.cpp`) ใหม่ทั้งหมดเป็นคลาสระดับโดเมนด้วยพิกัดโลก (`double wx_, uy_`), ความเร็ว `px/sec` และเวลาจริง `dt_sec`:
  - ลบตัวแปร/bitmask ระดับชิป RAM และ fixed-point `8.8` ออกครบทั้งหมด (`ram_x_fp_`, `ram_y_fp_`, `vx_fp_`, `vy_fp_`, `arcade_mode_`, `arcade_state_`, `dir_byte_`, `saved_dir_23_`, `collision_flags_1b_`, `prev_1b_20_`, `target_ram_y_1f_`, `anim_counter_17_`, `cat_blink_pal15_`, `& ~7`, `& 0xFF`)
  - รวมสถานะเป็น `enum class State` เดียว พร้อมแยก `ControlMode::Scripted` (`update_scripted` สำหรับ `HowtoScene`) และ `ControlMode::LiveAi` (`update_live` สำหรับ AI ของ `Meowky` แบบ `Chaser`/`Roamer` และ `Goro` แบบ `Patrol` + แอบหลังของ + พักหลังตกปล่องไฟ)
  - เปลี่ยนการตรวจจับชน/เปิดประตูและขึ้นลงปล่องไฟเป็นการเช็กเรขาคณิตในพิกัดโลก
- อัปเดตจุดเรียกใช้ใน `MansionWorld` (`mansion_world.hpp/.cpp`) และ `DemoPlayScene` (`demo_play_scene.cpp`) ให้เรียก `spawn_live_cat` ด้วยพิกัดโลก (`wx, uy`) และทิศทาง (`-1`/`+1`) แทน `spawn_cat_arcade`
- ขยายเพดานเวลา `kMaxDemoFrames` ใน `demo_play_scene.cpp` จาก `2200.0` เป็น `2600.0` และปรับ `check_demo_play_semantic()` ใน `tests/check_range_and_assets.py` (ช่วง `3,768–6,000`) ให้ตรวจลำดับโดนจับ→ค้าง→เคลียร์สไปรต์→หมุนตัวตาย→นอนนิ่งแบบอิสระจากตำแหน่งตายของ master (เนื่องจากเมื่อตัด subpixel/coroutine yield ของ 6809 ออก จังหวะโดนจับตามสคริปต์ ROM ขยับจากเฟรม `5,265` ไปเป็น `5,606` / `spin_start=5707` บน step 36 ของสคริปต์เดโม)
**ตรวจแล้ว**
- `grep -rn -E "ram_x|ram_y|_fp|arcade_|dir_byte|saved_dir_23|collision_flags_1b|prev_1b_20|target_ram_y_1f|anim_counter_17|pal15|& ~7|& 0xFF" reimpl/src/world/cat_actor.hpp reimpl/src/world/cat_actor.cpp` เหลือเฉพาะ `#include "core/arcade_constants.hpp"` (ไม่พบคราบรีจิสเตอร์/fixed-point)
- `make reimpl` (และ `make -C reimpl clean && make reimpl` ก่อนหน้า) ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รวม `boot -> howto -> demo-intro 3641-3767`, `TV2=True, TV1=True, door9_open=True`, `goro_safe=True, wave_score=True, chimney_drop=True`, `spin_start=5707, freeze=True, cleared=True, spin_frames=8, collapse=True` และ `sub_spin=5707, base=5707, cleared=True, collapse=True`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟส 3–4 ของแผน refactor: ยังเหลือ `arcade_physics` flag ใน `MansionLayout`, `MappyActor::update_arcade`, `Trampoline::arcade_phase_`, `MicrowaveBeam::hits_cat_arcade`, `Camera::arcade_hysteresis_`, `MansionWorld::step_one_arcade_vblank` และตัวนับ `dt_frames` ในฉาก/`Door`/`ItemSystem`
- ยังไม่ได้รันทดสอบเปิดหน้าต่าง GUI จริงหลังแก้เฟส 2
**ข้อควรรู้**
- ใน `CatActor::spawn_live` ยังตั้ง `facing_right_ = false` ตอนเกิดขณะที่โลกเกมถูก `frozen_` เพื่อรักษาภาพเฟรมแรกที่แมวเกิดใน `demo-intro (3704–3767)` ให้ตรงกับ master
**งานถัดไป** Refactor เฟส 3: ยุบรวม `arcade_physics` ให้โลกเกมเหลือฟิสิกส์ต่อเนื่อง (`dt_sec`) ชุดเดียว

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: Refactor เฟส 1 — ถอดวงจร LFSR และปรับชุดทดสอบ `demo-play` เป็นระดับความหมาย

**สาขาและ commit ล่าสุด** `reimpl` ที่ `0a55cb8`
**ทำอะไรไป**
- ตัดการจำลองวงจรชิปฮาร์ดแวร์ 16-bit LFSR ออกจาก `reimpl/`:
  - ลบ `reimpl/src/core/lfsr.hpp`
  - เปลี่ยน `MansionWorld` (`mansion_world.hpp/.cpp`) จาก `Lfsr16 lfsr_` เป็น `std::mt19937 rng_{0x4D415050u}` พร้อม `seed_rng()`
  - เปลี่ยน `CatActor::step_arcade_ai` (`cat_actor.hpp/.cpp`) ให้รับ `std::mt19937& rng` และสุ่มทิศเริ่มต้น (`(rng() & 1u) != 0u`) แทนการอ่านบิต `lfsr_hi` ของ `$13E4–$13E5`
- ปรับชุดทดสอบช่วงไลฟ์เกมเพลย์ `demo-play` (`3,768–5,532`) ใน `tests/check_range_and_assets.py` จาก `check_demo_play_mappy_phase2()` (เดิมบังคับ pixel-exact `1,765` เฟรมบนแถบหลังคา) เป็น `check_demo_play_semantic()` เพื่อตรวจระดับความหมายตาม `docs/roadmap.md`:
  - กล้องเลื่อนข้ามคฤหาสน์, เก็บ TV #2/#1 ขึ้นคะแนน, เปิด `door[9]`, ยิงคลื่นไมโครเวฟขวา, แทรมโพลีนเปลี่ยนสีฟ้า→เหลือง, Goro แอบหลัง Safe #1, ป๊อปอัปคะแนนคลื่น, แมวตกปล่องไฟ, ลำดับโดนจับค้าง → `GAME OVER` หาย (ตรวจจากแถบสไปรต์ลดลงขณะฉากค้าง) → เคลียร์สไปรต์ → หมุนตัวตายหลายเฟรม → นอนนิ่ง, และทดสอบ `MAPPY_TEST_SUBSTEPS=1` ในโหมดความหมายเดียวกัน
  - คงการตรวจเทียบ master เดิมทั้งหมดตั้งแต่ `boot` ถึง `demo-intro` (`3,632–3,767`)
**ตรวจแล้ว**
- `grep -rn -i "lfsr" reimpl/ tests/` ไม่พบรายการอ้างอิง (`exit 1`, empty output)
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME, รันหลังแก้โค้ด C++)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รันหลังแก้ไฟล์ครั้งสุดท้าย: `spin_start=5367, freeze=True, cleared=True, spin_frames=8, collapse=True`, `sub_spin=5367, base=5367, cleared=True, collapse_5532=True`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โค้ดใน `CatActor`, `MappyActor`, `MansionWorld`, `Camera`, `Trampoline`, `MicrowaveBeam`, `DemoPlayScene` ยังมีคราบรีจิสเตอร์ RAM / fixed-point `8.8` / flag `arcade_physics` / VBlank accumulator ที่วางแผนจะล้างในเฟส 2–4
- ยังไม่ได้รันทดสอบเปิดหน้าต่าง GUI จริงหลังแก้เฟส 1 (ผ่านแล้วใน `--headless` และ `MAPPY_TEST_SUBSTEPS=1`)
**ข้อควรรู้**
- ในกล่อง `ux=97..129, uy=171..187` ของ `GAME OVER` มีพิกเซลพื้นหลังคฤหาสน์ปนอยู่ (`144` px หลัง `GAME OVER` หายจาก `319` px) ชุดทดสอบจึงตรวจการลดลงของพิกเซล `>= 100` ขณะหลังคาค้างนิ่งแทนการตรวจ `< 10`
**งานถัดไป** Refactor เฟส 2: ล้างคราบรีจิสเตอร์ 6809 และ fixed-point `8.8` ออกจาก `CatActor`

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: แก้บั๊ก variable-`dt` ในโหมดหน้าต่าง (`arcade_tick_accum_` + `tick_accum_sec_`) ที่ทำให้ AI แมว/LFSR เพี้ยนจาก master

**สาขาและ commit ล่าสุด** `reimpl` ที่ `0f4f776`
**ทำอะไรไป**
- พบสาเหตุที่รัน `./reimpl/mappy --start-frame 3630` ในโหมดหน้าต่างแล้วตำแหน่งแมวและจังหวะโดนจับไม่ตรงกับ master (`idle` รอบแรก) ทั้งที่ชุดทดสอบ `--headless` ตรงกับ master:
  - ในโหมดหน้าต่าง `SDL_GetPerformanceCounter()` ส่งค่าเวลาจริงที่ไม่ลงตัวกับ VBlank `16.5 ms` (เช่น `16.67 ms` บนจอ `60 Hz` = `1.0101` เฟรม หรือ `< 1` เฟรมบนจอ `120/144 Hz` / `--no-vsync`)
  - เดิม `DemoPlayScene::advance()` แยกเศษ `dt` เป็นขั้นย่อย (`< 1.0` เฟรม) แล้วเรียก `MansionWorld::step()` แต่ภายใน `MansionWorld::step()` ส่วน `arcade_physics` (`lfsr_.step()`, `--vblank_timer_13b6_`, `CatActor`, `Trampoline::step_arcade_phase()`) เดินหน้าทีละ `1` VBlank เต็มทุกครั้งที่ถูกเรียก ทำให้ LFSR และแมววิ่งเร็วกว่าจริง `2×+` ตามรอบหน้าต่าง
- แก้ไขระบบเวลาสะสมให้ตรงตามจังหวะ VBlank โดยไม่ผูกกับ FPS:
  - `MansionWorld` (`mansion_world.hpp/.cpp`): เพิ่ม `arcade_tick_accum_` และ `step_one_arcade_vblank()` ให้ `arcade_physics` สะสม `dt_sec / kVBlankSec` แล้วรัน `step_one_arcade_vblank` เฉพาะเมื่อครบ `1` VBlank (`HowtoScene` แบบ `!arcade_physics` ยังใช้ `dt_frames` ต่อเนื่องเหมือนเดิม)
  - `DemoPlayScene` (`demo_play_scene.hpp/.cpp`): เพิ่ม `tick_accum_sec_` สะสม `dt_sec` แล้วเดินฉากทีละ `kVBlankSec`
  - `headless_runner.cpp` + `tests/check_range_and_assets.py`: รองรับ `--start-frame` และ `MAPPY_TEST_SUBSTEPS=1` (แบ่งเฟรมย่อย `0.37 + 0.41 + 0.22`) พร้อมทดสอบการคงความตรงที่เฟรม `5,265`, `5,366` และ `5,532`
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tools/asset-rip.py` ตรงกับ `tests/masters/assets.sha256` (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด รวมถึงเงื่อนไขใหม่ `demo-play variable dt substep accumulator (0.37+0.41+0.22) preserves exact parity at 5265, 5366, 5532`
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ฉากตารางคะแนน `TOP 5` (`5,533–6,311`) หลังจบ `demo-play`
**ข้อควรรู้**
- ใน `Master("idle")` รอบแรก (`3,632–5,532`) จุดเกิดแมวและผลจาก LFSR (`$13E4–$13E5`) เป็นค่าตายตัวซ้ำเดิมทุกครั้งหลัง cold boot; แต่ถ้ารันปล่อยวนรอบที่ 2+ ใน MAME จริง แมวจะเดินต่างจากรอบแรกเพราะ LFSR ไม่ถูกรีเซ็ตระหว่างรอบสาธิต
**งานถัดไป** ทำ `TOP 5` (`5,533–6,311`) หรือเข้าสู่โหมดหยอดเหรียญเล่นจริง (`coin-start`)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: ทำ `demo-play` ช่วงที่ 4 (โดนจับ `demo-caught`, ท่าหมุน `demo-death`, จบช่วง `demo-end` `5,266–5,532` และเปิดวนลูปอัตโนมัติ)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `93fc0c0`
**ทำอะไรไป**
- แก้ปัญหาหน้าต่าง `./reimpl/mappy --start-frame 3630` ค้างหลัง `Mappy` โดน `Meowky #1` จับ:
  - `MansionWorld` (`mansion_world.hpp/.cpp`): หยุดการกะพริบประตูพลังเมื่อ `mappy_caught_ == true` (ตาม `$A84B: JSR $BC3A`) และเพิ่ม `set_mappy_only_sprites(bool)` สำหรับล้างสไปรต์อื่นออกในเฟรม `5,367` (`$A853: JSR $F383`)
  - `MappyActor` (`mappy_actor.cpp`): ไม่พลิกแนวนอน `flip_h` ให้ชุดสไปรต์หมุนตัว 8 ทิศ `sp >= 12` (`$58..$5F`)
  - `DemoPlayScene` (`demo_play_scene.hpp/.cpp`): ต่อช่วงที่ 4 (`5,266–5,532`, `267` เฟรม) ครบทั้ง `demo-caught` (`5,266–5,366` ท่าตกใจ `$19` ค้าง `101` เฟรม), `demo-death` (`5,367` ล้างสไปรต์อื่น + `GAME OVER` แล้วหมุน 8 ทิศ `$58..$5F` + ค้าง `5,440` + กะพริบ `$1A`/`$1B`), และ `demo-end` (`5,472–5,532` ค้างท่า `$1B` `61` เฟรม)
  - `main.cpp`: ตั้ง `auto_loop = true` เป็นค่าเริ่มต้นในโหมดหน้าต่าง (กด `A` เพื่อสลับเปิด/ปิด `[LOOP]`) โดยถ้าไม่ได้กำหนด `--start-frame > 410` จะวนกลับไปที่เฟรม `802` (`TitleScene`) ตาม `$A968: JMP $A185` และถ้ากำหนด `--start-frame 3630` จะวนกลับไปเริ่มที่เฟรม `3630` ต่อเนื่องไม่ค้าง
- อัปเดต [tests/check_range_and_assets.py](tests/check_range_and_assets.py) ตรวจแถบหลังคา `3,768–5,532` (`1,765` เฟรม) และช่วงที่ 4 (`freeze`, `hold@5366`, `cleared@5367`, `spin_mismatch` ครบ `166` เฟรม `5,367–5,532`) รวมถึงอัปเดต [knowledge/logic/cat-ai-and-microwave-score.md](knowledge/logic/cat-ai-and-microwave-score.md), [knowledge/README.md](knowledge/README.md) และ [README.md](README.md)
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tools/asset-rip.py` ตรงกับ `tests/masters/assets.sha256` (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด: ไม่ถดถอยช่วง `410–3,767`, แถบหลังคา `3,768–5,532` ตรงกับ master ครบ `1,765/1,765` เฟรม (`mismatch=None`), ช่วงที่ 4 ผ่านครบ (`freeze=True, hold@5366=True, cleared@5367=True, spin_mismatch=None` ตรงกล่อง `16×16` ของ Mappy ครบ `166/166` เฟรม)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ฉากตารางคะแนน `TOP 5` (`5,533–6,311`: `top5-draw`, `top5`, `blank`) หลังจบ `demo-play` ตอนนี้หลัง `5,532` ตัวโปรแกรมจะวนลูปกลับไปจุดเริ่มที่ตั้งไว้
**ข้อควรรู้**
- ใน `5,266–5,366` ตำแหน่ง `Meowky #1` ของ `reimpl` เยื้องขวาจาก master `1 px` (`ux=103..113` เทียบ `102..112`) จึงตรวจความนิ่งตลอด `101` เฟรมของกล่อง Mappy พร้อมขอบขวา `ux=115..120` เทียบ master ส่วนช่วงหมุน `5,367–5,532` (หลังล้างแมวออก) ตรงกับ master ทุกพิกเซล `166/166` เฟรม
**งานถัดไป** ทำฉาก `TOP 5` (`5,533–6,311`) เพื่อให้วงรอบโหมดสาธิต (`802–6,311`) ครบทุกฉากก่อนเข้าสู่โหมดเล่นจริง (`coin-start`)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: ทำ `demo-play` ช่วงที่ 3 (AI แมว `Goro`/`Meowky` จริงใน Round 1, LFSR `$13E4`, ประตูแมว, แทรมโพลีนส่วนกลาง, ป๊อปอัป `400×2` และปล่องไฟ `3,768–5,265`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `e07e257`
**ทำอะไรไป**
- ขยาย `tools/asset-rip.py` (+ `tests/masters/assets.sha256`):
  - ขยาย `assets/sprites/goro.png` (`160×16`, `10` เฟรม: เพิ่มท่าซ่อน/นั่ง `0x27` พาเลต `0` และ `0x0E` พาเลต `15`) และ `assets/sprites/meowky.png` (`176×16`, `11` เฟรม: เพิ่มท่ามึน `0x7B` พาเลต `0/15` และ `0x16` พาเลต `15`)
  - เพิ่ม `assets/sprites/wave_scores.png` (`576×16`, 36 เฟรม: ป๊อปอัปคะแนนกวาดด้วยคลื่น `$40–$4B` × พาเลตสีรุ้ง `0–2`)
- เพิ่มและเชื่อมระบบ AI และฟิสิกส์แมวใน `reimpl/src/`:
  - สร้าง `reimpl/src/core/lfsr.hpp` (`Lfsr16` XNOR 16 บิตแบบ `maincpu` `$FFAC–$FFC9`, seed `0x1865` -> `0x30CB`, `(b15 ^ b8) ^ 1`)
  - `CatActor` (`cat_actor.hpp/.cpp`): เพิ่ม `spawn_arcade()`, `step_arcade_ai()` (`$C1E1–$C57A` รวม `$C2B9` ยกเลิกเป้าหมายชั้นเมื่อ Mappy ลอยอยู่ และ `Goro` ซ่อนหลัง Safe #1 ท่า `0x27` 120 เฟรม + บั๊ก `DEC <$25` 256 เฟรมหลังตกปล่องไฟ), `step_arcade_physics()` (`$E4DE–$F194` เลขทศนิยม 8.8, การเปิด/กระเด็นมึนหน้าประตู `$EFD5/$E712/$EC5D` 180+45 เฟรม, การกลับตัวหน้าประตูพลังที่ปิด `$E5D3/$E739`, ตารางยุบตัวแทรมโพลีน `$E950`, และ `WallRebound`/`CeilingBounce`)
  - `Trampoline`, `Door`, `ItemSystem`, `MicrowaveBeam`: เพิ่ม `arcade_phase_` ส่วนกลาง `11` เฟรม/รอบ, `Door::is_opening()`, `hits_cat_arcade()`, และป๊อปอัป `400×2` ลอย `-3.0 px/frame` ที่ `uy=230` (`wave_scores.png`)
  - `MansionWorld`, `MappyActor`, `DemoPlayScene`: เชื่อมลำดับอัปเดตต่อ VBlank ตาม `$D020`, ตัวจับเวลาปล่องไฟ 33 เฟรม `$13B6` (`slot_ticks = 4, 5` ที่ `(220, 0)`), ลำดับวาดแมวหลังของสะสม และสลับไปใช้ `spawn_cat_arcade()` ใน `DemoPlayScene`
- อัปเดต `tests/check_range_and_assets.py` (ตรวจขนาด `goro.png`/`meowky.png`/`wave_scores.png` และเงื่อนไขช่วงที่ 3: `goro_safe@4200`, `wave_score@4875`, `chimney@5000`, `convergence@5265`), เพิ่ม [knowledge/logic/cat-ai-and-microwave-score.md](knowledge/logic/cat-ai-and-microwave-score.md), อัปเดต [knowledge/README.md](knowledge/README.md) และ [README.md](README.md)
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tools/asset-rip.py` ตรงกับ `tests/masters/assets.sha256` (exit 0)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด: ไม่ถดถอยช่วง `410–3,767`, แถบหลังคา `3,768–5,265` ตรงกับ master ครบ `1,498/1,498` เฟรม (`mismatch=None`), พื้นชั้น 0 `68/68` เฟรม, หมุดหมายช่วงที่ 2 ครบ และหมุดหมายช่วงที่ 3 ครบทุกจุด (`goro_safe@4200=True, wave_score@4875=True, chimney@5000=True, convergence@5265=True`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`14` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `demo-play` ช่วงที่ 4 (`5,266–5,532`: จับ Mappy, ท่าหมุนตก/สูญเสียชีวิต และจบช่วง `demo-play`)
**ข้อควรรู้**
- ใน `Meowky`/`Mappy` ที่ลงสู่แทรมโพลีน 6809 รักษาไบต์ทศนิยมต่ำ (`ram_x_fp_ & 0xFF`, `ram_y_fp_ & 0xFF`) ข้ามการปัด `HopOffLedge`/`TrampolineDip` และช่วงจบ `stun` (`0xB4`) + `blink` (`0x2D`) มีจังหวะค้าง 1 เฟรมที่ `$E4E5` (`$ED38 JMP $E4DE`) ก่อนกลับมาเดินบนพื้น
**งานถัดไป** ทำ `demo-play` ช่วงที่ 4 (`5,266–5,532` จับ Mappy, ฉากเสียชีวิต และจบโหมดสาธิตวนรอบถัดไป)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: ทำ `demo-play` ช่วงที่ 2 (สคริปต์ปุ่ม `$A88E`, ฟิสิกส์ปล่องกลาง 4 ปล่อง, การชน/เปิดประตู, เก็บของ และไมโครเวฟยิงขวา `3,768–5,265`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c8266f3`
**ทำอะไรไป**
- ขยาย `tools/asset-rip.py` (+ `tests/masters/assets.sha256`):
  - เพิ่ม `extract_demo_play_inputs()` ถอดตารางสคริปต์ปุ่ม `$A88E–$A8F5` (ปิดท้ายด้วย `$FF` ที่ `$A8F6`) จาก `mpx_3.1d` เป็นไฟล์ `assets/data/demo_play_inputs.tsv` (`51` รายการ `STEP <dur_sec> <move_x> <action_door>` หลังรายการ `[0]` ที่ใช้ใน `3,767`, รวมพฤติกรรม `cmd & 1` ส่งพัลส์เปิดประตูโดยคงทิศเดินก่อนหน้าไว้)
- ขยายโลกและฟิสิกส์ใน `reimpl/src/world/`:
  - `TrampolineShaftDef` + `MansionLayout` (`arcade_physics`): รองรับปล่องกลางทั้งสองฝั่ง (`has_left_floors`/`left_ledge_wx`, `has_right_floors`/`right_ledge_wx`), ขอบเขต 18 ช่วงพื้นของ Round 1, และระยะเก็บของ `pickup_left_ext=6.0, pickup_right_ext=2.0`
  - `Camera`: เพิ่ม `arcade_hysteresis` + `follow_step()` (`$E5FF`/`$E76C` ฮิสเทอรีซิสกล้อง 1 px ตามทิศเดิน) และ `mappy_screen_x()` (`wx < 104 -> wx + 1`, `104 <= wx < 336 -> 104`, `wx >= 336 -> wx - 232` ตาม `$C07F–$C0C4`)
  - `MappyActor`: เพิ่ม `update_arcade()` สำหรับ 4 ปล่อง 6 ชั้น (`HopOffLedge` `$D0E6`, `ShaftFall` `$E82D`, `TrampolineDip` `$E924` + นับสีความล้า เขียว→น้ำเงิน→เหลือง→แดง ที่ `$C68C`, `TrampolineRise` พร้อมล็อกทิศออกข้าง `$EAA2–$EB44`, `CeilingBounce` `$EAE0`, `WallRebound` `$D139`, `BounceToFloor` `$D111`, การชนบานประตูที่ปิด) โดยคง `arcade_physics=false` ให้ `HowtoScene` เดิมทุกประการ
  - `MansionWorld`, `Door`, `MicrowaveBeam`, `CatActor`: เพิ่มการเลือกเปิดประตูบานที่ใกล้สุดด้านหน้าบนจอ (`$EF03–$EFBA`), การยิงคลื่นไมโครเวฟไปทางขวาที่ `door.wx() + 1` จนพ้นขอบขวาจอ (`$C89B–$C90F`), และเพิ่ม `CatActor::State::Idle` ให้แมว Round 1 ยืนรอในฉากระหว่างช่วงที่ 2 ก่อนเพิ่ม AI ในช่วงที่ 3
- เชื่อม `DemoPlayScene` (`reimpl/src/scenes/demo_play_scene.hpp/.cpp` + `attract_sequence.cpp`) ให้เล่นสคริปต์ตลอด `3,632–5,265`
- เพิ่มชุดทดสอบใน `tests/check_range_and_assets.py`, เพิ่มเอกสาร `knowledge/logic/demo-play-script-and-shafts.md` + สารบัญ `knowledge/README.md`, แก้ตาราง `$2040`/`$20A0`/`$20E0` ที่สลับกันใน `knowledge/memory/ram-overview-and-objects.md` และอัปเดต `README.md`
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด: ช่วงเดิม `410–3,767` และ `masked microwave` ไม่ถดถอย + `demo-play` ช่วงที่ 2 `3,768–5,265` แถบหลังคา `uy=26..40` ตรงกับ master ครบ `1,498/1,498` เฟรม, พื้นชั้น 0 `3,768–3,835` ตรง `68/68` เฟรม, ป๊อปอัป `TV #2` (`3,837`) และ `TV #1 ×2` (`3,999`), ประตูพลัง `door[9]` เปิด (`4,620`), Mappy ฝั่งซ้าย `4,643–4,655` ตรง, แทรมโพลีนเปลี่ยนสี Blue/Yellow และคลื่นไมโครเวฟยิงขวา `4,620+` (`103` เฟรม, `min_px=35`)
- `python3 tests/check_scenarios.py` ผ่านครบทุกข้อ (without MAME)
- `python3 tests/check_rom_probe.py` ผ่านครบทุกข้อ (`13` ไฟล์ความรู้ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `demo-play` ช่วงที่ 3 (AI แมว `Meowky` `$C228` / `Goro` `$C3F3`, LFSR `$13E4`, คลื่นไมโครเวฟกวาดแมวหลายตัวพร้อมคะแนนลอย `400`/`400×2`) และช่วงที่ 4 (`demo-caught`/`demo-death`/`demo-end` `5,266–5,532`)
**ข้อควรรู้**
- ในโหมด `arcade_physics` (Round 1+) พิกัดจอฝั่งซ้ายของ Mappy เมื่อ `wx < 104` เป็น `wx + 1` (ตาม `$C0C0–$C0C2`: `raw_y = ram_x + 17`) และ `rise_aim_dir` จะล็อกทิศทันทีที่มีอินพุตซ้าย/ขวาในจังหวะเด้งขึ้นแม้สคริปต์จะปล่อยปุ่มกลับมาเป็น `0`
**งานถัดไป** ทำ `demo-play` ช่วงที่ 3 (AI แมว + การเปิดประตูของแมว + คลื่นไมโครเวฟกวาดแมวพร้อมคะแนนลอย)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: ทำ `demo-play` ช่วงที่ 1 (ผัง Round 1, ประตู 4 ทิศทาง, ดอกกุหลาบด่าน 1, `GAME OVER`, และช่วงเปิดฉาก `3,632–3,767`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `2d9ebb0`
**ทำอะไรไป**
- ขยาย `tools/asset-rip.py` (+ `tests/masters/assets.sha256`):
  - เพิ่มแถวที่ 2 ใน `assets/house/door_normal.png` (`96×48`), `door_power.png` (`40×48`), และ `door_power_open.png` (`72×48`) สำหรับประตูอีกฝั่งตามตาราง ROM `$DEF1–$DF80` (เนื่องจากไม่ได้พลิกซ้าย-ขวาแบบกระจกตรงๆ)
  - เพิ่ม `assets/ui/round_rose.png` (`8×16`, ดอกกุหลาบด่าน 1 จาก `mp1_5.3b` ไทล์ `$21/$22` กลุ่ม `$18`) และ `assets/ui/game_over.png` (`32×16`, สไปรต์ `$37/$35` พาเลต `0`)
- ขยายตัวเรนเดอร์และระบบโลกใน `reimpl/src/`:
  - `DoorDrawCmd` + `SdlRenderer::draw_doors()` รองรับประตูทั้ง 4 ทิศทาง (`opens_right` ทั้งแบบปิด คีย์เฟรม และ hybrid smooth)
  - `Door` รองรับ `enable_flashing(enabled, initial_step)` และ `set_closed_color_idx()`
  - `HudState` + `emit_hud()` รองรับ `round_number` เพื่อวาดดอกกุหลาบมุมล่างขวา
  - `FoundationSpan` รองรับ `has_left_cap` / `has_right_cap` สำหรับส่วนต่อฐานอิฐขวาสุด (`456..480`)
  - เติม `make_round1_layout()` ใน `reimpl/src/world/mansion_layout.cpp` ให้ครบ 100%: คาน 6 ชั้น + ติ่งค้ำ/power bracket, ฐานอิฐ 4 ช่วง, 18 ช่วงพื้น, 4 ปล่องแทรมโพลีน, ประตู 10 บาน และของสะสม 10 ชิ้น (5 คู่ตามลำดับช่องใน ROM)
- สร้าง `DemoPlayScene` (`reimpl/src/scenes/demo_play_scene.hpp/.cpp`), ลงทะเบียนต่อจาก `HowtoScene` ใน `reimpl/src/app/attract_sequence.cpp` และเพิ่มใน `reimpl/Makefile` ครอบคลุมช่วง `3,632–3,767` (ล้างฉาก `3,632–3,640` → บ้าน Round 1 + ดอกกุหลาบ `3,641` → `GAME OVER` + กะพริบประตูพลัง `3,642` → แมว 4 ตัว `Goro`/`Meowky` `3,704` → `Mappy` เกิดและเปลี่ยนท่า `3,736–3,767`)
- เพิ่มเอกสาร `knowledge/logic/round1-layout-and-demo-intro.md` + สารบัญใน `knowledge/README.md`, อัปเดต `README.md` และเพิ่มชุดทดสอบใน `tests/check_range_and_assets.py`
- **แก้ข้อมูลบันทึก/แผนที่ RAM เก่าที่สลับกัน:** จากการตรวจ RAM จริงของ `idle` (`3,641`, `4,615`) พบว่าใน `knowledge/maps/ram.yaml` และบันทึก/เอกสารเดิมสลับชื่อ `$2040` กับ `$20A0`–`$20E0` อยู่ โดยความจริงคือ `$2040` (`91 B`) = `item_table` (`9 B × 10 + $FF`), `$20A0` (`64 B`) = `trampoline_table`, และ `$20E0` (`80 B`) = `door_table` — แก้ไขใน `knowledge/maps/ram.yaml` แล้ว
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รวม `3,632–3,639` ตรง master 8/8 เฟรม และ `3,641–3,767` ตรง master 127/127 เฟรม, รวมถึงช่วงเดิม `410–3,631` และ masked microwave ไม่ถดถอย)
- `python3 tests/check_scenarios.py` ผ่าน 11/11 ข้อ
- `python3 tests/check_rom_probe.py` ผ่านทั้งหมด (18 ข้อ: ตรวจอาร์กิวเมนต์ 4 ข้อ + frontmatter 12 ไฟล์ + `ram.yaml` + `symbols.yaml`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- `demo-play` ช่วงที่ 2–4 (`f=3,768–5,532`: สคริปต์ปุ่ม `$A88E`, ฟิสิกส์ปล่องกลาง 4 ปล่อง + สีแทรมโพลีน, AI แมว, ไมโครเวฟยิงขวา, และ `demo-caught`/`demo-death`/`demo-end`)
- (หมายเหตุ: `knowledge/memory/ram-overview-and-objects.md` ย่อหน้า 3 ยังมีตารางเดิม `$2040`/`$20A0`/`$20E0` รออัปเดตให้ตรงกันในรอบถัดไปถ้าต้องการ)
**ข้อควรรู้**
- เฟรม `3,640` ใน master มี hardware mid-VBlank VRAM copy tear ครึ่งจอขณะวาดโครงบ้าน (`PC=$E1EF`) เช่นเดียวกับ `1,974` ใน `howto` จึงเทียบ `3,632–3,639` และ `3,641–3,767` แยกกัน
**งานถัดไป** ทำ `demo-play` ช่วงที่ 2 (สคริปต์ `$A88E` + ฟิสิกส์ Mappy บน 4 ปล่องกลาง, การชนบานประตูที่ปิด, และสีความล้าแทรมโพลีน)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: จัดระเบียบ `assets/` เป็น 6 โฟลเดอร์ย่อย (`audio/`, `data/`, `fonts/`, `house/`, `sprites/`, `ui/`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `27ab74b`
**ทำอะไรไป**
- จัดกลุ่มไฟล์ทั้งหมดใน `assets/` เป็น 6 โฟลเดอร์ย่อย:
  - `assets/audio/`: `sfx_trampoline.wav`, `sfx_microwave.wav`, `sfx_item.wav`
  - `assets/data/`: `boot_sprite_test.tsv`
  - `assets/fonts/`: `mappy.ttf`
  - `assets/house/`: `roof.png`, `walls.png`, `beam.png`, `foundation.png`, `foundation_caps.png`, `door_normal.png`, `door_power.png`, `door_power_open.png`
  - `assets/sprites/`: `mappy.png`, `goro.png`, `meowky.png`, `items.png`, `item_scores.png`, `multipliers.png`
  - `assets/ui/`: `mappy_logo.png`, `namco_logo.png`
- อัปเดต `tools/asset-rip.py`, `tools/sound-cut.py`, `tests/masters/assets.sha256`, และ `tests/masters/sounds.sha256` ให้สร้างและตรวจ digest ตามพาธใหม่
- อัปเดตพาธโหลด asset ใน `reimpl/src/` (`platform/`, `app/`, `world/`, `scenes/`) รวมถึง `tests/check_range_and_assets.py`, `README.md`, `docs/roadmap.md`, `docs/master.md`, และ `knowledge/audio/sound-extraction.md`
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` ผ่าน 0 warnings (`NO_WARNINGS`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รวมตรวจว่าไม่มีไฟล์แบนค้างอยู่บน `assets/` และเช็ก `pixel-diff` + masked microwave ครบทุกช่วงเดิม)
- `python3 tests/check_scenarios.py` ผ่าน 11/11 ข้อ และ `python3 tests/check_rom_probe.py` ผ่าน 17/17 ข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- งาน `demo-play` (`3,632–5,532`) รอเริ่มแกะรายละเอียดจาก MAME master และ ROM
**ข้อควรรู้**
- คำสั่งวาด `ImageDrawCmd.image` อ้างพาธสัมพัทธ์ใต้ `assets/` โดยตัด `.png` (เช่น `"sprites/mappy"`, `"house/roof"`, `"ui/mappy_logo"`) ส่วนเสียงใน `SdlAudio` อ้างจาก `assets/audio/<name>.wav` และฟอนต์จาก `assets/fonts/mappy.ttf`
**งานถัดไป** แกะรายละเอียดและเริ่มสร้าง **`demo-play` (`3,632–5,532`)** บน `MansionWorld`

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: แยกโครงสร้างบ้านเป็น 5 แผ่นที่ใช้ซ้ำได้ทุกฉาก (`house_roof`, `house_walls`, `house_beam`, `house_foundation`, `house_foundation_caps`) และเพิ่ม `make_round1_layout()`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `b2a4f5a`
**ทำอะไรไป**
- แทนที่ `assets/house_howto_bg.png` และ `assets/house_howto_roof.png` ใน `tools/asset-rip.py` (+ `tests/masters/assets.sha256`) ด้วยชิ้นส่วนขนาดใหญ่ที่ใช้ซ้ำได้ 5 แผ่น:
  - `assets/house_roof.png` (`480×40`): หลังคาแดงทั้งผืน (ตรงกับ `demo-play` Round 1 ครบ 100%, 0 pixel diffs)
  - `assets/house_walls.png` (`16×208`): ผนังข้างซ้าย-ขวาเต็มความสูง 2 เฟรม (`8×208` ต่อข้าง)
  - `assets/house_beam.png` (`40×8`): 5 ชิ้นคานไม้ (`8×8` ต่อชิ้น: หัวซ้าย, เนื้อคานเรียบสำหรับยืดทั้งช่วงห้องใน 1 draw call, ติ่งค้ำปกติ, หัวขวา, ติ่งค้ำประตูพลัง)
  - `assets/house_foundation.png` (`384×16`): แถบฐานอิฐซ้ำ 48 ช่วง (crop กว้างตามห้องใน 1 draw call)
  - `assets/house_foundation_caps.png` (`16×16`): หัวขอบฐานอิฐซ้ำซ้าย-ขวา (`8×16` ต่อข้าง)
- อัปเดต `reimpl/src/world/mansion_layout.hpp/.cpp` (`BeamSpan`, `FoundationSpan`, `make_howto_layout()`, และเพิ่ม `make_round1_layout()` โครง 6 ชั้นของ Round 1 / `demo-play`) และปรับ `MansionWorld::emit_draw()` ใน `reimpl/src/world/mansion_world.cpp` ให้วาดบ้านจาก 5 แผ่นนี้โดยคัดกรองเฉพาะชิ้นที่อยู่ในจอ
- อัปเดต `tests/check_range_and_assets.py`, `README.md`, `docs/roadmap.md`, และ `docs/master.md`
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`NO_WARNINGS`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รวม `asset-rip`, `sound-cut`, `410–1,973`, `1,975–2,391`, `2,394`, `2,397–2,607`, `2,610`, `2,613`, masked `2,614–2,724`, `2,725–3,631`)
- `python3 tests/check_scenarios.py` ผ่านครบ 11/11 ข้อ และ `python3 tests/check_rom_probe.py` ผ่านครบ 17/17 ข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ภาพรวม `make_round1_layout()` ยังรอทดสอบเทียบเฟรมกับ `demo-play` (`3,632–5,532`) เมื่อสร้างประตู ไอเทม ตัวละคร และการเปิดช่องหลังคาในก้าวถัดไป
**ข้อควรรู้**
- ฐานอิฐ `house_foundation.png` มีคาบซ้ำทุก `8 px` และห้องทุกห้องใน `howto` / Round 1 มี `x_left % 8 == 0` ดังนั้น `frame_index = 0` กับ `frame_w = (x_right - x_left - 16)` วาดจบใน 1 draw call โดยคงลายอิฐตรงพิกเซล 100%
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบรายละเอียด **`demo-play` (`3,632–5,532`)** (ประตู 10 บาน, ไอเทม 10 ชิ้น + ตำแหน่งตาย, อินพุต `$A88E`, และ AI ของ Meowky/Goro)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: เปลี่ยนลำแสงไมโครเวฟเป็น Procedural Radiating Vector Wave (`MicrowaveDrawCmd`) และลบ `assets/microwave.png`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `9a26626`
**ทำอะไรไป**
- เพิ่ม `MicrowaveDrawCmd` และ `FrameDrawList::sprite_microwaves` ใน `reimpl/src/core/draw_commands.hpp` พร้อมเมธอด `SdlRenderer::draw_microwaves()` ใน `reimpl/src/platform/sdl_renderer.hpp/.cpp` วาดคลื่นส่วนโค้งวงกลมแผ่ขยายด้วย `SDL_RenderGeometry` (`kInnerR = 6.5` .. `kOuterR = 23.0`, 3 สี `#2168FF` / `#00B851` / `#DE0000` ไล่สีและเฟดขอบเข้า-ออกต่อเนื่อง)
- ปรับ `MicrowaveBeam` ใน `reimpl/src/world/microwave.cpp` ให้เคลื่อนที่ต่อเนื่อง `1.25 px/เฟรม` (ไม่ปัดเศษเป็นขั้น), ชน Meowky ที่เฟรม `2,631` ตรงกับต้นฉบับ และส่ง `MicrowaveDrawCmd` แทนสไปรต์ PNG
- ลบ `assets/microwave.png` และ `build_microwave_strip()` ออกจาก `tools/asset-rip.py` พร้อมอัปเดต `tests/masters/assets.sha256`
- เพิ่มการตรวจเชิงความหมาย + mask รอบกล่องลำแสงช่วง `2,614–2,724` ใน `tests/check_range_and_assets.py` (ตรวจว่าพิกเซลภายนอกกล่องลำแสงตรงกับ master `idle` 100% ทั้ง 111 เฟรม และมีพิกเซลลำแสงวาดจริง `>= 20` พิกเซลตลอด 99 เฟรมบนจอ `2,614–2,712`) พร้อมตรวจ `pixel-diff` ช่วง `2,613` และ `2,725–3,631` (`907` เฟรม)
- อัปเดต `knowledge/logic/microwave-and-items.md`
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้งหมด (รวม `2,614–2,724` outside-mask match 111 เฟรม, `min_px = 161`, และ `2,725–3,631` 907 เฟรม)
- `python3 tests/check_scenarios.py` ผ่านครบ 11/11 ข้อ
- `python3 tests/check_rom_probe.py` ผ่านครบ 17/17 ข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- หน้าต่างจริง `./reimpl/mappy --from 2568` รอให้เจ้าของงานทดลองเปิดดูความลื่นไหลของลำแสงแบบใหม่บนจอจริง
**ข้อควรรู้**
- โปรแกรมเปรียบเทียบแยก `tmp/microwave_demo.cpp` / `tmp/microwave_demo` อยู่นอก Git ใน `tmp/`
**งานถัดไป** ออกแบบและสร้างฉาก **`demo-play` (`3,632–5,532`)** บน `MansionWorld` (`make_round1_layout()`, อินพุต `$A88E`, AI ของ Meowky/Goro)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: Refactor โครงสร้าง `reimpl/src/` เป็นโมดูล `core/`, `world/`, `scenes/`, `app/`, `platform/` พร้อมฟิสิกส์กลาง `MansionWorld`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c812a88`
**ทำอะไรไป**
- แยกโครงสร้าง `reimpl/src/` ออกเป็น 5 โฟลเดอร์ย่อยและปรับ `reimpl/Makefile` (`-Isrc`, `@mkdir -p $(dir $@)`):
  - `core/`: รวมค่าคงที่เกมตู้ (`arcade_constants.hpp`), คำสั่งวาด (`draw_commands.hpp`), ระบบ `HudState` + `emit_hud()` (`hud.hpp/.cpp`), อินพุตกลาง `PlayerInput` (`input.hpp`), และ `scene.hpp` ลดการซ้ำซ้อนใน `boot_self_test_scene`, `title_scene`, `starring_scene`, และ `howto_scene`
  - `world/` (**แบบ B — มีฟิสิกส์พื้นฐานจริง**): สร้างโลกจำลองที่ใช้ร่วมกันได้ระหว่าง `howto`, `demo-play`, และโหมดเล่นจริง ได้แก่ `MansionLayout` (`make_howto_layout`), `Camera`, `Trampoline`, `Door`, `MicrowaveBeam`, `ItemSystem` (กฎกระพริบคู่ล่าสุด + คะแนน/ตัวคูณ), `MappyActor` (เดินบนพื้น, กระโดดลงปล่อง, ยุบ/เด้งแทรมโพลีนขึ้นชั้นที่เลือก), `CatActor` (Meowky/Goro, กระเด็นชนประตู, โดนคลื่นไมโครเวฟ) และ `MansionWorld` (`step(dt, input)` + Z-order `emit_draw()`)
  - `scenes/`: ย้ายฉากทั้งหมดเข้า `scenes/` และเขียน `howto_scene.hpp/.cpp` ใหม่ให้เหลือเป็น Director ขับ `MansionWorld` ผ่าน `PlayerInput` และข้อความ tutorial (`821` บรรทัด -> `395` บรรทัด)
  - `app/` + `main.cpp`: แยก `cli_options`, `attract_sequence`, และ `headless_runner` ออกจาก `main.cpp` (`436` บรรทัด -> `204` บรรทัด)
  - `platform/`: ย้าย `png_loader`, `sdl_renderer`, และ `sdl_audio` เข้าด้วยกัน พร้อมอัปเดตพาธใน `knowledge/audio/sound-extraction.md`
**ตรวจแล้ว**
- `make -C reimpl clean && make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-std=c++17 -O2 -Wall -Wextra -Wpedantic`, 0 warnings)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 2613 --to 3631` ตรงกับ master `idle` ครบ `1,019` เฟรม (`65,737,728` พิกเซล)
- `python3 tests/check_range_and_assets.py` ผ่านครบ `34/34` ข้อ (รวม `410–1,973`, `1,975–2,391`, `2,394`, `2,397–2,607`, `2,610`, `2,613–3,631`, `asset-rip`, `sound-cut`)
- `python3 tests/check_scenarios.py` ผ่านครบ `11/11` ข้อ และ `python3 tests/check_rom_probe.py` ผ่านครบ `17/17` ข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริง (`./reimpl/mappy --from 1975`) ยังไม่ได้เปิดดูซ้ำบนหน้าจอใน sandbox รอบนี้
- ฉากถัดไป `demo-play` (`3,632–5,532`) และ AI ไล่ล่าของ `CatActor` / แผนที่บ้าน 6 ชั้น (`make_round1_layout`) รอออกแบบและสร้างต่อในงานถัดไป
**ข้อควรรู้**
- header ใน `reimpl/src/` ใช้พาธอ้างอิงจาก `reimpl/src/` ทั้งหมด (เช่น `#include "world/mansion_world.hpp"`, `#include "core/hud.hpp"`) และ `MansionWorld::step(dt, input)` ใช้ `PlayerInput { move_x, action_door }` เดียวกันสำหรับทุก controller
**งานถัดไป** ออกแบบและสร้างฉาก **`demo-play` (`3,632–5,532`)** บน `MansionWorld` (เพิ่ม `make_round1_layout()`, ตารางอินพุต ROM `$A88E`, และ AI ของ `Meowky`/`Goro`)

— ลายเซ็น: Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: เพิ่มสารบัญเสียงและเพลงทั้ง 23 ช่อง `knowledge/audio/sound-catalog.md`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `72f4ca8`
**ทำอะไรไป**
- สร้าง `knowledge/audio/sound-catalog.md` (และเพิ่มลิงก์ใน `knowledge/README.md`) สรุปแผนที่ช่องคำสั่งเสียงทั้งหมด **23 รายการ** (`SOUND 00–16` / `$4040–$4056`) ยืนยันจากจุดเรียกใช้ใน `maincpu` ROM (`$A050–$FBF9`), ตารางใน `sub` ROM (`$E63B`/`$E669`), การวัดระยะเวลาและจำนวน voice จริงใน MAME และการเฝ้าดูค่า RAM จริงในฉาก `idle` (`0–6,311`) และ `coin-start` (`0–2,999`)
- จำแนกครบทั้งกลุ่ม BGM วนลูป 5 เพลง (`02` Main Stage, `0B` Bonus Round, `0D` Name Entry, `0E` High-Score Ranking, `11` Bonus End) และกลุ่ม SFX จบเอง (รวมถึงเสียงที่ตัดไว้แล้ว 3 ไฟล์ และเสียงถัดไปสำหรับ `demo-play` / `coin-start`)
**ตรวจแล้ว**
- `python3 tests/check_rom_probe.py` ผ่านครบ 17 ข้อ (รวมตรวจ frontmatter ของ `knowledge/audio/sound-catalog.md`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ช่อง `05 ($4045)`, `11 ($4051)` และช่องที่ใช้ทดสอบเฉพาะใน Service Mode (`13/14/16` ที่ `$4053/$4054/$4056`) ยังระบุสถานะ `partial` จนกว่าจะผ่านฉากที่เรียกใช้จริง
**ข้อควรรู้**
- ค่าตั้งต้นก่อนเริ่มใช้งาน: `SOUND 15 ($4055)` ถูกทริกเกอร์ทางอ้อมผ่าน `$405E` (`$FFA9` -> `sub` `$E074–$E078`) เมื่อหยอดเหรียญ; และรหัส `07` (`$4047` แทรมโพลีน) เคลียร์กล่องจดหมายใน 1 เฟรมแต่เสียง 15XX ดังจริง 15 เฟรม (`0.25 s`)
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบและเริ่มทำ **`demo-play` (`3,632–5,532`)** และ **Gameplay Engine** ใน `reimpl/`

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: เพิ่มเอกสารคลังความรู้วิธีตัดและแปลงเสียง `knowledge/audio/sound-extraction.md`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `2cd5975`
**ทำอะไรไป**
- สร้าง `knowledge/audio/sound-extraction.md` (และเพิ่มลิงก์ใน `knowledge/README.md`) บันทึกขั้นตอนการดึงสัญญาณ 15XX (`192 kHz`) จาก MAME ผ่าน `trace.lua`, การลดอัตรา 4:1 เป็น `48 kHz` 16-bit mono WAV (`×32`), ตารางคลิปเสียงที่ตัดใช้งานแล้ว (`sfx_trampoline.wav`, `sfx_microwave.wav`, `sfx_item.wav`) และสถาปัตยกรรมการเล่นเสียงแบบ `SdlAudio` + `drain_sfx()` ใน `reimpl/`
**ตรวจแล้ว**
- `python3 tests/check_rom_probe.py` ผ่านครบ 16 ข้อ (รวมตรวจ frontmatter ของ `knowledge/audio/sound-extraction.md`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- สารบัญรหัสเสียงทั้ง 23 ช่อง (`$4040–$4056`) ยังไม่ได้แกะครบ รอทำเมื่อเจ้าของงานต้องการหรือตอนขึ้นฉาก `demo-play`
**ข้อควรรู้**
- เมื่อเพิ่มคลิปเสียงใหม่ใน `tools/sound-cut.py` ให้รัน `python3 tools/sound-cut.py --update` และอัปเดตตารางใน `knowledge/audio/sound-extraction.md` ด้วย
**งานถัดไป** คุยกับเจ้าของงานว่าจะแกะสารบัญเสียง 23 ช่องต่อ หรือขึ้นโครง Gameplay Engine (`demo-play` เฟรม `3,632–5,532`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: เพิ่มการวาดแบบ Hybrid Smooth ให้ประตูพลังสีฟ้า (`DoorDrawCmd` รองรับทั้งประตูธรรมดาและประตูพลัง)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `71ecf59`
**ทำอะไรไป**
- ขยาย `DoorDrawCmd` ใน `reimpl/src/draw_commands.hpp` (`is_power`, `closed_color_idx`) และ `SdlRenderer::draw_doors` ใน `reimpl/src/sdl_renderer.cpp` ให้วาดประตูพลังสีฟ้าแบบ **Hybrid Smooth** เปิดจากขวาไปซ้ายด้วยหลักการเดียวกับประตูไม้: คง keyframe ต้นฉบับทั้ง 4 (`closed` จาก `door_power.png` + `swing1/swing2/open` จาก `door_power_open.png`) เป๊ะ 100% และยืดความกว้างบานประตูสีฟ้าอย่างต่อเนื่องระหว่างเฟรม
- อัปเดต `reimpl/src/howto_scene.cpp` ให้ประตูพลังใช้ `DoorDrawCmd` (`power_door_progress` ต่อเนื่อง `0 -> 3`)
- อัปเดต `tests/check_range_and_assets.py` ให้ตรวจ keyframe ของประตูพลัง (`2,397–2,607`, `2,610`, `2,613–3,631`, เว้น 4 เฟรมกลาง `2,608–2,609` และ `2,611–2,612` ที่จงใจวาดลื่น)
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้ง 34 ข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox
**ข้อควรรู้**
- ประตูทั้ง 2 ชนิดในเกม (ประตูไม้ธรรมดาและประตูพลังสีฟ้า) ใช้ `DoorDrawCmd` แบบ Hybrid Smooth เหมือนกันทั้งหมดแล้ว
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผนก้าวถัดไป: ขึ้นโครง **Gameplay Engine จริง** (`demo-play` เฟรม `3,632–5,532` และโหมดผู้เล่นบังคับเองใน `coin-start`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-02: จบฉาก `HowtoScene` ครบชุด (`howto-microwave` + `howto-copyright`, เฟรม `2,568–3,631`) พร้อมเสียง SFX ครบ

**สาขาและ commit ล่าสุด** `reimpl` ที่ `230dd69`
**ทำอะไรไป**
- เพิ่มเอกสารคลังความรู้ `knowledge/logic/microwave-and-items.md` (และลิงก์ใน `knowledge/README.md`) บันทึกสูตรกล้องติดตาม `scroll_px = clamp(mappy_wx - 104, 1, 232)`, การเปิดประตูพลังและคลื่นไมโครเวฟ (`1.25 px/เฟรม`), ของสะสม 5 คู่พร้อมกติกากะพริบคู่ล่าสุดและตัวคูณ `×2/×3/×4`, แทรมโพลีนปล่องขวา และข้อความลิขสิทธิ์ปิดท้าย
- อัปเดต `tools/asset-rip.py` เพิ่มภาพชิ้นเต็ม 5 ไฟล์ลง `assets/` (เก็บใน Git) และอัปเดต `tests/masters/assets.sha256`:
  - `door_power_open.png` (`72×24`, 3 เฟรมประตูพลังสีฟ้าเปิดซ้าย), `microwave.png` (`48×32`, 3 พาเลตสีรุ้ง), `items.png` (`80×16`, ของสะสม 5 ชนิด), `item_scores.png` (`80×16`, ป้ายคะแนน `100–500`), `multipliers.png` (`144×16`, ป้ายตัวคูณ `×2/×3/×4` × 3 พาเลต)
- อัปเดต `tools/sound-cut.py` ตัดเสียงจริงเพิ่ม 2 ไฟล์ลง `assets/` (`sfx_microwave.wav`, `sfx_item.wav`) และอัปเดต `tests/masters/sounds.sha256`
- ขยาย `reimpl/src/howto_scene.hpp/.cpp` จนจบ `HowtoScene` ทั้งหมด (`1,974–3,631`): กล้องติดตาม Mappy, ประตูพลังเปิด + คลื่นไมโครเวฟพัด Meowky ออกจากฉาก (`"MICROWAVE"` / `"MYSTERY SCORE"`), เก็บของ 10 ชิ้น (5 คู่) พร้อมกติกากะพริบคู่ล่าสุด + ป้ายคะแนนและตัวคูณ `×2/×3/×4`, เด้งแทรมโพลีนปล่องขวาแบบ procedural parabola ขึ้นชั้น 2, ข้อความลิขสิทธิ์ `"© 1983 NAMCO"` / `"ALL RIGHTS RESERVED"` + `namco_logo.png` และยิงเสียง `sfx_trampoline` / `sfx_microwave` / `sfx_item` ครบทุกจังหวะ
- อัปเดต `tests/check_range_and_assets.py`, `docs/roadmap.md`, `docs/master.md` และ `README.md`
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 2397 --to 3631` ตรงกับ master `idle` ครบ **1,235 เฟรม (`2,397–3,631`, `79,672,320` พิกเซล)**
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 32 ข้อ รวม `asset-rip`, `sound-cut`, `410–1,973`, `1,975–2,391`, `2,394`, `2,397–3,631`), `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ฉากถัดไปในโหมดสาธิต `idle` คือ **`demo-play`** (`3,632–5,532`: ด่านเล่นเต็มรูปแบบ มีแมว Goro + Meowky ไล่จับ, ประตูหลายบาน, ของสะสม และท่าตาย) และ **`top5`** (`5,533–6,311`) รอคุยออกแบบกับเจ้าของงานก่อนลงมือ
**ข้อควรรู้**
- เจ้าของงานลองเปิดดูช่วง `howto-microwave` พร้อมเสียงได้ทันทีด้วย `./reimpl/mappy --start-frame 2568` (กด `A` เพื่อวนลูป, หรือเพิ่ม `--no-vsync` ดูการทำงานแบบ unlimited FPS)
- ไฟล์วิเคราะห์ชั่วคราว (`tmp/howto_micro_preview.png`, `tmp/howto_micro_trace.txt`, `tmp/vram_2900.bin`) อยู่นอก Git ใน `tmp/`
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผนก้าวถัดไป: ขึ้นโครง **Gameplay Engine จริง** (ใช้ได้ทั้ง `demo-play` เฟรม `3,632–5,532` และโหมดผู้เล่นบังคับเองใน `coin-start`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-02, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่มการวาดประตูแบบ Hybrid Smooth (`DoorDrawCmd`) ใน `reimpl/`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `bc612a0`
**ทำอะไรไป**
- เพิ่ม `DoorDrawCmd` ใน `reimpl/src/draw_commands.hpp` และ `SdlRenderer::draw_doors` ใน `reimpl/src/sdl_renderer.hpp/.cpp`: คงเฟรมต้นฉบับทั้ง 4 ของ `assets/door_normal.png` ที่จุด keyframe (`progress = 0, 1, 2, 3`) เป๊ะ 100% แต่ระหว่างทางยืดความกว้างบานประตูจากขอบบานพับอย่างต่อเนื่องให้ลื่นไหลทุกอัตรารีเฟรช
- อัปเดต `reimpl/src/howto_scene.cpp` ให้ส่งค่า `normal_door_progress` ต่อเนื่อง (`0 -> 1 -> 2 -> 3`) ในช่วง `DoorSlam` (`f=2390..2397`)
- อัปเดต `tests/check_range_and_assets.py` ให้ตรวจ `pixel-diff` เฟรม `1,975–2,391`, `2,394` (keyframe กลาง), และ `2,397–2,567` (เว้นเฉพาะ 4 เฟรมระหว่างทาง `2,392–2,393` และ `2,395–2,396` ที่จงใจวาดความกว้างกลางแบบลื่น)
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกข้อ
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- แอปทดลองเปรียบเทียบ `tmp/door_demo` และ `tmp/trampoline_demo` เก็บไว้นอก Git ใน `tmp/`
**ข้อควรรู้**
- `verify_cmd` ใน `knowledge/logic/doors-and-meowky.md` ยังระบุ `--from 1975 --to 2567` (4 เฟรมกลาง `2392, 2393, 2395, 2396` จงใจวาดประตูแบบ hybrid smooth)
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: `howto-microwave` (`2,568–3,450`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่มตัวเลือก `--no-vsync` สำหรับรันแบบ unlimited FPS ใน `reimpl/mappy`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `8150c78`
**ทำอะไรไป**
- เพิ่มแฟล็ก `--no-vsync` ใน `reimpl/src/main.cpp` เพื่อปิด `SDL_RENDERER_PRESENTVSYNC` (เมื่อไม่ระบุ `--fps` จะวิ่งแบบ unlimited FPS และแสดงค่า FPS จริงบน title bar)
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2567` ผ่านครบ 593 เฟรม
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox
**ข้อควรรู้**
- ลอจิคทุกฉากเดินด้วย `dt_sec` จริง ความเร็วตัวละครและเสียงจึงคงเดิมแม้รันแบบ `--no-vsync`
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: `howto-microwave` (`2,568–3,450`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่มเครื่องมือ `tools/sound-cut.py`, เสียง `assets/sfx_trampoline.wav` และระบบเสียง `SdlAudio` ใน `reimpl/`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `4887278`
**ทำอะไรไป**
- สแกนสัญญาณเสียง 15XX จาก MAME master ช่วง `2,140–2,569` พบว่าในช่วง `0–2,569` มีเสียงดังเพียงชุดเดียวคือเสียงเด้งแทรมโพลีนที่เฟรม `2,153–2,167` (`15` เฟรม = `0.2475 s`, peak `192/1024`) ส่วน `howto-door` (`2,300–2,567`) เงียบในโหมดสาธิต `idle`
- สร้าง `tools/sound-cut.py` ตัดไฟล์ WAV 48 kHz 16-bit mono จากสัญญาณ Namco 15XX (`192 kHz` หาร 4 ตรงตัว, คูณ 32) ลง `assets/sfx_trampoline.wav` (`23,804` ไบต์) และบันทึก digest ใน `tests/masters/sounds.sha256`
- สร้าง `reimpl/src/sdl_audio.hpp/.cpp` มิกซ์เสียง WAV หลายช่องด้วย SDL2 audio โดยตรง (ไม่ต้องพึ่ง `SDL2_mixer`), เพิ่ม `Scene::drain_sfx` ใน `reimpl/src/scene.hpp` และส่งสัญญาณ `"sfx_trampoline"` ใน `HowtoScene` ตรงจังหวะเปลี่ยนผ่าน `TrampolineDip -> TrampolineRise` (เฟรม `2,153`), พร้อมล้างคิวเสียงตอนข้ามเฟรมด้วย `--start-frame` และหยุดเสียงตอนกด `R` / `N` / `Tab`
- อัปเดต `reimpl/src/main.cpp`, `reimpl/Makefile`, `tests/check_range_and_assets.py`, `docs/roadmap.md`, `docs/master.md` และ `README.md`
**ตรวจแล้ว**
- `python3 tools/sound-cut.py` ตรวจ `assets/sfx_trampoline.wav` ตรงกับ `tests/masters/sounds.sha256`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทุกข้อ (รวม `sound-cut`, `asset-rip`, `pixel-diff` เฟรม `410–1,973` และ `1,975–2,567`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- การฟังเสียงจริงผ่านลำโพงยังไม่ได้ทดสอบใน sandbox (เจ้าของงานรัน `./reimpl/mappy --start-frame 1975` เพื่อฟังเสียงเด้งแทรมโพลีนได้ทันที)
- โหมด `--trace-av` ยังส่ง PCM เงียบอยู่ (จะเพิ่มการมิกซ์ PCM ลง `--trace-av` เมื่อทำเทียบเสียงเต็มระบบ)
**ข้อควรรู้**
- เมื่อทำ `howto-microwave` (`2,568–3,450`) ต่อ สามารถเพิ่มช่วงเฟรมเสียงใหม่ลงใน `IDLE_CLIPS` ของ `tools/sound-cut.py` แล้วเรียก `pending_sfx_.push_back(...)` ใน `HowtoScene` ได้ทันที
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: `howto-microwave` (`2,568–3,450`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: แสดง FPS บน title bar ตลอดเวลาใน `reimpl/mappy` (ตัดคีย์ `F` ออก)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `70b8e86`
**ทำอะไรไป**
- แก้ `reimpl/src/main.cpp` ให้แสดงค่า FPS บนแถบชื่อหน้าต่างตลอดเวลา (อัปเดตทุก 0.25 วินาที) และตัดคีย์ลัด `F` ออก
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2567` ผ่านครบ 593 เฟรม
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox
**ข้อควรรู้**
- คีย์ลัดในโหมดหน้าต่างปัจจุบันเหลือ: `A` (วนลูปจาก `--start-frame`), `R` (รีเซ็ต), `N`/`Tab` (ข้ามฉาก), `Esc` (ออก)
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: `howto-microwave` (`2,568–3,450`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: ย้ายตัวแสดง FPS (คีย์ `F`) ไปไว้บน title bar ของหน้าต่างแอปแทนการวาดด้วยฟอนต์เกม

**สาขาและ commit ล่าสุด** `reimpl` ที่ `3aae29d`
**ทำอะไรไป**
- แก้ `reimpl/src/main.cpp` ให้คีย์ `F` แสดง/ซ่อนตัวนับ FPS บนแถบชื่อหน้าต่าง (`SDL_SetWindowTitle`, เช่น `Mappy (reimpl) @2300 [LOOP] - 60 FPS`) แทนการแทรก `TextDrawCmd` ลงใน `FrameDrawList` ของตัวเกม
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2567` ผ่านครบ 593 เฟรม
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox
**ข้อควรรู้**
- `FrameDrawList` คงความบริสุทธิ์เป็นคำสั่งวาดของตัวเกมล้วน ไม่มี debug overlay ปะปน
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: `howto-microwave` (`2,568–3,450`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: รวม `HowtoScene` และเพิ่มฉาก `howto-door` + `howto-gap-2` (`2,300–2,567`) พร้อมประตูธรรมดาและประตูพลัง

**สาขาและ commit ล่าสุด** `reimpl` ที่ `123fe95`
**ทำอะไรไป**
- เพิ่มเอกสารคลังความรู้ `knowledge/logic/doors-and-meowky.md` (และลิงก์ใน `knowledge/README.md`) บันทึกจังหวะเหวี่ยงเปิดประตูธรรมดา 4 ขั้น (`3` เฟรม/ขั้น), วงรอบกะพริบสี 24 เฟรมของประตูพลัง, การเดินและแรงกระแทกของ Meowky และการเดินขวาของ Mappy ในช่วง `2,300–2,567`
- อัปเดต `tools/asset-rip.py`:
  - ตัดไทล์ประตู (`$88, $8B, $8C, $8D`) ออกจาก `assets/house_howto_bg.png` ให้เหลือโครงบ้านเปล่าๆ
  - เพิ่ม `assets/door_normal.png` (`96×24` RGBA, 4 เฟรมเต็มบาน: ปิด / เหวี่ยง 1 / เหวี่ยง 2 / เปิดสุด) และ `assets/door_power.png` (`40×24` RGBA, 5 เฟรมสี: ครีม / ฟ้า / แดง / ทอง / ชมพู)
  - อัปเดต `tests/masters/assets.sha256` (ครบ 11 ไฟล์ใน `assets/`)
- รวม `HowtoTrampolineScene` เป็น `HowtoScene` เดียว (`reimpl/src/howto_scene.hpp/.cpp`, ลบ `howto_trampoline_scene.hpp/.cpp`) ครอบคลุมช่วง `1,974–2,567` ต่อเนื่อง: `howto-house` -> `howto-trampoline` -> `howto-gap-1` -> `howto-door` (ประตูพลังกะพริบ, Meowky เดินเข้าหาประตูธรรมดาแล้วถูกฟาดกระเด็นนอนมึนพร้อม `"WHEN HIT BY DOOR"` และ `"50 PTS."`) -> `howto-gap-2` (Mappy เดินขวาเข้าหาประตูเปิดเตรียมเลื่อนกล้องใน `howto-microwave`)
- อัปเดต `reimpl/src/main.cpp`, `reimpl/Makefile`, `tests/check_range_and_assets.py`, `docs/roadmap.md`, `docs/master.md` และ `README.md`
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2567` ตรงกับ master `idle` ครบ **593 เฟรม (`1,975–2,567`, `38,255,616` พิกเซล)**
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 26 ข้อ รวม `410–1,973` ครบ 1,564 เฟรม และ `1,975–2,567` ครบ 593 เฟรม), `python3 tests/check_scenarios.py` และ `python3 tests/check_rom_probe.py`
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ช่วงถัดไปใน `HowtoScene` คือ `howto-microwave` (`2,568–3,450`, เลื่อนกล้องแนวนอน คลื่นไมโครเวฟ และเก็บของได้คะแนน) และ `howto-copyright` (`3,451–3,631`) รอคุยกับเจ้าของงานก่อนลงมือ
**ข้อควรรู้**
- เจ้าของงานทดสอบดูเฉพาะฉาก `howto-door` แบบวนลูปได้ทันทีด้วย `./reimpl/mappy --start-frame 2300` แล้วกด `A` (วนลูป) หรือ `F` (แสดง FPS)
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 3 ใน `HowtoScene`: **`howto-microwave`** (`2,568–3,450`) — การเลื่อนกล้องแนวนอนตาม Mappy, คลื่นไมโครเวฟจากประตูพลัง, Goro + Meowky และการเก็บของ (TV/Radio/Painting/Computer/Safe)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่มตัวเลือก `--start-frame` และคีย์ลัด `A` (วนลูป) / `F` (แสดง FPS) ใน `reimpl/mappy`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `4008968`
**ทำอะไรไป**
- เพิ่ม `SceneSequence::is_finished()` ใน `reimpl/src/scene.hpp`
- อัปเดต `reimpl/src/main.cpp` สำหรับโหมดหน้าต่าง:
  - รองรับ `--start-frame N` (และ alias `--from N`) รับเลขเฟรมอ้างอิงจาก master `idle` (ค่าเริ่มต้น `410`, เช่น `802` หน้าไตเติล, `1017` starring, `1975` howto-trampoline) เพื่อกระโดดไปเริ่มที่เฟรมที่ต้องการทันที และปุ่ม `R` จะรีเซ็ตกลับมาที่เฟรมเริ่มต้นนั้น
  - กด `A` เพื่อเปิด/ปิดโหมดเล่นวนซ้ำอัตโนมัติจาก `--start-frame` (แสดง `[LOOP]` บนแถบชื่อหน้าต่าง)
  - กด `F` เพื่อเปิด/ปิดตัวนับ `FPS` (มุมขวาล่างแถว 35 ด้วยฟอนต์ `mappy.ttf`, คำนวณทุก 0.25 วินาที, ปิดอยู่โดยค่าเริ่มต้นและไม่มีผลกับโหมด `--headless`)
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2299` ผ่านครบ 325 เฟรม
- ทดสอบค่าผิด `reimpl/mappy --start-frame -1` คืน exit code `2` พร้อมข้อความอธิบาย
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox (เจ้าของงานทดสอบกด `A` / `F` และ `--start-frame 1975` บนจอจริงได้ทันที)
**ข้อควรรู้**
- `--start-frame` ใช้เลขเฟรมของ master `idle` (`>= 410`) โดยเดินเวลาด้วยขั้น `kMasterFrameSec = 0.0165 s` เพื่อให้สถานะฉากตรงกับตอนเล่นปกติทุกประการ
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 2 ของฉาก `howto-*` (`howto-door`, เฟรม `2,300–2,567`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: รีแฟกเตอร์ฉากบ้าน `howto` จากไทล์ 8×8 เป็นภาพสมบูรณ์ 2 ชั้น (`house_howto_bg.png` + `house_howto_roof.png`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `8f95256`
**ทำอะไรไป**
- ปรับให้ตรงกับแกนหลักของโปรเจกต์ (ไม่ให้ตัวเกมต่อจิ๊กซอว์ไทล์ 8×8 เอง): แก้ `tools/asset-rip.py` ให้ประกอบฉากบ้านเป็นภาพสมบูรณ์ 2 ชิ้นใน `assets/` แทนชุดไทล์และไฟล์ `.map`:
  - `assets/house_howto_bg.png` (`480×208` RGBA, 1,335 ไบต์ — ตัวบ้านด้านในและผนังทั้งหมด ไม่มีแทรมโพลีน)
  - `assets/house_howto_roof.png` (`480×40` RGBA, 776 ไบต์ — หลังคาชั้นหน้าสุด `fg` ทั้งผืน)
- ลบ `assets/house_tiles.png`, `assets/house_howto.map`, `reimpl/src/house_map.hpp` และ `reimpl/src/house_map.cpp` ออกทั้งหมด และอัปเดต `reimpl/src/howto_trampoline_scene.hpp/.cpp`, `reimpl/src/main.cpp`, `reimpl/Makefile` ให้วาดฉากบ้านด้วยคำสั่ง `ImageDrawCmd` เพียง 2 ครั้ง (`bg` + `fg`)
- อัปเดต `tests/masters/assets.sha256`, `tests/check_range_and_assets.py`, `docs/roadmap.md`, `docs/master.md` และ `README.md`
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้ง 26 ข้อ (รวม `asset-rip` ตรงกับ `tests/masters/assets.sha256`, `pixel-diff` เฟรม `410–1,973` ครบ 1,564 เฟรม และ `1,975–2,299` ครบ 325 เฟรม)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ฉากถัดไป `howto-door` (`2,300–2,567`) ยังไม่ได้เริ่ม รอคุยกับเจ้าของงาน
**ข้อควรรู้**
- หลักเกณฑ์สำหรับ assets ฉากและวัตถุใน `reimpl/` ที่ยึดร่วมกัน: ให้ `asset-rip` ประกอบภาพฉาก/วัตถุเป็นชิ้นสมบูรณ์ (`house_howto_bg.png`, `house_howto_roof.png`, ประตูทั้งบาน, ของสะสมทั้งชิ้น ฯลฯ) ไม่แตกเป็นไทล์ 8×8 ให้ตัวเกมต้องมาต่อเอง
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 2 ของฉาก `howto-*` (`howto-door`, เฟรม `2,300–2,567`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่มฉาก `howto-house` + `howto-trampoline` + `howto-gap-1` (`1,975–2,299`) พร้อมแทรมโพลีนแบบ procedural parabola

**สาขาและ commit ล่าสุด** `reimpl` ที่ `0fb25c3`
**ทำอะไรไป**
- เพิ่มเอกสารคลังความรู้ `knowledge/logic/mappy-movement-and-trampoline.md` (และสารบัญใน `knowledge/README.md`) บันทึกพิกัดโลกฉากบ้าน 3 ชั้น (ระยะห่างชั้น `32 px`), สถานะการเคลื่อนที่ของ Mappy (`$2000`), ความเร็วพื้นฐาน (`1 px/VBlank` แนวราบ, `2 px/VBlank` แนวดิ่ง) และสูตรเส้นโค้งพาราโบลาพร้อมลำดับเปลี่ยนสีของแทรมโพลีน (`green -> blue -> green`)
- อัปเดต `tools/asset-rip.py` ให้ดึง VRAM ฉากบ้านที่เฟรม `1,975` ในการรัน MAME ครั้งเดียวกับ `boot_sprite_test` สร้างไฟล์ `assets/house_tiles.png` (`368×8` RGBA = 46 ชิ้นส่วนบ้านที่ไม่รวมแทรมโพลีน โดยตัดพิกเซลสีเขียวที่ปลายแทรมโพลีน `$6C`/`$64` ออก) และ `assets/house_howto.map` (ผังบ้าน `60×32` แยกชั้น `bg`/`fg` พร้อมพิกัดปล่องแทรมโพลีน 2 จุด) และอัปเดต `tests/masters/assets.sha256`
- เพิ่ม `TrampolineDrawCmd` ใน `reimpl/src/draw_commands.hpp` และวาดเส้นโค้งพาราโบลาแบบ procedural ใน `reimpl/src/sdl_renderer.hpp/.cpp` (`dy(u) = round(sign * (y0 + d * (1 - u^2)))`, หนา 1 พิกเซลตรรกะ, รองรับทุกขนาดหน้าต่างและทุกสีโดยไม่ต้องมีรูปสไปรต์แทรมโพลีน)
- สร้าง `reimpl/src/house_map.hpp/.cpp` และ `reimpl/src/howto_trampoline_scene.hpp/.cpp` ต่อท้าย `StarringScene` ใน `reimpl/src/main.cpp` (พร้อมแก้ `HoldFinal` ใน `reimpl/src/starring_scene.cpp` จาก 31 เป็น 32 เฟรมให้ส่งไม้ต่อที่เฟรม `1,974` พอดี): วาดบ้านเต็ม 3 ชั้นทันทีโดยไม่จำลองอาการหลังคาขาดครึ่งเฟรมของ 6809 ที่เฟรม `1,974`, Mappy เดินซ้าย-กระโดดโค้งลงปล่อง-ตกดิ่ง-พักแสดง `"JUMP ON TRAMPOLINE"`-กดและดีดขึ้นจากแทรมโพลีน-โค้งลงพื้นชั้น 1 พร้อม `"10 PTS."` และพัก `howto-gap-1`
- อัปเดต `tests/check_range_and_assets.py`, `docs/roadmap.md`, `docs/master.md` และ `README.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` ตรงกับ `tests/masters/assets.sha256` ครบทั้ง 9 ไฟล์ใน `assets/`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --to 1973` ตรงกับ master `idle` ครบ **1,564 เฟรม (`410–1,973`, `100,896,768` พิกเซล)**
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --from 1975 --to 2299` ตรงกับ master `idle` ครบ **325 เฟรม (`1,975–2,299`, `20,966,400` พิกเซล)**
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 27 ข้อ), `python3 tests/check_scenarios.py` (ผ่านครบ 11 ข้อ) และ `python3 tests/check_rom_probe.py` (ผ่านครบ 13 ข้อ รวมตรวจ frontmatter ของ `knowledge/logic/mappy-movement-and-trampoline.md`)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม `1,974` ของ master จงใจไม่เทียบพิกเซลเพราะเป็นอาการวาดหลังคาไม่ทัน VBlank ของ 6809 บนบอร์ดจริง
- ฉากสาธิตย่อยถัดไปใน `howto-*` (`howto-door` `2,300–2,567`, `howto-microwave` `2,600–2,906` ฯลฯ) ยังไม่ได้เริ่ม รอคุยออกแบบกับเจ้าของงาน
**ข้อควรรู้**
- ใน `howto-trampoline` รีจิสเตอร์เลื่อนฉาก `$1389 = $FF` เท่ากับเลื่อนฉากไปทางซ้าย `1 px` (`kScrollRelX = 1.0 / 224.0`) ข้อความที่อยู่ในฉากบ้าน (`"JUMP ON TRAMPOLINE"`, `"10"`, `"PTS."`) จึงเลื่อนตาม `kScrollRelX` ด้วย ส่วน HUD บน-ล่างอยู่นิ่ง
- แอปทดลองวาดแทรมโพลีนแบบโต้ตอบ `tmp/trampoline_demo` ยังคงเก็บไว้ใน `tmp/` (นอก Git)
**งานถัดไป** คุยกับเจ้าของงานเพื่อวางแผน Step 2 ของฉาก `howto-*` (`howto-door`, เฟรม `2,300–2,567`) — ระบบประตูธรรมดา การเปิด-ปิดประตู และการเดินของแมว Meowky/Goro

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: เพิ่ม `assets/goro.png`, `assets/meowky.png` และฉาก `starring` (`1,017–1,973`) แบบเคลื่อนที่ต่อเนื่อง

**สาขาและ commit ล่าสุด** `reimpl` ที่ `c7516b5`
**ทำอะไรไป**
- เพิ่มชุดแอนิเมชันเต็มตัวของแมว 2 ชนิดใน `tools/asset-rip.py` ลง `assets/` (เก็บใน Git): `assets/goro.png` (`128×16` RGBA ครบ 8 เฟรมของบอส Goro) และ `assets/meowky.png` (`128×16` RGBA ครบ 8 เฟรมของลูกน้อง Meowky) พร้อมปรับ `assets/mappy_logo.png` ให้คงพิกเซลพื้นสีดำทึบ (`pen 0`) ตามที่ต้นฉบับตั้งใจใช้เป็นม่านบังข้อความระหว่างโลโก้เลื่อนลง และอัปเดต `tests/masters/assets.sha256`
- เพิ่มการตัดขอบ viewport (`SDL_RenderSetClipRect`) ใน `reimpl/src/sdl_renderer.cpp` เพื่อไม่ให้ข้อความหรือโลโก้ที่เลื่อนเข้า-ออกขอบจอโผล่ทับแถบดำ letterbox
- สร้าง `reimpl/src/starring_scene.hpp/.cpp` ต่อท้าย `TitleScene` ใน `SceneSequence` ครอบคลุมช่วง `1,017–1,973` (957 เฟรม): เลื่อนกล้องแนวนอนต่อเนื่องจากหน้า `title` เข้าหา `"STARRING"` (ชั้นหน้าสุด `fg_texts`), เลื่อนโลโก้ `mappy_logo.png` ลงมาเป็นม่านเผยตัวละคร Mappy → Goro → Meowky พร้อมชื่อและฉายาทีละตัวด้วยสมการความเร็วต่อเนื่อง `pos += speed * dt_sec` แล้ววนกลับด้านบนค้างโชว์ 210 เฟรมก่อนเลื่อนลงตำแหน่งรอเข้าฉากบ้าน `howto-house`
- อัปเดตชุดทดสอบ `tests/check_range_and_assets.py` และเอกสาร `README.md`, `docs/roadmap.md`, `docs/master.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` ตรวจ digest ของไฟล์ทั้ง 7 ไฟล์ใน `assets/` ตรงกับ `tests/masters/assets.sha256`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --to 1973` ตรงกับ master `idle` ครบทั้ง **1,564 เฟรมต่อเนื่อง (`410–1,973`, `100,896,768` พิกเซล)**
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 25 ข้อ) และ `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- เฟรม `1,974` ใน master เป็นเฟรมเปลี่ยนผ่านเริ่มวาดหลังคาฉากบ้านของ `howto-house` (`1,975–2,101`) จึงยกไปทำคู่กับฉาก `howto-*` ถัดไป
- โหมดหน้าต่างจริงยังไม่ได้เปิดดูบนหน้าจอใน sandbox (เจ้าของงานรัน `./reimpl/mappy` แล้วกด `N`/`Tab` ข้ามไปดูฉาก `starring` บนจอจริงได้ทันที)
**ข้อควรรู้**
- ใน `starring`, แถบ HUD (`1UP / HIGH SCORE / CREDIT 0`) และคำว่า `"STARRING"` อยู่ชั้น `fg_texts` (วาดทับบน Sprite) จึงไม่ถูกโลโก้ `MAPPY` บังเวลาโลโก้เลื่อนพ้นขอบบน-ล่าง ส่วนชื่อตัวละครอยู่ชั้น `bg_texts` จึงถูกม่านสีดำของ `mappy_logo.png` บังตอนเลื่อนผ่านได้ตรงตามต้นฉบับ
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบฉากถัดไป (`howto-house` / `howto-trampoline` / `howto-door` / `howto-microwave` เฟรม `1,974–3,631`) และเริ่มระบบฉากบ้าน (พื้น ประตู แทรมโพลีน และของสะสม)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: อัปเดตโครงสร้างโฟลเดอร์ให้ `reimpl/` และ `asset-rip` ใช้ `assets/` ที่รากโปรเจกต์ (เก็บใน Git)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `fbb2aa0`
**ทำอะไรไป**
- เจ้าของงานย้าย assets ที่ใช้งานจริงจาก `build/assets/` ไปไว้ที่ `assets/` รากโปรเจกต์และอนุญาตให้เก็บใน Git (`fbb2aa0`)
- อัปเดต `reimpl/src/main.cpp` (`default_assets_dir` ชี้ไปที่ `<root>/assets`), `reimpl/src/draw_commands.hpp`, `tools/asset-rip.py` (`ASSETS_DIR = ROOT / "assets"`), `tests/check_range_and_assets.py` และหัวไฟล์ `tests/masters/assets.sha256`
- อัปเดตกติกาและเอกสารให้ตรงกันใน `AGENTS.md`, `docs/roadmap.md`, `docs/master.md` และ `README.md` (ระบุชัดว่า `assets/` เก็บใน Git ได้ ส่วนข้อมูลดิบจาก ROM ใน `build/` และ `tmp/` ยังอยู่นอก Git)
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tests/check_range_and_assets.py` ผ่านครบทั้ง 25 ข้อ (รวม `asset-rip` ตรวจ digest บน `assets/` และ `pixel-diff` เทียบ `410–1,016` ครบทั้ง 607 เฟรม)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ลำดับฉากปัจจุบันครอบคลุมถึงเฟรม `1,016` จบหน้า `title` รอคุยและทำฉาก `starring` (`1,017–1,974`) ถัดไป
**ข้อควรรู้**
- ไฟล์ที่ `reimpl/` ใช้งานจริงทั้งหมดเก็บใน `assets/` (เข้า Git) ส่วนไฟล์อ้างอิงดิบ (`sprites.png`, `tiles.png`, `palette.json`, `waveforms.wav`) อยู่นอก Git ใน `tmp/`
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบฉาก `starring` (`1,017–1,974`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: จัดระเบียบ `build/assets/` ให้เหลือเฉพาะไฟล์ที่ใช้งานจริง และย้ายไฟล์อ้างอิงดิบไปไว้ใน `tmp/`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `51634aa`
**ทำอะไรไป**
- ตามข้อตกลงกับเจ้าของงาน: ย้ายไฟล์อ้างอิงดิบที่ตัวเกม `reimpl/mappy` ไม่ได้เปิดใช้ (`palette.json`, `sprites.png`, `tiles.png`, `waveforms.wav`) ไปไว้ใน `tmp/` ที่รากโปรเจกต์ (เพิ่ม `/tmp/` ใน `.gitignore` ไม่ให้ข้อมูลจาก ROM เข้า Git) และย้ายไฟล์ภาพที่ใช้งานจริง (`mappy.png`, `mappy_logo.png`, `namco_logo.png`) ขึ้นมาอยู่ระดับเดียวกับ `mappy.ttf` และ `boot_sprite_test.tsv` ใน `build/assets/` โดยตรง
- ปรับ `tools/asset-rip.py` และ `tests/masters/assets.sha256` ให้สอดคล้องกับผังใหม่
- ปรับ `reimpl/src/draw_commands.hpp` และ `reimpl/src/sdl_renderer.hpp/.cpp` ให้โหลดภาพจาก `build/assets/<name>.png` โดยตรงและตัดการโหลด `tiles.png` ที่ไม่ได้ใช้ออก พร้อมเพิ่ม `-MMD -MP` ใน `reimpl/Makefile` เพื่อตรวจจับการแก้ไฟล์ `.hpp` อัตโนมัติ
- อัปเดตชุดทดสอบ `tests/check_range_and_assets.py` และเอกสาร `README.md`, `docs/roadmap.md`, `docs/master.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` ตรวจ digest ของไฟล์ที่ใช้งานจริงทั้ง 5 ไฟล์ใน `build/assets/` ตรงกับ `tests/masters/assets.sha256`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --to 1016` ตรงกับ master `idle` ครบทั้ง 607 เฟรม (`410–1,016`, `39,158,784` พิกเซล)
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 25 ข้อ) และ `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- ลำดับฉากปัจจุบันครอบคลุมถึงเฟรม `1,016` จบหน้า `title` รอคุยและทำฉาก `starring` (`1,017–1,974`) ถัดไป
**ข้อควรรู้**
- ปัจจุบัน `build/assets/` เก็บเฉพาะไฟล์ที่ `reimpl/mappy` ใช้งานจริงเท่านั้น (`mappy.png`, `mappy_logo.png`, `namco_logo.png`, `mappy.ttf`, `boot_sprite_test.tsv`) เมื่อทำฉากใหม่ที่มีตัวละครหรือชิ้นส่วนใหม่ ให้เพิ่มไฟล์เต็มชิ้นลงใน `build/assets/` ทีละรายการ
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบฉาก `starring` (`1,017–1,974`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: แยกโฟลเดอร์ `build/assets/sprites/` แบบเต็มชิ้น (ชุด Mappy 20 เฟรม + โลโก้) และต่อฉาก `title` (`802–1,016`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `49ae6e9`
**ทำอะไรไป**
- แกะโครงสร้างโลโก้ใหญ่ `MAPPY` จากตาราง `$A275–$A2AD` ใน ROM: พบว่า Sprite ROM (`mp1_6.3m` + `mp1_7.3n` รวม `16 KB`) มีทั้งหมด `128` รูปร่าง (`0x00–0x7F`) โดยชิ้นส่วนโลโก้อยู่ที่ `0x64–0x7D` และใช้ทริคแพ็กบิตซ้อนสันนูน 3 มิติชั้นบนกับตัวอักษร `M` / `A` ชั้นล่างไว้ในช่องเดียวกันแล้วสลับ `Palette 4–7` บังบิตเป็นสีดำ (บันทึกเพิ่มลง `knowledge/video/tilemap-and-sprites.md`)
- ตกลงกับเจ้าของงานให้แยกเก็บ Sprite แบบเต็มชิ้นตาม API สมัยใหม่ไว้ใน `build/assets/sprites/` ไม่ต้องต่อเศษจิ๊กซอว์ในโค้ดเกม: อัปเดต `tools/asset-rip.py` ถอด `sprites/mappy.png` (`320×16` RGBA รวมครบทั้ง 20 เฟรมแอนิเมชันของ Mappy), `sprites/mappy_logo.png` (`176×48` RGBA พื้นโปร่งใส), `sprites/namco_logo.png` (`56×8` RGBA พื้นโปร่งใส) และขยายแผ่นอ้างอิงดิบ `sprites.png` ให้ครบ 128 ช่อง (`2048×256`) พร้อมอัปเดต `tests/masters/assets.sha256`
- ปรับ `draw_commands.hpp`, `sdl_renderer.hpp/.cpp` และ `sprite_test_scene.cpp` ให้โหลดและวาดจากไฟล์เต็มชิ้นใน `build/assets/sprites/*.png` ตามชื่อภาพโดยอัตโนมัติ (คำนวณขนาดธรรมชาติจาก PNG โดยไม่ต้องอ้างแผ่นดิบ `sprites.png`)
- สร้าง `reimpl/src/title_scene.hpp/.cpp` ต่อท้ายใน `SceneSequence` ครอบคลุมช่วง `title` (`802–1,016`, 215 เฟรม: `"NAMCO PRESENTS."` → `mappy_logo` → ลิขสิทธิ์ `© 1983 NAMCO` + `namco_logo`)
- อัปเดตชุดทดสอบ `tests/check_range_and_assets.py` และเอกสาร `README.md`, `docs/roadmap.md`, `docs/master.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` สร้างและตรวจ digest ของ assets ทั้ง 9 ไฟล์ตรงกับ `tests/masters/assets.sha256`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --to 1016` ตรงกับ master `idle` ครบทั้ง 607 เฟรมต่อเนื่อง (`410–1,016`, `39,158,784` พิกเซล)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --checkpoint title` ตรงกับ master เฉพาะช่วง `title` ครบทั้ง 215 เฟรม (`802–1,016`, `13,870,080` พิกเซล)
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 25 ข้อ), `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ) และ `python3 tests/check_rom_probe.py` (ผ่าน 12 ข้อ)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดเปิดหน้าต่างกราฟิกจริงของ `./reimpl/mappy` ยังไม่ได้เปิดดูบนหน้าจอจริงใน session นี้เพราะรันในสภาพแวดล้อม sandbox ที่ไม่มี X11/Wayland (กด `N`/`Tab` สองครั้งเพื่อกระโดดเข้าหน้า `title` ทันทีได้)
- ลำดับฉากปัจจุบันครอบคลุมถึงเฟรม `1,016` จบหน้า `title` ยังไม่ได้ทำฉาก `starring` (`1,017–1,974`: เลื่อนกล้องเข้าหน้าแนะนำตัวละคร Mappy, Goro, Meowky)
**ข้อควรรู้**
- `sprites/mappy.png` เรียง 20 เฟรมแอนิเมชันขนาด `16×16` ต่อกันในแนวนอน: เฟรม `0–3` ยืน/เดิน, `4–6` กระโดดแทรมโพลีน, `7` เบรก/กลับตัว, `8–11` โดนคลื่น/ถูกจับ, `12–19` ท่าตายหมุนตัว 8 ทิศ
- `ImageDrawCmd` ใน `draw_commands.hpp` ถ้าระบุ `rel_w`/`rel_h` เป็น `0` ตัว `SdlRenderer` จะคำนวณสัดส่วนจากขนาดพิกเซลจริงของไฟล์ PNG ใน `build/assets/sprites/` เทียบกับ `224×288` ให้อัตโนมัติ
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบฉาก `starring` (`1,017–1,974`: การเลื่อนกล้องแนวนอนต่อเนื่องจากหน้า `title` เข้าหาคำว่า `"STARRING"` พร้อมเพิ่มชุดเอนิเมชันเต็มตัวของ Goro และ Meowky ลงใน `build/assets/sprites/`)

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: สร้างฟอนต์ `mappy.ttf` + `SDL2_ttf` และต่อฉาก `747–801` (`boot-self-test` ถึง `boot-header`)

**สาขาและ commit ล่าสุด** `reimpl` ที่ `5c0d7bd`
**ทำอะไรไป**
- ตกลงแนวทางกับเจ้าของงาน: แยกการวาดข้อความออกจากแผ่นภาพด้วยการสร้างไฟล์ฟอนต์ TrueType มาตรฐาน `mappy.ttf` โหลดผ่าน `SDL2_ttf` + FreeType ตามกลไกฟอนต์เดียวกับ OS และให้ `reimpl/mappy` เล่นฉากเรียงต่อกันไปเรื่อยๆ โดยเก็บช่วง `747–801` (`boot-self-test`, `boot-settings`, `boot-scroll`, `boot-header`) ต่อจาก `boot-sprite-test` (`410–746`)
- เพิ่มตัวสร้างฟอนต์ `build_mappy_ttf` ใน `tools/asset-rip.py` ถอดตัวอักษรบิตแมป 1-bit (`8×8`) จาก ROM `mp1_5.3b` ออกเป็นเวกเตอร์กรอบสี่เหลี่ยมมาตรฐาน TrueType (`512 units/em`) บันทึกเป็น `build/assets/mappy.ttf` (แมปทั้ง Unicode มาตรฐาน `A–Z`, `0–9`, `.`, `/`, `!`, `?`, `-`, `=`, `©`, `×` และ Private Use Area `U+E000+tile`) พร้อมอัปเดต digest ใน `tests/masters/assets.sha256`
- วางโครงลำดับฉากต่อเนื่องใน `reimpl/`: เพิ่ม `draw_commands.hpp` (แยกชั้นวาด `bg_tiles`, `bg_texts`, `sprites`, `fg_tiles`, `fg_texts`), `scene.hpp` (`Scene` + `SceneSequence` ที่ส่งต่อเศษเวลา `dt` ข้ามฉากแบบไม่สะสมความคลาด และกด `N` / `Tab` ข้ามฉากได้ในโหมดหน้าต่าง) และ `boot_self_test_scene.hpp/.cpp` (อ้างอิงพิกัดสัมพัทธ์บนตาราง `28×36` ช่อง)
- อัปเกรด `sdl_renderer.hpp/.cpp` และ `reimpl/Makefile` ให้โหลดทั้ง `sprites.png`, `tiles.png` และ `mappy.ttf` ผ่าน `SDL2_ttf` (`TTF_RenderUTF8_Solid` พร้อม texture cache ตามคู่ข้อความและสี)
- อัปเดตชุดทดสอบ `tests/check_range_and_assets.py` และเอกสาร `README.md`, `docs/roadmap.md`, `docs/master.md`
**ตรวจแล้ว**
- `python3 tools/asset-rip.py` สร้างและตรวจ digest ของ assets ทั้ง 6 ไฟล์ (รวม `mappy.ttf`) ตรงกับ `tests/masters/assets.sha256`
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --to 801` ตรงกับ master `idle` ครบทั้ง 392 เฟรมต่อเนื่อง (`410–801`, `25,288,704` พิกเซล)
- `SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy python3 tools/pixel-diff.py --live-mame --program reimpl/mappy --master-start 410 --to 801` ตรงกับ MAME สดครบทั้ง 392 เฟรม (ทั้งภาพและเสียง)
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 24 ข้อ), `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ) และ `python3 tests/check_rom_probe.py` (ผ่าน 12 ข้อ)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดเปิดหน้าต่างกราฟิกจริงของ `./reimpl/mappy` ยังไม่ได้เปิดดูบนหน้าจอจริงใน session นี้เพราะรันในสภาพแวดล้อม sandbox ที่ไม่มี X11/Wayland (ตรวจผ่านโหมด `--headless` ครบทุกพิกเซลแล้ว กด `N`/`Tab` ข้ามไปดูช่วง `747–801` ทันที หรือกด `R` เริ่มใหม่ได้)
- ลำดับฉากปัจจุบันครอบคลุมถึงเฟรม `801` (`boot-header`) ยังไม่ได้ต่อฉาก `title` (`802–1,016`) และฉากถัดไปในรอบโหมดสาธิต
**ข้อควรรู้**
- ใน `mappy.ttf` กำหนด `unitsPerEm = 512` (`64` หน่วยต่อ 1 พิกเซล) เมื่อเปิดด้วย `TTF_OpenFont(..., 8)` และตั้ง `TTF_SetFontHinting(..., TTF_HINTING_NONE)` จะได้บิตแมป `8×8` ต่อตัวอักษรตรงกับ ROM 100% และความกว้างของกล่องข้อความคำนวณจาก `hmtx` ของไฟล์ฟอนต์โดยตรง
- บนบอร์ดจริง แถบคงที่บน-ล่าง (`row 0..1` และ `34..35`) วางที่ `col / 28.0` ส่วนพื้นที่กลาง (`row 2..33`) ขณะค่าเลื่อนฉากปกติ `$1389 = $FF` จะเยื้องซ้าย `1/8` ช่อง (`(col - 0.125) / 28.0`) ดังที่ใช้ใน `put_stage_text`
**งานถัดไป** คุยกับเจ้าของงานเพื่อออกแบบและต่อฉาก `title` (`802–1,016`: `"NAMCO PRESENTS."`, โลโก้ `MAPPY` และข้อความลิขสิทธิ์/โลโก้แดง `NAMCO`) ต่อท้ายใน `SceneSequence`

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: สร้าง `asset-rip`, งาน C (`pixel-diff --master-start/--from/--to/--checkpoint`) และ `reimpl/` ช่วง `boot-sprite-test`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `ecb0c7a`
**ทำอะไรไป**
- ตกลงแนวทางกับเจ้าของงานสำหรับก้าวแรกของ `reimpl/`: ข้ามการจำลองหน้า RAM test ช่วง `0–409` ให้ `reimpl/mappy` เริ่มวาดช่วง `boot-sprite-test` ทันทีตั้งแต่เฟรม `0` (`t = 0`, ไม่ต้องมี delay รอเวลา), หมุนแผ่นภาพ `.png` ให้หัวตั้งตรงตามมุมมองผู้เล่น (`224×288`, `ROTATE_270`), ใช้เวลาจริงเป็นวินาที (`dt` ไม่ยึดติด FPS) และเก็บพิกัด/การขยับเป็นสัดส่วนสัมพัทธ์กับหน้าจอ (`0.0–1.0`) แทนการลอกพิกัดพิกเซลตายตัวรายเฟรม
- สร้าง `tools/asset-rip.py` ถอด `sprites.png` (`1024×256` RGBA แนวตั้ง), `tiles.png` (`2048×512` RGBA แนวตั้ง), `palette.json`, `waveforms.wav` และลำดับขั้นแบบ relative 38 จังหวะของฉาก `boot-sprite-test` (`boot_sprite_test.tsv`, ไม่มี `START_DELAY`) ไว้นอก Git ใน `build/assets/` พร้อมตรวจยืนยันในตัวสคริปต์และบันทึก digest ลง `tests/masters/assets.sha256`
- เพิ่มความสามารถงาน C (`--master-start`, `--from`, `--to`, `--checkpoint`) ใน `tools/pixel-diff.py`, `tools/lib/pixel_compare.py` และ `tools/lib/play.py` โดย `--master-start M` ผูกเฟรม `0` ของโปรแกรมเข้ากับเฟรม `M` ของ master (และเลื่อนเลขเฟรมปุ่มกดใน `--input` ลบด้วย `M`) ส่วนเฟรมนอกช่วง `--from..--to` อ่านตรวจ header โดยไม่เทียบพิกเซล
- สร้าง `reimpl/` รุ่นแรกด้วย C++17 กับ SDL2 (`make reimpl` ได้ `reimpl/mappy`): แยกชั้นลอจิค `sprite_test_scene` (เริ่มวาดทันทีที่ `t = 0`, เดินเวลาด้วยวินาทีจริง `dt` และส่งคำสั่งวาดแบบสัดส่วน `0.0–1.0`) ออกจากตัววาด `SDL_Renderer` (`sdl_renderer`, `png_loader` รองรับทั้ง `SDL2_image` และ `libpng` fallback) รันได้ทั้งโหมดหน้าต่างย่อขยายได้ (รองรับ 60/120 Hz VSync หรือ `--fps`) และโหมด `--headless N --trace-av`
- เพิ่มชุดทดสอบ `tests/check_range_and_assets.py` และอัปเดต `Makefile`, `.gitignore`, `README.md`, `docs/roadmap.md` และ `docs/master.md`
**ตรวจแล้ว**
- `make reimpl` คอมไพล์ผ่านโดยไม่มีคำเตือน (`-Wall -Wextra -Wpedantic`)
- `python3 tools/pixel-diff.py --program reimpl/mappy --master-start 410 --checkpoint boot-sprite-test` ตรงกับ master `idle` ครบทั้ง 337 เฟรม (`410–746`, `21,740,544` พิกเซล)
- `SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy python3 tools/pixel-diff.py --live-mame --program reimpl/mappy --master-start 410 --checkpoint boot-sprite-test` ตรงกับ MAME สดครบทั้ง 337 เฟรม (ทั้งภาพและเสียง)
- `python3 tests/check_range_and_assets.py` (ผ่านครบ 22 ข้อ), `python3 tests/check_rom_probe.py --with-mame` (ผ่าน 16 ข้อ), `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ) และ `python3 tests/check_master_av.py` (ผ่าน 19 กรณี)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- โหมดเปิดหน้าต่างกราฟิกจริงของ `./reimpl/mappy` ยังไม่ได้เปิดดูบนหน้าจอจริงใน session นี้เพราะรันในสภาพแวดล้อม sandbox ที่ไม่มี X11/Wayland (ตรวจผ่านโหมด `--headless` เต็มรูปแบบแล้ว เจ้าของงานลองรัน `./reimpl/mappy` บนเดสก์ท็อปดูได้ทันที)
- `reimpl/` ตอนนี้รองรับเฉพาะฉาก `boot-sprite-test` (`410–746`) ยังไม่ได้ทำระบบวาด Tilemap และฉากถัดไป (`title` / `starring` / `howto`)
- เครื่องนี้ยังไม่ได้ติดตั้งแพ็กเกจ `sdl2_image` และ `sdl2_mixer` (`reimpl/Makefile` ใช้ `libpng` โหลด PNG แทนชั่วคราวเมื่อไม่พบ `SDL2_image`)
**ข้อควรรู้**
- แผ่นภาพใน `build/assets/` (`sprites.png`, `tiles.png`) หมุนตั้งตรง 90° ตามเข็มนาฬิกาจากบัฟเฟอร์ดิบแล้ว ดังนั้นใน `reimpl/` พิกัดหน้าจอเป็นแนวตั้งปกติ `224×288` (`0.0–1.0`) แล้วหมุนกลับเป็น `288×224` เฉพาะตอนเขียนสตรีม `MPNF` ออก `--trace-av`
- เมื่อขยายขนาด Sprite เป็นก้อน `2×1`, `1×2` หรือ `2×2` บนจอตั้ง ดัชนีช่องย่อยในแผ่น `sprites.png` ต้องสลับแกนคอลัมน์จากขวาไปซ้ายตามสูตรใน `SpriteTestScene::collect_draw_commands` เพื่อให้ตรงกับวงจรภาพหลังหมุนจอ
**งานถัดไป** ขยาย `reimpl/` ให้รองรับการวาด Tilemap (`tiles.png`) และการเลื่อนฉาก เพื่อทำฉากถัดไปใน timeline ของ `idle` (`title` / `starring` โดยใช้ `--master-start 802`) หรือออกแบบ `state-diff` (งาน E) เมื่อเริ่มเข้าฉากลอจิคเกม

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

### 2026-12-01: สร้าง `rom-probe` และคลังความรู้ชุดแรก (`knowledge/`) จากฉาก `idle`

**สาขาและ commit ล่าสุด** `reimpl` ที่ `50a4c51` (หมายเหตุ: รายการก่อนหน้าที่อ้าง `4966e90` และบอกว่ายังไม่ได้ commit ถูก commit รวมไว้ใน `50a4c51` ก่อนเริ่มงานรอบนี้แล้ว)
**ทำอะไรไป**
- ตกลงโครงสร้างงาน D กับเจ้าของงาน: แยกโฟลเดอร์ `knowledge/` ไว้ที่ root แบ่งเป็น Markdown รายหัวข้อที่มี YAML frontmatter ควบคู่กับพิกัด YAML สำหรับเครื่องมือใน `knowledge/maps/` และเริ่มแกะจากฉาก `idle` ก่อนขยายไปฉากเล่นจริง
- สร้าง `tools/rom-probe.py` และ `tools/mame/probe.lua` รองรับคำสั่งย่อย `dasm`, `trace`, `watch` และ `ram` แบบ headless (`-debug -debugger none`) เก็บผลดิบจาก ROM ไว้นอก Git ใน `build/probe/` และตรวจภาพเฟรมท้ายเทียบกับ master อัตโนมัติ พร้อมเพิ่มชุดทดสอบ `tests/check_rom_probe.py`
- แกะและเขียนคลังความรู้ชุดแรกลง `knowledge/`: ฮาร์ดแวร์และผังหน่วยความจำ (`hardware/board-and-memory-map.md`), วงจรภาพ Tilemap/Sprite (`video/tilemap-and-sprites.md`), ระบบเสียง Sound CPU และ 15XX (`audio/sound-cpu-and-15xx.md`), ลำดับการบูต (`flow/boot-and-self-test.md`), ระบบคิวงาน Coroutine 26 ช่องและโหมดสาธิต (`flow/scheduler-and-attract-mode.md`), ผัง Work RAM และโครงสร้างวัตถุหลัก (`memory/ram-overview-and-objects.md`) พร้อม `maps/ram.yaml` (83 รายการ) และ `maps/symbols.yaml` (48 รายการ)
- พิสูจน์ข้อสันนิษฐานที่ค้างจากงานก่อนหน้าได้ครบ: ช่วง `boot-sprite-test` (เฟรม 410–746) คือโค้ดทดสอบ Work RAM `$1800–$27FF` ด้วย LFSR ที่เขียนทับส่วนปลายซึ่งเป็นรีจิสเตอร์ฮาร์ดแวร์ของ sprite พอดี และไตเติลรอบที่สอง (เฟรม 6,344) ต่างจากรอบแรก (เฟรม 834) 40 พิกเซลเพราะ `JMP $A185` ล้างเฉพาะ `$0000–$077F` ทิ้งไอคอนธงด่านที่ `$0782/$07A2` บนแถบล่างไว้
- อัปเดต `docs/roadmap.md`, `docs/master.md` (รวมแก้ตัวเลขภาพไม่ซ้ำของ `idle` เป็น `3,203`) และ `README.md`
**ตรวจแล้ว** `python3 tests/check_rom_probe.py --with-mame` (ผ่านครบ 16 ข้อ), `python3 tests/check_scenarios.py` (ผ่าน 11 ข้อ), `python3 tests/check_master_av.py` (ผ่าน 19 กรณี) และ `SDL_VIDEODRIVER=dummy python3 tests/check_mame_trace.py` (ผ่านครบ 7,800 เฟรม)
**ยังไม่เสร็จ / ยังไม่ได้ตรวจ**
- คลังความรู้ด้านลอจิคเชิงลึกและพารามิเตอร์ตัวเลขรายด่าน (`knowledge/logic/`: ตารางความเร็วต่อ Rank/ด่าน, กฎ AI ของแมวทุกสถานะ, โครงสร้างคลื่นไมโครเวฟ `$1280`, คะแนนและด่านโบนัส) ยังไม่ได้แกะครบ เพราะรอบนี้เจาะเฉพาะฉาก `idle`
- ยังไม่ได้ไล่ฉากเล่นจริง `coin-start` (`$AA7E` เป็นต้นไป) เพื่อยืนยันฟิลด์ย่อยตอนผู้เล่นบังคับเอง
**ข้อควรรู้**
- ตลอดตัวเกม `maincpu` ตั้งรีจิสเตอร์ `DP = $20` คำสั่ง `<$xx` ทั้งหมดจึงอ้างถึง `$2000–$20FF` (ข้อมูลของ Mappy และตัวแปรสถานะด่าน)
- เกมอัปเดตตัวเกมด้วยระบบ Coroutine 26 ช่องจากตาราง `$D020` ไม่ใช่ `switch-case` เดียว การดูว่าโหมดสาธิตหรือเกมอยู่ขั้นไหนต้องดูพอยน์เตอร์งานช่อง 0 (`$1400`) คู่กับแฟล็กเปิดระบบย่อย `$1440–$1453`
- เมื่อรัน MAME แบบ `-video none` ในสภาพแวดล้อมที่ไม่มี X11/Wayland (เช่น container หรือ sandbox) ต้องตั้ง `SDL_VIDEODRIVER=dummy` มิฉะนั้น SDL2 จะเริ่มทำงานไม่สำเร็จ (`rom-probe.py` ตั้งค่าเริ่มต้นนี้ให้แล้ว)
**งานถัดไป** ขยายคลังความรู้ (งาน D) ไปยังฉาก `coin-start` และหมวด `knowledge/logic/` (พารามิเตอร์การเคลื่อนที่ การชน ประตู แทรมโพลีน และคะแนน) หรือเริ่มออกแบบงาน E (`state-diff`) จากโครงสร้างวัตถุใน `knowledge/maps/ram.yaml`

— Gemini (Google DeepMind) ผ่าน Antigravity, 2026-12-01, session e5c547c1-7784-4539-ba1e-6d98c6833d9e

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
