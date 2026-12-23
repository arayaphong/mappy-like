# D017 Android profiling

Run `tools/defold/profile/build.sh android` from the repository root with the usual Defold environment.
The script makes a temporary project in the ignored build tree. Bob builds an ARM64 release
engine APK with a debug signature under `build/defold-profile/android`. Its package
`com.mappylike.game.profile.d017` is separate from the normal game. No data is uploaded by the probe.
For a desktop smoke test, use `tools/defold/profile/build.sh linux`.

Launch Mappy D017, leave it in the foreground without interacting and take a screenshot of
the final table after about 42 seconds. Note device model, Android version, refresh rate and
power mode. Repeat with a cold device if results vary. Stop the app and reopen for a new run.

Each column starts from a fixed seed with no player input. R1 is round 1, B3 is the bonus
round 3, R8 is round 8. Each gets two seconds of warmup and twelve seconds of recording.
The probe restarts a scene if the interval between updates exceeds one second, as can happen
when switching apps. The sample includes the normal progression after entering each scene.

- FPS and P50/P95/P99/MAX MS use wall time between Defold update calls. These intervals include
  scheduling and waits. They do not measure GPU presentation times.
- CPU MS uses the difference in process CPU time from os.clock divided by the number of
  intervals. This can include multiple threads and exceed wall time.
- LUA MB is the largest sampled Lua heap size in MiB, including measurement storage.
- GC OBS counts observations of a cleared weak reference, checked once per update.
  Multiple collections between checks can count as one. This does not measure pause time.

The test has no per-frame logging, forced collection or diagnostic overlay during sampling.
The frame sample array and weak reference introduce some overhead. Compare like-for-like runs.

## เทียบ D017 กับ D014 บน Pixel 11

ติดตั้ง D017 คู่กับ D014 ได้ ใช้โหมดพลังงานและอัตรารีเฟรชจอเดิม เปิดแอปทิ้งไว้ประมาณ 42 วินาทีโดยไม่ต้องกดปุ่ม แล้วเก็บภาพตารางสรุป เทียบ GC OBS, Lua สูงสุด, CPU และ P99 แยกตามฉากกับตาราง D014 ด้านล่าง หากค่าผันผวนให้พักเครื่องแล้ววัดซ้ำ ผลเทียบรวมการแก้ D015 และ D016 ด้วย

## D014 เทียบกับ D012 บน Pixel 11

ค่าจากภาพ D012 ที่เจ้าของงานส่งมา เก็บไว้เทียบกับการวัด D014 บนเครื่องเดิม
ให้ใช้โหมดพลังงานและการตั้งค่าจอเดิม ตัววัด D014 ใช้ช่วงเวลาและลำดับฉากเดียวกัน
ติดตั้งคู่กับ D012 ได้เพราะใช้ชื่อแพ็กเกจแยกกัน

| ฉาก | FPS | P50 / P95 / P99 (ms) | สูงสุด (ms) | CPU (ms/เฟรม) | Lua สูงสุด (MiB) | GC OBS |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| ด่าน 1 | 120.0 | 8.4 / 10.9 / 11.8 | 13.0 | 4.22 | 3.09 | 16 |
| โบนัส 3 | 120.0 | 8.4 / 10.6 / 11.4 | 13.1 | 3.81 | 3.03 | 11 |
| ด่าน 8 | 120.0 | 8.4 / 10.8 / 11.7 | 13.3 | 3.69 | 3.18 | 18 |

## ผล D014 บน Pixel 11

จากภาพสรุปที่เจ้าของงานส่งมา วัดฉากละ 12 วินาทีหลังอุ่นเครื่อง

| ฉาก | FPS | P50 / P95 / P99 (ms) | สูงสุด (ms) | CPU (ms/เฟรม) | Lua สูงสุด (MiB) | GC OBS |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| ด่าน 1 | 119.9 | 8.3 / 10.7 / 11.5 | 15.7 | 4.22 | 2.89 | 5 |
| โบนัส 3 | 120.0 | 8.3 / 10.4 / 11.2 | 14.3 | 3.84 | 2.90 | 6 |
| ด่าน 8 | 119.9 | 8.3 / 10.4 / 11.1 | 12.1 | 3.72 | 3.00 | 6 |

เทียบกับ D012 พบ GC OBS รวมลดจาก 45 เป็น 17 และ P99 ลดลงทุกฉาก
แต่เวลาสูงสุดเพิ่มขึ้นในด่าน 1 และโบนัส 3 ผลมาจากการวัดรุ่นละครั้งและรวมการเปลี่ยนแปลงของ D013 ด้วย

## ผล D017 บน Pixel 11

เจ้าของงานทดสอบและยืนยันว่าผ่าน ค่าจากภาพสรุปของ D017 ที่ `5c5d28d` ฉากละ 12 วินาที

| ฉาก | FPS | P50 / P95 / P99 (ms) | สูงสุด (ms) | CPU (ms/เฟรม) | Lua สูงสุด (MiB) | GC OBS |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| ด่าน 1 | 120.0 | 8.4 / 10.8 / 11.6 | 13.7 | 4.11 | 2.90 | 4 |
| โบนัส 3 | 119.9 | 8.4 / 10.5 / 11.3 | 13.0 | 3.72 | 2.90 | 4 |
| ด่าน 8 | 120.0 | 8.3 / 10.6 / 11.4 | 12.3 | 3.59 | 2.97 | 4 |

เทียบกับ D014 พบ GC OBS รวมลดจาก 17 เป็น 12 และเวลา CPU เฉลี่ยสามฉากลดจาก 3.93 เป็น 3.81 ms/เฟรม
ส่วน P95 และ P99 เพิ่มขึ้น 0.1–0.3 ms ข้อมูลรุ่นละรอบยังแยกผลของการแก้โค้ดออกจากความผันผวนระหว่างรอบไม่ได้

## วัดการสร้างข้อมูลชั่วคราวบนเครื่องพัฒนา

รันจากราก repo หลัง sync-assets ด้วยคำสั่ง `luajit -joff tests/defold_allocations.lua`
หากต้องการวัดโค้ดรุ่นอื่นให้ต่อท้ายด้วยพาธโฟลเดอร์ defold ของรุ่นนั้น
ใช้ LuaJIT ตัวเดียวกันทั้งสองครั้งเพื่อเทียบได้ ผลชุดนี้จำลองการเรียก update ที่ 120 Hz
แทนที่ API ของเอนจินด้วยฟังก์ชันจำลอง และหยุด GC ระหว่างเก็บตัวอย่างครั้งละหนึ่งวินาที
รายงานปริมาณการจัดสรรเฉลี่ยต่อ update แยกจากขนาด heap สูงสุดและจำนวนครั้งที่ GC ทำงานบนมือถือ
การเก็บตารางไว้ใช้ซ้ำอาจทำให้มีหน่วยความจำที่เกมยังถืออยู่เพิ่มขึ้น

## D018 ตรวจการจัดสรรหน่วยความจำถดถอย

รัน `make test-defold-allocations` จากราก repo เพื่อเตรียม assets แล้วตรวจด้วย LuaJIT โดยไม่ต้องเปิดหน้าต่างหรือบิลด์ APK คำสั่งนี้แยกจาก `make test-defold` เพื่อให้เทียบในสภาพแวดล้อมเดียวกันได้ ตัวเลข Pixel 11 ใช้ประกอบการวิเคราะห์เท่านั้น

[ตัววัด](../../../tests/defold_allocations.lua) ใช้ `luajit -joff` และ seed 2 จำลอง 120 Hz อุ่น 2 วินาที วัด 12 วินาทีต่อรอบ หยุด GC ครั้งละ 1 วินาที รายงานค่าต่ำสุด ค่ากลาง และค่าสูงสุดของค่าเฉลี่ยรายรอบ ตรวจค่ามัธยฐานจาก 3 รอบก่อนปัดเศษ หากเกินเพดานจะรายงานทุกจุดที่เกินพร้อมส่วนต่างเป็นไบต์และจบด้วยรหัส 1

- R1, B3 และ R8 วัดต่อการเรียก game.update หนึ่งครั้ง รวมงานสร้าง mesh
- layout วัดต่อการเรียก touch.layout และ touch.picture_rect อย่างละหนึ่งครั้งที่ 412×915 ใช้ตารางจำลองพื้นที่ปลอดภัยชุดเดิม ขอบทั้งสี่เป็นศูนย์ ไม่รวมการสร้างตารางโดยเอนจินจริง

### ค่าอ้างอิง D017

โค้ดเกม `5c5d28d` วัดด้วยตัววัด D018 บน LuaJIT 2.1.1737090214 Linux x64 GC64 เปิดโปรเซสใหม่ 5 ชุด ชุดละ 3 รอบ รวม 15 รอบต่อรายการ

| รายการ | หน่วย | ต่ำสุด | มัธยฐาน | สูงสุด | เพดาน |
| --- | --- | ---: | ---: | ---: | ---: |
| R1 | ไบต์ต่อ update | 2429.233 | 2429.233 | 2433.678 | 2464 |
| B3 | ไบต์ต่อ update | 2486.953 | 2486.953 | 2486.953 | 2512 |
| R8 | ไบต์ต่อ update | 3144.703 | 3144.703 | 3145.808 | 3168 |
| layout | ไบต์ต่อคู่ | 0 | 0 | 0 | 16 |

ช่วงแกว่งกว้างสุดประมาณ 4.45 ไบต์ใน R1 จึงเผื่อความแกว่งอย่างน้อยสามเท่าโดยใช้ 16 ไบต์ บวกกับค่าสูงสุดของแต่ละรายการแล้วปัดขึ้นเป็นพหุคูณของ 16 ยังตรวจจับตารางเปล่าที่เพิ่มทุกครั้งได้บนระบบนี้ หากเปลี่ยนรุ่น LuaJIT หรือสถาปัตยกรรมให้วัดโค้ดอ้างอิงซ้ำบนระบบนั้นก่อนสรุปสาเหตุ หลีกเลี่ยงการขยับเพดานตามผลของโค้ดที่กำลังตรวจ

### ตรวจตัวตรวจและเทียบย้อนหลัง

เมื่อชุดปกติผ่าน Make จะรัน [การทดสอบตัวตรวจ](../../../tests/check_defold_allocation_guard.py) ด้วยโมดูลชั่วคราวที่เพิ่มตารางเปล่า 32 ตัวต่อ update เฉพาะ B3 และต่อคู่ layout ต้องได้รหัส 1 พร้อมรายงานเกินเฉพาะสองรายการนี้ จึงถือว่าตัวตรวจทำงานถูกต้อง ไฟล์เกมไม่เปลี่ยน

หลังเตรียม assets แล้ว ใช้ `luajit -joff tests/defold_allocations.lua --check` เพื่อตรวจเฉพาะงบ หรือเติมพาธโฟลเดอร์ defold ของรุ่นอื่นต่อท้ายเพื่อเทียบย้อนหลัง ถ้าไม่มี `--check` จะรายงานรอบเดียวโดยไม่ตัดสินผล
