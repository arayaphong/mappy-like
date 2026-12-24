# defold/: Mappy บน Defold

[แผนหลัง D014 และลำดับงาน D015–D019](../docs/defold-after-d014.md)

โปรเจกต์ Defold ที่พอร์ตเกมจาก `reimpl/` ตาม [docs/defold-port-plan.md](../docs/defold-port-plan.md) ติดตั้งเครื่องมือด้วย `bash tools/defold/setup-defold.sh` (รายละเอียดใน [docs/setup.md](../docs/setup.md) หัวข้อ 1 และ 8)

**ก่อนบิลด์ครั้งแรกหลัง checkout** ทำตาม[ขั้นตอนตั้งค่า](../docs/setup.md) วางไฟล์ `mappy.zip` ที่คุณมีสิทธิ์ใช้ที่ราก repository แล้วรัน `make mame` และ `make rip-assets` จากราก repository ก่อนใช้คำสั่งด้านล่าง รวมถึงก่อนสร้างไฟล์สำหรับ Editor ภาพและเสียงใน `assets/` อยู่เฉพาะในเครื่อง

```bash
tools/defold/build.sh                 # sync assets แล้ว build ทั้งเกมและตัวรันทดสอบ
python3 tests/check_defold_support.py # เทสต์หน่วยของ mappy/support/
python3 tests/check_defold_schema.py  # รูปแบบ trace เทียบกับ reimpl/mappy
python3 tools/intent-check.py verify --all --program tools/defold/mappy-headless
python3 tools/defold/progress.py      # สเต็ปที่ตรงแล้ว เทียบกับ 149,745
MAPPY_DEFOLD_LUAJIT=1 python3 tools/intent-check.py verify idle --program tools/defold/mappy-headless  # รันใน luajit ไม่ต้อง build
python3 tests/check_defold_pause.py   # ลอจิกเมนู Pause เทียบกับ C++
python3 tests/check_defold_touch.py   # ปุ่มบนจอสัมผัสในหน้าต่างเกมจริง (ต้องมี xvfb-run)
python3 tools/defold/still-diff.py --set   # ภาพนิ่ง 39 ภาพเทียบกับ reimpl/mappy --dump-frames (ต้องมี Xvfb)
"$DEFOLD_DIR/dmengine" defold/build/default/game.projectc   # เล่นในหน้าต่าง
make test-defold-allocations         # D018 ตรวจการจัดสรร 3 ฉากและตำแหน่งปุ่ม พร้อมทดสอบตัวตรวจ
luajit -joff tests/defold_allocations.lua # วัดการจัดสรรหน่วยความจำ Lua ในลูปเกมที่จำลอง 120 Hz
make test-defold                      # ด่านตรวจทั้งหมด (ราว 2–3 นาที)
tools/defold/bundle.sh                # เกมแบบรันเดี่ยวของ Linux, Windows, macOS ลง build/defold-bundle/
tools/defold/bundle.sh wasm-web       # เกมบนเว็บ: เปิด build/defold-bundle/wasm-web/mappy.html ในเบราว์เซอร์ได้เลย
tools/defold/bundle.sh arm64-android  # APK ของ Android: build/defold-bundle/arm64-android/Mappy/Mappy.apk
```

- `divergences.yaml` ทะเบียนความต่างที่ตั้งใจจาก baseline (`reimpl-final`) ทุกการเปลี่ยนวิธีเล่น ภาพ หรือเสียงต้องลงที่นี่ ดู [docs/defold-divergences.md](../docs/defold-divergences.md)
- `generated/` สร้างโดย `tools/defold/sync-assets.py` และอยู่นอก Git ถ้าเปิดด้วย editor ให้รัน `build.sh` (หรือ `sync-assets.py`) ก่อน
- `mappy/` ลอจิกของเกมเป็น Lua ล้วน พอร์ตจาก `reimpl/src` แบบไฟล์ต่อไฟล์ (`core/`, `app/`, `scenes/`, `world/`) ห้ามเรียก API ของ Defold พอร์ตครบทุกฉากแล้ว (เฟส 4) ผ่านฐานอ้างอิงเจตนา 57/57 และ transition matrix ใน engine
- `main/game.script` เป็นทางเข้าเกมสำหรับ editor และ Release ใช้ `main/game_loop.lua` ร่วมกับตัวทดสอบในหน้าต่าง เมื่อบิลด์ด้วย `tools/defold/bundle.sh` จะตรวจรายการทรัพยากรของ Bob ด้วย `tests/check_defold_release.py` ทุกแพลตฟอร์ม โดยเก็บฉากเปิดเครื่องและเดโมของเกมไว้
- `tools/defold/build.sh` สร้าง collection กับ GUI สำหรับทดสอบใน `generated/` จากไฟล์จริงของเกม และเลือก `test/window.script` ผ่าน `window-test.settings` เฉพาะบิลด์ `build/default/` ตัวนี้รับ `mappy.args_file` สำหรับภาพนิ่งกับการจำลองสัมผัส ส่วน `main/headless.script` ใช้ `headless.settings` สำหรับ `build/headless/` ทั้งสองเรียกตัวรันรีเพลย์ได้ และใช้ `test/fixtures.lua` เมื่อต้องจัดสถานะเกมตามเคส
- `render/` render script วาด draw list ลง render target 224×288 แล้วขยายแบบ letterbox สี่เหลี่ยมของ overlay ผสมสีด้วย shader (`overlay_rects.fp`) ให้ตรงกับ SDL
- ข้อมูลเกม (`assets/data/*.tsv`) ถูกคัดลอกลง `generated/data/` และรวมลงผล build ด้วย `custom_resources` ลอจิกเปิดไฟล์ผ่าน `mappy/support/files.lua` (เกมอ่านด้วย `sys.load_resource` ตัวรันทดสอบอ่านจากดิสก์)
- ปุ่มตายตัวอยู่ในตาราง `BINDINGS` ของ `main/controls.lua` (จอย: D-pad/ก้านซ้าย เดินและเลื่อนเมนู, A ประตู, Start) ไม่อ่าน `joystick.ini` อนาคตจะมีเมนู option ตั้งปุ่มในเกม
- จอยบน Linux ที่รองรับการสั่นจะสั่น 115 ms เมื่อผู้เล่นเด้งแทรมโปลีน แทรมโปลีนขาด หรือโดนประตูฟาด ไม่สั่นตอนเดโม และหยุดเมื่อเปิด Pause หรือสลับไปหน้าต่างอื่น [gamepad_rumble.lua](main/gamepad_rumble.lua) ใช้ SDL2 ≥ 2.0.18 เฉพาะมอเตอร์ ถ้าไม่มีไลบรารีก็ยังใช้ปุ่มผ่าน Defold ได้ตามเดิม
- ถ้า `dmengine` แจ้ง `No gamepad map found` จอยจะส่งแต่ข้อมูลดิบ ไม่ส่งปุ่มที่เกมใช้ ให้เพิ่มผัง SDL ตาม GUID และแพลตฟอร์มใน [input/gamecontrollerdb.txt](input/gamecontrollerdb.txt) แล้วบิลด์ใหม่ เช่น `Generic X-Box pad` USB `2f24:00b7` บน Linux ตัวสร้างจะรวมผังนี้กับฐานเดิมของ Defold ไม่ต้องแก้ `generated/` เอง
- `mappy/support/` ตัวช่วยตัวเลขและตัวเขียน JSON ที่ต้องได้ผลตรงกับ C++ ทุกบิต

## ปุ่มบนจอสัมผัส

L-stick, ปุ่มประตู และปุ่ม MENU (เท่ากับ Start) แสดงบน Android, iOS, หน้าเว็บ `mappy.html` และเมื่อมีการแตะจอครั้งแรกบนเครื่องอื่น
ลองบนเดสก์ท็อปได้ด้วย `--config=mappy.touch_controls=1`

แตะครึ่งซ้ายของพื้นที่ใต้ภาพเกม (แนวนอนใช้พื้นที่ข้างภาพทางซ้าย) เพื่อวางฐานก้านตรงที่แตะ ยกเว้นปุ่ม MENU
ลากจากจุดนั้นเพื่อเดินหรือเลื่อนเมนู ยกนิ้วแล้วหัวก้านจะคืนกลาง ฐานอยู่ที่เดิมจนแตะจุดใหม่หรือหมุนจอ
แตะขอบก้านโดยไม่ลากจะไม่เดิน

- `mappy/support/touch_layout.lua` ตำแหน่งภาพเกมและปุ่ม, `mappy/support/touch_controls.lua` ปุ่มที่กดค้างอยู่
- `touch/touch.gui_script` วาดก้านและปุ่ม รับสัมผัสปุ่มประตูและ MENU ด้วย `vendor/defold_input/onscreen.lua` (Defold-Input 4.9.0 ไม่แก้ไข)
- `touch/*.png` วาดจาก `touch/controls.svg` ด้วย `node tools/defold/touch-images.js`
