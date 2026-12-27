# defold/: Mappy บน Defold

[แผนหลัง D014 และลำดับงาน D015–D019](../docs/defold-after-d014.md)

[D060 วัดเฟรมและเวลาวาดโมเดล 3D บน Android และ Linux ที่ 1×, 2× และ 4×](../tools/defold/profile/README.md)

โปรเจกต์หลักอยู่ใน `defold/` บนสาขา `main` ดู [โครงสร้างระบบ](../docs/defold-port-plan.md)

**ก่อนบิลด์ครั้งแรกหลัง checkout** ทำตาม[ขั้นตอนตั้งค่า](../docs/setup.md) วางไฟล์ `mappy.zip` ที่คุณมีสิทธิ์ใช้ที่ราก repository แล้วรัน `npm ci --prefix tools/house-svg` ตามด้วย `npm ci --prefix tools/meowky-3d` และ `make rip-assets` จากราก repository ก่อนใช้คำสั่งด้านล่าง รวมถึงก่อนสร้างไฟล์สำหรับ Editor ภาพและเสียงใน `assets/` อยู่เฉพาะในเครื่อง

```bash
tools/defold/build.sh                 # sync assets แล้ว build ทั้งเกมและตัวรันทดสอบ
python3 tests/check_defold_support.py # เทสต์หน่วยของ mappy/support/
python3 tests/check_defold_profile.py # ตรวจชุดวัด D060 ที่ 60 และ 120 Hz ด้วยนาฬิกาจำลอง
python3 tests/check_defold_schema.py  # เทียบชนิดข้อมูลกับผลที่บันทึกจาก Defold
python3 tools/intent-check.py verify --all --program tools/defold/mappy-headless
python3 tools/defold/progress.py      # สเต็ปที่ตรงแล้ว เทียบกับ 149,745
MAPPY_DEFOLD_LUAJIT=1 python3 tools/intent-check.py verify idle --program tools/defold/mappy-headless  # รันใน luajit ไม่ต้อง build
python3 tests/check_defold_pause.py   # ตรวจลำดับคำสั่งของเมนูพัก
python3 tests/check_defold_touch.py   # ปุ่มบนจอสัมผัสในหน้าต่างเกมจริง (ต้องมี xvfb-run)
python3 tools/defold/still-diff.py --set  # ตรวจภาพนิ่ง 86 ภาพกับ SHA-256
"$DEFOLD_DIR/dmengine" defold/build/default/game.projectc   # เล่นในหน้าต่าง
make test-defold-allocations         # D018 ตรวจการจัดสรร 3 ฉากและตำแหน่งปุ่ม พร้อมทดสอบตัวตรวจ
luajit -joff tests/defold_allocations.lua # วัดการจัดสรรหน่วยความจำ Lua ในลูปเกมที่จำลอง 120 Hz
make test-defold                      # ด่านตรวจทั้งหมด (ราว 2–3 นาที)
make test-defold-2x                   # บิลด์และตรวจรุ่นทดลอง 448×576 ด้วย xvfb-run และ ImageMagick
make test-defold-4x                   # บิลด์และตรวจรุ่นทดลอง 896×1152 ด้วยเครื่องมือชุดเดียวกัน
tools/defold/bundle.sh                # เกมแบบรันเดี่ยวของ Linux, Windows, macOS ลง build/defold-bundle/
tools/defold/bundle.sh wasm-web       # เกมบนเว็บ: เปิด build/defold-bundle/wasm-web/mappy.html ในเบราว์เซอร์ได้เลย
tools/defold/bundle.sh --2x wasm-web  # รุ่นทดลองอยู่ที่ build/defold-2x/wasm-web/mappy.html
tools/defold/bundle.sh --4x wasm-web  # รุ่นทดลองอยู่ที่ build/defold-4x/wasm-web/mappy.html
tools/defold/bundle.sh arm64-android  # APK ของ Android: build/defold-bundle/arm64-android/Mappy/Mappy.apk
```

- `divergences.yaml` ทะเบียนความต่างที่ตั้งใจจาก baseline ทุกการเปลี่ยนวิธีเล่น ภาพ หรือเสียงต้องลงที่นี่ ดู [docs/defold-divergences.md](../docs/defold-divergences.md)
- `generated/` สร้างโดย `tools/defold/sync-assets.py` และอยู่นอก Git ถ้าเปิดด้วย editor ให้รัน `build.sh` (หรือ `sync-assets.py`) ก่อน
- `mappy/` ลอจิกของเกมเป็น Lua ล้วน แยกเป็น `core/`, `app/`, `scenes/`, `world/` และ `support/` ห้ามเรียก API ของเอนจินในส่วนนี้
- `main/game.script` เป็นทางเข้าเกมสำหรับ editor และ Release ใช้ `main/game_loop.lua` ร่วมกับตัวทดสอบในหน้าต่าง เมื่อบิลด์ด้วย `tools/defold/bundle.sh` จะตรวจรายการทรัพยากรของ Bob ด้วย `tests/check_defold_release.py` ทุกแพลตฟอร์ม โดยเก็บฉากเปิดเครื่องและเดโมของเกมไว้
- `tools/defold/build.sh` สร้าง collection กับ GUI สำหรับทดสอบใน `generated/` จากไฟล์จริงของเกม และเลือก `test/window.script` ผ่าน `window-test.settings` เฉพาะบิลด์ `build/default/` ตัวนี้รับ `mappy.args_file` สำหรับภาพนิ่งกับการจำลองสัมผัส ส่วน `main/headless.script` ใช้ `headless.settings` สำหรับ `build/headless/` ทั้งสองเรียกตัวรันรีเพลย์ได้ และใช้ `test/fixtures.lua` เมื่อต้องจัดสถานะเกมตามเคส
- `render/` วาดเกมทั้งฉากรวมข้อความลงภาพ 224×288 แล้วขยายแบบ letterbox สี่เหลี่ยมของเมนูพักผสมสีด้วย shader (`overlay_rects.fp`)
- รุ่นทดลอง D049 (`--2x`) วาดที่ 448×576 และ D050 (`--4x`) วาดที่ 896×1152 สร้างแอตลาสจาก SVG ตามความละเอียดของแต่ละรุ่นใน `build/defold-2x/project/` และ `build/defold-4x/project/` แยกจากรุ่นปกติกับ Editor รุ่น 4× ต้องรองรับเท็กซ์เจอร์ 4096×4096 ซึ่งใช้หน่วยความจำ 64 MiB เฉพาะแอตลาส RGBA
- ทุกรุ่นใช้พิกัดเกม 224×288 ตำแหน่งปุ่มเดิม และใส่สแกนไลน์ในขั้นสุดท้ายเมื่อพื้นที่เกมกว้างตั้งแต่ 672 พิกเซล รุ่น 2× และ 4× ใช้การกรองแบบเชิงเส้นเมื่อแสดงในพื้นที่แคบกว่านั้น ตัวทดสอบภาพนิ่งรองรับ `unfiltered=True` ใน `defold_picture` เพื่อเก็บภาพก่อนกรองที่ขนาดเดียวกับภาพภายใน
- ข้อมูลเกม (`assets/data/*.tsv`) ถูกคัดลอกลง `generated/data/` และรวมลงผล build ด้วย `custom_resources` ลอจิกเปิดไฟล์ผ่าน `mappy/support/files.lua` (เกมอ่านด้วย `sys.load_resource` ตัวรันทดสอบอ่านจากดิสก์)
- ปุ่มตายตัวอยู่ในตาราง `BINDINGS` ของ `main/controls.lua` (จอย: D-pad/ก้านซ้าย เดินและเลื่อนเมนู, A ประตู, Start) ไม่อ่าน `joystick.ini` อนาคตจะมีเมนู option ตั้งปุ่มในเกม
- จอยบน Linux ที่รองรับการสั่นจะสั่น 115 ms เมื่อผู้เล่นเด้งแทรมโปลีน แทรมโปลีนขาด หรือโดนประตูฟาด ไม่สั่นตอนเดโม และหยุดเมื่อเปิด Pause หรือสลับไปหน้าต่างอื่น [gamepad_rumble.lua](main/gamepad_rumble.lua) ใช้ SDL2 ≥ 2.0.18 เฉพาะมอเตอร์ ถ้าไม่มีไลบรารีก็ยังใช้ปุ่มผ่าน Defold ได้ตามเดิม
- ถ้า `dmengine` แจ้ง `No gamepad map found` จอยจะส่งแต่ข้อมูลดิบ ไม่ส่งปุ่มที่เกมใช้ ให้เพิ่มผัง SDL ตาม GUID และแพลตฟอร์มใน [input/gamecontrollerdb.txt](input/gamecontrollerdb.txt) แล้วบิลด์ใหม่ เช่น `Generic X-Box pad` USB `2f24:00b7` บน Linux ตัวสร้างจะรวมผังนี้กับฐานเดิมของ Defold ไม่ต้องแก้ `generated/` เอง
- `mappy/support/` ตัวช่วยตัวเลขและตัวเขียน JSON ที่ต้องได้ผลตรงกับ C++ ทุกบิต

## การวาดภาพหลัง D061

[drawlist_renderer.lua](main/drawlist_renderer.lua) รับรายการวาดจาก `game_loop` กำหนดลำดับชั้นภาพ และส่งสถานะ `shown` ให้ [mappy.render_script](render/mappy.render_script) ใช้ตารางเดิมทุกครั้ง เมื่อมีภาพเคลื่อนไหว `interpolating` จะบอกให้วาดซ้ำระหว่างสเต็ปโดยใช้รายการเดิม

| โมดูล | หน้าที่ |
| --- | --- |
| [batch.lua](main/renderer/batch.lua) | สร้าง quad เก็บบัฟเฟอร์ และส่งเฉพาะ mesh ที่เปลี่ยนหรือจำเป็นต้องส่งซ้ำ |
| [sprites.lua](main/renderer/sprites.lua) | อ่านแอตลาส เลือกภาพตามเวลา วาดพื้นกับดักและป้ายนีออน |
| [actors.lua](main/renderer/actors.lua) | จัดท่าและตำแหน่งตัวละครทั้งสี่ชนิด รวมถึงการใช้โมเดลเหมียวกี้ซ้ำ |
| [doors.lua](main/renderer/doors.lua) | จัดตำแหน่งและมุมเปิดของประตู B และ D |
| [trampolines.lua](main/renderer/trampolines.lua) | วาดแนวแทรมโปลีนตามเวลาและความละเอียด |
| [ui.lua](main/renderer/ui.lua) | ใช้ label ซ้ำ วาดเส้นคั่น และส่งสี่เหลี่ยมเมนูพักให้ shader |

### การวาดโกโร่และเหมียวกี้ (D062)

[cat_actor.lua](mappy/world/cat_actor.lua) อัปเดต AI ฟิสิกส์ และเวลาเคลื่อนไหวของแมว เมื่อถูกพัดหรือโดนระฆัง ตัวละครจะเก็บท่าก่อนเปลี่ยนสถานะไว้ แม้ในสเต็ปที่เกมข้ามการวาด

[cat_draw.lua](mappy/world/cat_draw.lua) อ่านสถานะเพื่อเลือกเฟรมสไปรต์สำหรับรีเพลย์ ท่าโมเดล ทิศทาง ป้ายคะแนน และตำแหน่งตรงช่องหลังคา การเรียก `cat:emit_draw(...)` ซ้ำต้องไม่เปลี่ยนสถานะของแมว ทั้งสองส่วนใช้เวลาและพิกัดร่วมกันจาก [cat_rules.lua](mappy/world/cat_rules.lua) แล้ว [actors.lua](main/renderer/actors.lua) จึงนำคำสั่งวาดไปจัดโมเดลใน Defold

ตรวจการวาดซ้ำและการหยุดท่าขณะกะพริบด้วย `luajit tests/defold_cat_draw_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

### การวาดแมปปี้ในด่านปกติ (D065)

[mappy_actor.lua](mappy/world/mappy_actor.lua) ดูแลการเคลื่อนที่ การชน และเวลาของแต่ละท่า หลังประตูขยับ `finish_walk_step` จะนับระยะที่เดินได้จริงและเก็บตำแหน่งก่อนกล้องเลื่อน เกมจึงยังนับก้าวเมื่อกล้องตามตัวละคร และหยุดเท้าเมื่อติดประตู

[mappy_draw.lua](mappy/world/mappy_draw.lua) อ่านสถานะผ่าน `pose_index`, `motion` และ `emit_draw` โดยไม่เดินเวลา เฟรมสไปรต์เดียวกันอาจตรงกับหลายท่า เช่น ตอนเข้าฉากและตอนถูกจับใช้เฟรม 9 เหมือนกัน เฉพาะตอนถูกจับจึงใช้เวลา `caught_sec` ของ M06 รวมถึงตอนที่ค่านี้เป็นศูนย์

[mappy_rules.lua](mappy/world/mappy_rules.lua) รวมวิธีนับสเต็ป สถานะลอยตัว และการคำนวณตำแหน่งบนจอ ทั้งสองปลายของก้าว M02 ใช้ระยะเยื้อง 2 พิกเซลตอนเข้าฉากเหมือนกัน ตำแหน่งโมเดลเก็บเศษพิกเซลไว้สำหรับวาดระหว่างสเต็ป ส่วนสไปรต์ในรีเพลย์ใช้พิกัดจำนวนเต็ม

ตรวจการวาดซ้ำ การหยุดท่า และการข้ามภาพด้วย `luajit tests/defold_mappy_draw_check.lua` ตรวจจังหวะ M01–M06 ขณะเล่นด้วย `luajit tests/defold_mappy_check.lua` ทั้งคู่รวมอยู่ใน `make test-defold`

### การวาดคฤหาสน์และลำดับชั้นภาพ (D066)

[mansion_world.lua](mappy/world/mansion_world.lua) ดูแลสถานะและการเล่น เมื่อโหลดด่านจะคัดลอกผังแล้วให้ [mansion_structure.lua](mappy/world/mansion_structure.lua) เตรียมช่วงคานที่เว้นช่องพื้นกับดักและส่วนบนของผนังที่มีข้อต่อไว้ครั้งเดียว เมื่อกล้องเลื่อนหรือทางเข้าเปิด ส่วนวาดจะเลือกชิ้นที่มองเห็นและตัดผนังตามสถานะปัจจุบัน โดยคงฐานอิฐใต้ทางเข้าไว้

เมื่อเกิดใหม่หลังใช้ Power Door ฟังก์ชัน `spend_power_door` ใน [mansion_layout.lua](mappy/world/mansion_layout.lua) เปลี่ยนประตูและรอยบากบนคานที่ตรงกับบานพับในผังของรอบนั้น ส่วนวาดอ่านรอยบากจากผังนี้ทุกครั้ง การโหลดด่านใหม่จึงได้ประตูตามผังต้นฉบับ

[mansion_draw.lua](mappy/world/mansion_draw.lua) เพิ่มคำสั่งลงในรายการวาดของฉากผ่าน `world:emit_draw(...)` แมวที่ซ่อนอยู่จะอยู่หลังของสะสม แมวที่ตกใจอยู่นอกที่ซ่อนจะอยู่หลังแมปปี้ ส่วนแมวตัวอื่นอยู่ด้านหน้า หลังคาทั้งสองแถบวาดทับตัวละครที่ปล่อง ฉากที่วาด HUD เองส่ง `false` เป็นอาร์กิวเมนต์ที่สองได้ ส่วน GAME OVER ใช้ `world:emit_cats(...)` เพื่อวาดเฉพาะเหมียวกี้ด้วยกล้องของฉาก

ตรวจผนัง ทางเข้าคฤหาสน์ รอยบากหลังเกิดใหม่ ลำดับการวาด และการหยุดท่าด้วย `luajit tests/defold_mansion_draw_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

### ระฆังและพื้นกับดัก (D067)

[mansion_world.lua](mappy/world/mansion_world.lua) กำหนดลำดับการเล่นและเรียก [mansion_hazards.lua](mappy/world/mansion_hazards.lua) ที่จุดเดิมในแต่ละสเต็ป

1. หลังแมปปี้เดิน ตรวจตำแหน่งเท้าบน [พื้นกับดัก](mappy/world/trap_floor.lua) หลุมที่เปิดอยู่ทำให้ตกทันที ส่วนแผ่นที่ยังปิดจะเปิดเมื่อเหยียบครบสองช่องแล้วเดินพ้นแผ่น
2. ก่อนแมวเคลื่อนที่ อัปเดตป้ายคะแนนเดิมแล้วขยับ [ระฆัง](mappy/world/bell.lua) ถ้าโดนแมวหลายตัวพร้อมกัน ให้ตรวจโกโร่ก่อนเหมียวกี้
3. หลังแมวกับโกเซ็นโซ่เคลื่อนที่ ตรวจการตกหลุมและการลงพื้นของแมว แล้วจึงนับเวลาปิดหลุม

ระฆังโดนโกโร่ได้ 1,000 คะแนน ระฆังโดนเหมียวกี้หรือเหมียวกี้ตกหลุมถึงพื้นได้ 300 คะแนน ป้ายเริ่มแสดงและให้คะแนนในสเต็ปถัดไป ตัวจับเวลาป้ายจึงต้องเดินต่อแม้ในด่านที่ไม่มีระฆัง เมื่อเกิดใหม่จะล้างป้ายที่ค้างไว้และคงสถานะของระฆังกับพื้นกับดักจนกว่าจะโหลดด่านใหม่

ตรวจลำดับการชน การให้คะแนน ขอบหลุมทั้งสองทิศ และจังหวะเปิดปิดด้วย `luajit tests/defold_mansion_hazards_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

### การเลือกประตูและการกระแทกตัวละคร (D068)

[mansion_doors.lua](mappy/world/mansion_doors.lua) เลือกบานพับที่ใกล้ที่สุดบนชั้นเดียวกันในทิศที่แมปปี้หันก่อนเริ่มก้าว ใช้ตำแหน่งหลังเดินและขอบกล้องเพื่อกำหนดระยะกด ถ้าบานพับอยู่ตำแหน่งเดียวกันให้เลือกบานแรกตามลำดับในผัง

เมื่อผู้เล่นกดประตู [mansion_world.lua](mappy/world/mansion_world.lua) ตรวจผลสองครั้งในสเต็ปเดียวกัน

1. ก่อนตรวจการจับ ให้ [mappy_actor.lua](mappy/world/mappy_actor.lua) คำนวณทิศกระแทกโดยใช้สำเนาเฉพาะบานที่กดและอ่านสถานะบานอื่นตามลำดับเดิม ช่วงนี้ยังไม่มีการขยับบานจริง ให้คะแนน หรือส่งแรงสั่น
2. หลังตัวละครเคลื่อนที่ จึงกดประตูจริง ตรวจการกระแทกแมวและแมปปี้ และปล่อยก้าวที่ติดอยู่ถ้าประตูเปิดไปตามทิศเดิน แมวที่เพิ่งเข้าระยะตอนประตูปิดจะได้คะแนนในสเต็ปถัดไป

[door.lua](mappy/world/door.lua) ดูแลจังหวะบาน การปล่อยคลื่น และเวลาเล่นเสียงของ Power Door การเรียก `door:update(dt)` คืนผลแยกแต่ละครั้ง ส่วนเกมใช้ `door:update(dt, events)` แล้วอ่านผลให้เสร็จก่อนใช้ตารางเดิมกับบานถัดไป

ตรวจขอบจอ จังหวะหันกลับและกดพร้อมกัน การถูกจับ การให้คะแนน และการปล่อยคลื่นทั้งสองทิศด้วย `luajit tests/defold_mansion_doors_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

### คลื่น Power Door และคะแนน (D069)

[mansion_wave.lua](mappy/world/mansion_wave.lua) ตรวจว่าแมวตัวไหนถูกพัด จัดคิวกลับทางปล่อง และส่งคะแนนเข้า HUD ส่วน [microwave.lua](mappy/world/microwave.lua) ดูแลการเคลื่อนที่ของคลื่นและป้ายคะแนน

1. ก่อนอัปเดตแมว ให้เลื่อนคลื่นและป้ายตามตำแหน่งกล้องที่คาดไว้ [camera.lua](mappy/world/camera.lua) คำนวณตำแหน่งนี้โดยไม่ต้องคัดลอกกล้อง ถ้าไม่มีคลื่นหรือป้ายให้ข้ามขั้นนี้
2. หลังประตูขยับ ให้ตรวจการชนในขอบจอปัจจุบันก่อนเลื่อนกล้อง คลื่นที่เพิ่งออกจากประตูจึงพัดแมวได้ทันที
3. เมื่อคลื่นพ้นจอ ให้หยุดเสียงแม้ไม่ได้พัดแมว ถ้ามีแมวที่เกมควบคุมด้วย AI ถูกพัด ให้จัดคิวเหมียวกี้ก่อนโกโร่ตามลำดับเกิดในแต่ละกลุ่ม แล้วขึ้นป้ายคะแนนทันที ถ้าโกโร่ติดมาด้วยให้คูณสอง แมวที่เดินตามบทสาธิตไม่นับคะแนนและไม่เข้าคิว
4. บวกคะแนนครั้งเดียวตอนเริ่มสเต็ปถัดไปที่เวลาเดิน รวมถึงช่วงที่แมปปี้ถูกจับหรือผ่านด่านแล้ว ระหว่างรอคลื่นและป้ายพ้นจอ กล้องจะหยุดนิ่ง แมวที่กำลังถูกพัดและแมวที่รอเข้าปล่องยังอัปเดตต่อ

ตรวจการชนเมื่อกล้องเลื่อน คิวกลับทางปล่อง คะแนน ชีวิตพิเศษ และจังหวะรอทั้งสองทิศด้วย `luajit tests/defold_mansion_wave_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

## ลำดับการเล่น (D063)

[play_scene.lua](mappy/scenes/play_scene.lua) ดูแลสถานะของเกมและส่งเวลาที่เหลือให้ช่วงถัดไปในคำสั่ง `advance` ครั้งเดียวกัน แต่ละช่วงคืนเวลาที่ใช้ไม่หมด เมื่อต้องเปลี่ยนช่วงให้เรียก `change_phase` เพื่อเริ่มจับเวลาช่วงใหม่ที่ศูนย์

| โมดูล | หน้าที่ |
| --- | --- |
| [entry.lua](mappy/scenes/play/entry.lua) | เริ่มเดโม เดินเข้าคฤหาสน์ ขึ้นป้าย READY และเตรียมตัวละคร |
| [active.lua](mappy/scenes/play/active.lua) | รับการควบคุม เดินเกม ตัดสินกรณีเก็บของชิ้นสุดท้ายพร้อมโดนจับ และจัดการ HURRY |
| [death.lua](mappy/scenes/play/death.lua) | จัดการเมื่อโดนจับ หักชีวิต และจบเกม |
| [rounds.lua](mappy/scenes/play/rounds.lua) | ผ่านด่านปกติ เข้าและออกจากด่านโบนัส ส่งต่อคะแนนกับชีวิต |
| [view.lua](mappy/scenes/play/view.lua) | อ่านสถานะเพื่อสร้างรายการวาดภาพและ HUD |
| [timing.lua](mappy/scenes/play/timing.lua) | เก็บเวลาที่หลายช่วงใช้ร่วมกันและคำนวณจังหวะกะพริบ 1UP |

`ready_from_` จำช่วงที่เพิ่งจบจนกว่าจะเริ่มเล่นต่อ เวลาต่อไปนี้นับเป็นสเต็ปจำลองตั้งแต่เข้า `respawn_ready` หลังป้ายจบ เกมใช้เวลาเตรียมฉากอีก 126 สเต็ปในทั้งสามกรณี

| ช่วงที่จบ | เริ่มแสดง READY | เริ่มแสดง ROUND | จบช่วงป้าย |
| --- | ---: | ---: | ---: |
| เสียชีวิต `caught_and_death` | 2 | 63 | 124 |
| ผ่านด่านปกติ `round_clear` | ไม่แสดง | 3 | 64 |
| จบโบนัส `bonus_round` | ไม่แสดง | 0 | 61 |

ตรวจลำดับป้ายและการส่งต่อเวลาครึ่งสเต็ปด้วย `luajit tests/defold_play_phases_check.lua` จากรากโปรเจกต์ หรือรันพร้อมชุด `make test-defold`

### การวาดด่านโบนัสและ HUD (D064)

[bonus_round_scene.lua](mappy/scenes/bonus_round_scene.lua) ดูแลการเคลื่อนที่ การชน การเปลี่ยนช่วง และการให้คะแนน ส่วน `scene:collect_draw_commands(out)` อ่านสถานะเดิมซ้ำได้โดยไม่เดินเวลา เพิ่มคะแนน หรือเปลี่ยนรอบ

| โมดูล | หน้าที่ |
| --- | --- |
| [bonus/view.lua](mappy/scenes/bonus/view.lua) | วาดฉาก แทรมโปลีน ตัวละคร และลูกโป่งตามลำดับ เปิดช่องผนังซ้ายเมื่อลูกโป่งใหญ่แตก |
| [bonus/hud.lua](mappy/scenes/bonus/hud.lua) | วาดป้ายแนะนำ แถบคะแนน ชีวิต ธงรอบ และตาราง EARNINGS ใช้สำเนา HUD สำหรับการกะพริบของ 1UP และการแสดงธงรอบถัดไป |
| [bonus/rules.lua](mappy/scenes/bonus/rules.lua) | เก็บจุดหยุดกล้อง เวลาที่ใช้ร่วมกัน และค่าคะแนนของลูกโป่งกับ PERFECT |

นับจากสเต็ป 0 ของ `bonus_tally` ฉากหลังหายไปก่อน ตัวละครและลูกโป่งที่เหลือค้างอีกหนึ่งสเต็ป ยอดรวมปรากฏที่สเต็ป 444 เกมบวกคะแนนและตรวจชีวิตเพิ่มที่ 486 ธงรอบถัดไปขึ้นที่ 577 โดยเลขรอบที่เล่นยังคงเดิมจนจบโบนัส

ตรวจการวาดซ้ำและจังหวะเปลี่ยนป้ายด้วย `luajit tests/defold_bonus_view_check.lua` จากรากโปรเจกต์ ตรวจการชน การตกปล่อง และการให้คะแนนด้วย `luajit tests/defold_bonus_check.lua` ทั้งคู่รวมอยู่ใน `make test-defold`

## ปุ่มบนจอสัมผัส

L-stick, ปุ่มประตู และปุ่ม MENU (เท่ากับ Start) แสดงบน Android, iOS, หน้าเว็บ `mappy.html` และเมื่อมีการแตะจอครั้งแรกบนเครื่องอื่น
ลองบนเดสก์ท็อปได้ด้วย `--config=mappy.touch_controls=1`

แตะครึ่งซ้ายของพื้นที่ใต้ภาพเกม (แนวนอนใช้พื้นที่ข้างภาพทางซ้าย) เพื่อวางฐานก้านตรงที่แตะ ยกเว้นปุ่ม MENU
ลากจากจุดนั้นเพื่อเดินหรือเลื่อนเมนู ยกนิ้วแล้วหัวก้านจะคืนกลาง ฐานอยู่ที่เดิมจนแตะจุดใหม่หรือหมุนจอ
แตะขอบก้านโดยไม่ลากจะไม่เดิน

- `mappy/support/touch_layout.lua` ตำแหน่งภาพเกมและปุ่ม, `mappy/support/touch_controls.lua` ปุ่มที่กดค้างอยู่
- `touch/touch.gui_script` วาดก้านและปุ่ม รับสัมผัสปุ่มประตูและ MENU ด้วย `vendor/defold_input/onscreen.lua` (Defold-Input 4.9.0 ไม่แก้ไข)
- `touch/*.png` วาดจาก `touch/controls.svg` ด้วย `node tools/defold/touch-images.js`
