# แผนพอร์ต `reimpl/` ไป Defold

สถานะ: **อนุมัติแล้ว เฟส 0–2 เสร็จ** (เขียน 2026-12-21 บนสาขา `defold` ที่แตกจาก `main` `dad6e7a`; เจ้าของงานอนุมัติทั้งแผนและข้อเสนอทั้ง 7 ข้อในข้อ 14 เมื่อ 2026-12-21 ผลของแต่ละเฟสอยู่ท้ายหัวข้อเฟสนั้นในข้อ 11)

แผนนี้นำเกมใน `reimpl/` (C++17 + SDL2) ไปเขียนใหม่บน Defold 1.14.2 ด้วย Lua ให้พฤติกรรมเหมือนเดิมทุกสเต็ป ตามแกนข้อ 2 ของ [roadmap](roadmap.md) ("เริ่มด้วย SDL2 แล้วพอร์ตไปเกมเอนจิน สนใจ Defold") และตามคู่มือข้อ 4 ของ [แผนชุดทดสอบเจตนา](intent-baseline-plan.md) ที่เตรียมฐานอ้างอิงไว้สำหรับการพอร์ตโดยเฉพาะ วิธีติดตั้งเครื่องมือ Defold อยู่ใน [setup](setup.md) หัวข้อ 8

## 1. เป้าหมาย

ผลลัพธ์คือโปรเจกต์ Defold ที่เล่นในหน้าต่างได้ครบ (คีย์บอร์ด จอย เสียง เมนู Pause โหมดเล่นฟรี) และผ่านเกณฑ์ชุดเดียวกับ `reimpl/` โดยไม่อัดฐานอ้างอิงใหม่

| เกณฑ์ | วิธีตรวจ | ค่าที่ต้องได้ |
| --- | --- | --- |
| เจตนาของเกม (state, draw 8 เลเยอร์, sfx) | `python3 tools/intent-check.py verify --all --program tools/defold/mappy-headless` | 57/57 เคส 149,745 สเต็ป เทียบกับ `tests/intent/` ชุดเดิม |
| กฎเปลี่ยนสถานะ | `python3 tools/transition-matrix.py check --program tools/defold/mappy-headless` | Layer 1A 81/81, Layer 1B 30/30, Layer 2 63/63, 0 violations |
| ภาพจากตัววาดของ Defold | ภาพนิ่งชุดตัวอย่าง เทียบกับเฟรมเดียวกันของ `reimpl/mappy --dump-frames` (เฟส 5) | ตรงทุกพิกเซล |
| โค้ดสะอาด | `python3 tests/check_defold_clean_source.py`: กฎเดียวกับ `tests/check_range_and_assets.py --clean-source-only` (อ่าน pattern จากไฟล์นั้น) ใช้กับไฟล์ใน `defold/` และตรวจว่า `defold/mappy/` ไม่เรียก API ของ Defold | ไม่พบคำต้องห้าม |

ภาพที่ตรงกับ `reimpl/` ทุกพิกเซลย่อมตรงกับ master ในช่วงที่ `reimpl/` ตรงอยู่แล้ว จึงไม่ต้องเทียบ Defold กับ MAME โดยตรง

สถานะฐานอ้างอิงตอนเขียนแผน: `make test-intent` บน `dad6e7a` ผ่านครบทั้ง 5 ด่าน (57/57 เคส 149,745 สเต็ป ใช้เวลา 72 วินาที) บนเครื่อง cloud ของ session

### ไม่อยู่ในรอบนี้

- **`reimpl/control-setup` (TUI ตั้งปุ่ม) และ `joystick.ini`** ใช้ input binding ของ Defold กับฐานข้อมูลจอยที่มากับ engine แทน ถ้าต้องการให้ผู้เล่นเปลี่ยนปุ่มเอง ทำเป็นหน้าตั้งค่าในเกมภายหลัง
- **การสั่นจอย** ตอนจบเฟส 5 พอร์ตเฉพาะคิว `RumbleEvent` แล้วเพิ่มการสั่นโทรศัพท์ Android วันที่ 2026-12-23 และ[จอยบน Linux ผ่าน SDL2](../defold/main/gamepad_rumble.lua) วันที่ 2026-12-24 ใช้เหตุการณ์ชุดเดียวกัน
- **`--record-input` และ `tools/replay-check.py`** ทำหลังเกณฑ์หลักผ่าน
- **bundle สำหรับ HTML5 มือถือ และ console** ทำหลังจบแผนนี้ และต้องทดสอบความเร็วกับความแม่นของตัวเลขแยกต่างหาก
- **การแก้เกมเพลย์ ภาพ หรือเสียง** รอบนี้พอร์ตให้เหมือนเท่านั้น

## 2. หลักการ

1. **`reimpl/` เป็นต้นแบบตลอดการพอร์ต** ฐานอ้างอิงใน `tests/intent/` มาจาก `reimpl/` ห้าม `record` ทับด้วยผลจาก Defold ถ้าต้องแก้เกมเพลย์ระหว่างพอร์ต ให้แก้ที่ `reimpl/` ก่อน อัดฐานอ้างอิงเฉพาะเคสที่เปลี่ยน แล้วจึงพอร์ตการแก้นั้นตาม (เสนอให้งดแก้เกมเพลย์จนพอร์ตเสร็จ)
2. **พอร์ตทีละไฟล์แบบ 1:1** คู่ไฟล์ `.hpp/.cpp` หนึ่งคู่เป็นโมดูล Lua หนึ่งไฟล์ชื่อเดียวกัน คงชื่อฟังก์ชัน ชื่อตัวแปร ลำดับการคำนวณ และคอมเมนต์ ไม่ออกแบบใหม่ระหว่างพอร์ต เพื่อให้ตรวจสองฝั่งเทียบกันบรรทัดต่อบรรทัดได้ การปรับเป็นสำนวน Defold ทำหลังผ่านเกณฑ์แล้ว
3. **ลอจิกเป็น Lua ล้วน ไม่เรียก API ของ Defold** โฟลเดอร์ `defold/mappy/{core,world,scenes,app}` คู่กับ `reimpl/src/{core,world,scenes,app}` ส่วนที่เรียก Defold (`go`, `sound`, `render`, `msg`, input) อยู่ในชั้นบางๆ คู่กับ `reimpl/src/platform/` และ `main.cpp` ลอจิกชุดเดียวจึงรันได้ทั้งในเกมและในตัวรันทดสอบ headless
4. **คงสัญญา draw list** ลอจิกส่ง `FrameDrawList` เป็นตาราง Lua 11 เลเยอร์ ชื่อฟิลด์เดิม ตัวรันทดสอบเขียนเป็น JSON รูปเดิม และตัววาดของ Defold อ่าน draw list แบบเดียวกับ `SdlRenderer`
5. **สเต็ปคงที่ 0.0165 วินาที** (`kSimStepSec`) ลูปในเกมสะสม `dt` ของ engine แล้วเดินทีละสเต็ปแบบเดียวกับ `main.cpp` (ตัด `dt` ไว้ไม่เกิน 0.25 วินาที) ไม่ใช้ fixed update ของ Defold เพื่อให้จังหวะเหมือน `reimpl/` ทุกบิต
6. **กฎโค้ดสะอาดใช้กับ Lua ด้วย** ห้ามคำที่อิงฮาร์ดแวร์ตาม `check_reimpl_clean_source` คำว่า `tile` อยู่ในรายการห้าม จึงไม่ใช้ component `tilemap` และไฟล์ `.tilesource` ของ Defold (ใช้ atlas หรือ texture แทน ซึ่งพอสำหรับเกมนี้)

## 3. ข้อเท็จจริงของ Defold ที่ตรวจแล้ว

ทดลองกับ engine 1.14.2 ในเครื่อง cloud ของ session เมื่อ 2026-12-21 ยกเว้นแถวที่ระบุว่ามาจากเอกสาร

| เรื่อง | ผล | ผลต่อแผน |
| --- | --- | --- |
| Lua | LuaJIT 2.1 (x64) ภาษาแบบ Lua 5.1 มีโมดูล `bit` | ตัวเลขเป็น double ทั้งหมด ต้องมีตัวช่วยสำหรับจำนวนเต็ม (ข้อ 5) และเขียน MT19937 ด้วย `bit` |
| `string.format("%.3f")` | ปัดเหมือน `std::fixed` ของ C++ (`0.0005` เป็น `0.001`, `-0.0004` เป็น `-0.000`) | เขียนตัวเลขใน trace ได้เหมือน `write_json_num` |
| ค่าจากบรรทัดคำสั่ง | `dmengine_headless --config=mappy.x=...` แล้วอ่านด้วย `sys.get_config_string` ได้ | ตัวห่อแปลงตัวเลือกของ `reimpl/mappy` เป็น `--config` |
| เขียนไฟล์ | `io.open` เขียนไฟล์นอกโปรเจกต์ได้ใน headless | เขียน trace JSONL ได้ตรง |
| เวลาเปิดและปิด engine headless | ราว 0.04 วินาที | 57 เคสไม่เสียเวลากับการเปิด engine |
| เสียง | WAV 16 บิต mono 48 kHz จาก `assets/audio/` build ผ่าน และ `sound.play` ได้ มี `sound.pause` กับ `sound.stop` | ใช้ไฟล์เสียงเดิมโดยไม่ต้องแปลง |
| อ่านพิกเซลกลับ (จากเอกสาร Defold) | ไม่มีใน Lua มีแค่ `dmGraphics::ReadPixels` ใน C++ SDK ซึ่งต้องเขียน native extension และต้องมี build server | ตรวจภาพด้วยการจับจอใต้ Xvfb แทน (เฟส 5) |
| หน้าต่างบน cloud | `dmengine` รันใต้ `xvfb-run` ได้ ใช้ OpenGL แบบซอฟต์แวร์ ไม่มีอุปกรณ์เสียง | จับภาพด้วย `import` (ImageMagick) ที่มีในเครื่องแล้ว |
| อัปเดต mesh ทุกเฟรม (จากเอกสาร Defold) | สร้าง buffer ด้วย `buffer.create` แล้วใส่ด้วย `resource.set_buffer` | ใช้ทำตัววาด draw list |
| จอย | ใช้ฐาน SDL จาก `builtins/input/gamecontrollerdb.txt` รวมกับ[ผังจอยเสริม](../defold/input/gamecontrollerdb.txt) ตาม GUID และใช้ `builtins/input/default.gamepads` สำหรับผังตามชื่ออุปกรณ์ | ไม่ต้องพอร์ต `joystick_config` |

## 4. ขนาดงาน

| ชั้นใน `reimpl/src/` | บรรทัด | ในแผนนี้ |
| --- | ---: | --- |
| `core/` | 636 | พอร์ตทั้งหมด (7 โมดูล) |
| `world/` | 8,666 | พอร์ตทั้งหมด (15 โมดูล) |
| `scenes/` | 5,624 | พอร์ตทั้งหมด (12 โมดูล) |
| `app/` | 2,171 | พอร์ต `game_session`, `attract_sequence`, `input_script`, `pause_menu`, `headless_runner` (5 โมดูล) ส่วน `cli_options` แทนด้วยตัวห่อกับ `--config` และ `input_recorder` เลื่อนไปทีหลัง |
| `platform/` | 2,778 | ไม่พอร์ต เขียนใหม่ด้วย API ของ Defold (ตัววาด เสียง input) |
| `tui/`, `main.cpp`, `joy_setup_main.cpp` | 2,192 | ไม่พอร์ต ลูปของ `main.cpp` เขียนใหม่ใน `game.script` |

รวมโมดูลลอจิกที่ต้องพอร์ต 39 โมดูล ราว 16,800 บรรทัด C++

## 5. โครงสร้างไฟล์ที่เสนอ

```
defold/                     โปรเจกต์ Defold (เปิดด้วย editor ได้)
  game.project
  mappy/                    ลอจิก Lua ล้วน พอร์ตจาก reimpl/src (ห้ามเรียก API ของ Defold)
    core/  world/  scenes/  app/
    support/                ตัวช่วยตัวเลข, mt19937, ตัวเขียน JSON ของ trace
  main/
    main.collection         เกมจริง
    game.script             ลูปสเต็ปคงที่ อ่าน input สั่งเสียง ส่ง draw list ให้ตัววาด
    headless.collection     ตัวรันทดสอบ เลือกด้วย --config=bootstrap.main_collection=...
    headless.script         รัน N สเต็ปรวดเดียวใน init() เขียน trace แล้ว sys.exit
  render/                   render script, material และ shader ของตัววาด draw list
  input/game.input_binding
  generated/                สร้างจาก assets/ ด้วย sync-assets (นอก Git)
tools/defold/
  setup.sh env.sh smoke.sh  มีแล้ว
  setup-defold.sh           setup.sh แล้วติดตั้ง luajit
  build.sh                  bob build
  sync-assets.py            assets/ ไปเป็น defold/generated/
  mappy-headless            ตัวห่อ รับตัวเลือกแบบ reimpl/mappy --headless แล้วเรียก dmengine_headless
```

- `defold/generated/`, `defold/build/` และ `defold/.internal/` อยู่นอก Git assets ต้นทางยังอยู่ที่ `assets/` ที่เดียว ไม่มีสำเนาใน Git
- Defold อ้างไฟล์นอกโฟลเดอร์โปรเจกต์ไม่ได้ จึงต้องรัน `sync-assets` ก่อน build และก่อนเปิด editor ตัว sync สร้าง texture รวมพร้อมตาราง UV แผ่นตัวอักษร ไฟล์เสียงกับ sound component และสำเนา `data/*.tsv` พร้อมตรวจ digest กับ `tests/masters/assets.sha256` แบบเดียวกับ `asset-rip`
- ตาราง `data/*.tsv` ใส่ใน bundle ด้วย `custom_resources` แล้วอ่านด้วย `sys.load_resource` ในเกม ส่วนตัวรันทดสอบอ่านจาก `--assets DIR` เมื่อระบุ เพื่อให้การทดสอบอิสระจากไฟล์สื่อทำงานเหมือนเดิม

## 6. กฎการแปลง C++ เป็น Lua

ความต่างระดับบิตเดียวทำให้ตำแหน่งตัวละครเพี้ยนหลายร้อยสเต็ปต่อมา ซึ่ง `intent-check` จับได้แต่หาต้นเหตุยาก จึงต้องทำตามกฎนี้ตั้งแต่บรรทัดแรก

| C++ | Lua | เหตุผล |
| --- | --- | --- |
| `static_cast<int>(x)` จาก double | `trunc(x)` | ตัดทางศูนย์ ไม่ใช่ `math.floor` ซึ่งต่างกันเมื่อค่าติดลบ |
| `a / b` ของ int | `idiv(a, b)` | ตัดทางศูนย์ |
| `a % b` ของ int | `math.fmod(a, b)` | `%` ของ Lua เป็นแบบ floored ได้ผลต่างจาก C++ เมื่อติดลบ |
| `std::lround`, `std::round` | `lround(x)` | ปัดครึ่งออกจากศูนย์ ห้ามเขียน `math.floor(x + 0.5)` เพราะผิดที่ค่าติดลบ และที่ `0.49999999999999994` |
| `std::floor`, `std::ceil`, `std::abs`, `std::min`, `std::max` | `math.floor`, `math.ceil`, `math.abs`, `math.min`, `math.max` | ผลตรงทุกบิต |
| `std::clamp(v, lo, hi)` | `clamp(v, lo, hi)` | Lua ไม่มีในตัว |
| นิพจน์ double | คัดลอกตามเดิมทุกวงเล็บ | `a * b / c` กับ `a * (b / c)` ได้ double ต่างกัน ห้ามจัดรูปใหม่ |
| `std::mt19937` จากไลบรารีมาตรฐาน C++ (ลอจิกใช้แค่ `rng() & 1u` ตอนแมวเลือกข้างโดยไม่มีสคริปต์ `--cat-choices`) | `support/mt19937.lua` เขียนด้วย `bit` | มาตรฐาน C++ กำหนดอัลกอริทึมไว้ตายตัว จึงเขียนให้ตรงทุกบิตได้ ต้องผ่านเทสต์ค่า 10,000 ตัวแรกจาก seed `0x4D415050` เทียบกับ C++ และฐานอ้างอิงพึ่งลำดับนี้จริง: เปลี่ยน seed แล้วเคส `name-entry-tail` กับ `replay-wander` ไม่ผ่าน |
| struct แบบ value (`PlayerInput`, `ControlState`, คำสั่งวาด, snapshot) | สร้างตารางใหม่ทุกจุดที่ C++ คัดลอก | ตาราง Lua เป็น reference ถ้ากำหนดค่าแล้วแก้ จะไปแก้ตัวต้นฉบับด้วย |
| ดัชนีเริ่ม 0 (`shaft`, `pair_id`, ลำดับแมว, ดัชนีที่ออกใน trace) | ตัวแปรยังเริ่ม 0 แล้ว `+1` ตอนเข้าถึงอาร์เรย์ Lua | ค่าใน trace ต้องเริ่ม 0 เหมือนเดิม |
| `std::size_t` ที่ลบจนติดลบ | ตรวจทีละจุด | unsigned วนรอบใน C++ แต่ double ของ Lua ติดลบ |
| `std::sort` | `table.sort` พร้อมตัวตัดสินเมื่อค่าเท่ากัน | ทั้งคู่ไม่ stable ถ้ามีค่าเท่ากัน ลำดับอาจต่างกัน |
| วนรอบ `unordered_map` | ห้ามใช้ `pairs()` ในลอจิกที่ลำดับมีผล | ลำดับของ `pairs()` ไม่แน่นอน (ตอนนี้ลอจิกไม่ได้วน map มีแค่ฝั่ง platform) |
| `continue` | `goto continue` | LuaJIT รองรับ `goto` |
| ตัวเลขใน JSON | ตัวเขียนเฉพาะที่เขียนทีละฟิลด์ตาม `headless_runner.cpp` | `intent-check` แยก `true` กับ `1` และจำนวนเต็มต้องพิมพ์เป็นจำนวนเต็ม |

ข้อจำกัดของ Lua 5.1 ที่ต้องระวังในไฟล์ใหญ่ เช่น `cat_actor.cpp` (1,882 บรรทัด): local ไม่เกิน 200 ตัวต่อฟังก์ชัน และ upvalue ไม่เกิน 60 ตัว ถ้าเกิน ให้รวมค่าคงที่ไว้ในตาราง

## 7. ตัววาด

แนวทางที่เสนอคือ**ตัววาด draw list บน mesh เดียว**

- render script วาดลง render target ขนาด 224×288 ใช้ filter แบบ nearest แล้วขยายลงหน้าต่างแบบ letterbox เหมือน `letterbox_viewport` ใน `main.cpp`
- ทุกเฟรม ตัววาดอ่าน `FrameDrawList` แล้วสร้างสี่เหลี่ยมลง buffer ของ mesh ตามลำดับเลเยอร์เดียวกับ `SdlRenderer::render_frame`: `bg_images`, `bg_doors`, `bg_trampolines`, `bg_texts`, `hud_images`, `sprites`, `fg_images`, `fg_texts`, `overlay_rects`, `overlay_images`, `overlay_texts` ไม่เปิด depth test ลำดับการวาดจึงเท่ากับลำดับใน buffer
- เรขาคณิตคัดลอกจาก `sdl_renderer.cpp` ตรงๆ: ปัดพิกัดด้วย `lround(rel × 224)` และ `lround(rel × 288)`, การตัดภาพด้วย `frame_w`/`src_y`/`src_h`, การกลับด้าน, คีย์เฟรมกับการยืดบานประตู และแทรมโพลีนที่วาดเป็นคอลัมน์กว้าง 1 พิกเซล
- ใช้ texture เดียว: `sync-assets` รวม PNG ใน `assets/{sprites,house,ui}` ลงแผ่นเดียว เว้นขอบกันสีซึม ใส่พิกเซลสีขาวไว้วาดสี่เหลี่ยมสีทึบ และแผ่นตัวอักษรจาก `PatrickHand-Regular.ttf` ใช้ SDL_ttf และ `reimpl/src/platform/font_cell.hpp` ร่วมกันทั้งสองตัวเรนเดอร์ จัดอักษรลงช่อง 8×8 รวมถึง `∞` และวาดเส้นคั่น `─` แยกเพราะฟอนต์ไม่มีอักขระนี้ พร้อมตาราง UV เป็นโมดูล Lua
- D020 เมื่อภาพเกมกว้างกว่า 224 พิกเซล วาดข้อความ Patrick Hand ตัวหนาลงหน้าต่างหลังผ่านเอฟเฟกต์จอตู้แล้ว ขยายเส้นจาก Regular ด้านละ 2 พิกเซลในข้อมูลความทึบ 48×48 ต่ออักษรบนแผ่นภาพเดิมและกรองแบบเชิงเส้น ระยะตัวอักษรยังเป็น 8 หน่วย ใช้บัฟเฟอร์ชั่วคราวของเมนูพักเกมเก็บส่วนที่สไปรต์และเมนูบังข้อความ ภาพอ้างอิง 224×288 ยังคงเดิม
- Defold เก็บ texture โดยเริ่มจากแถวล่าง ค่า v ของ UV จึงเป็น `1 - y / ความสูงแผ่น`
- shader คูณสีของ texel กับสีของ vertex ข้อความ แทรมโพลีน และสี่เหลี่ยมใช้สีจาก draw list
- (เพิ่มในเฟส 5) สี่เหลี่ยมโปร่งแสงของ `overlay_rects` (พื้นหลังเมนู Pause) วาดบน mesh ไม่ได้ เพราะ software renderer ของ SDL ผสมสีแบบปัดเศษทิ้ง `floor(dst × (255 − a) / 255) + floor(src × a / 255)` ส่วน GPU ปัดไปหาค่าใกล้สุด ทำให้ต่างทีละ 1 ระดับสีเกือบทั้งจอ render script จึงคัดลอกภาพที่วาดถึง `fg_texts` ไปอีก render target แล้ววาดกลับด้วย `render/overlay_rects.fp` ที่ใช้สูตรของ SDL ตรงๆ (สี่เหลี่ยมสูงสุด 16 ชิ้นส่งเป็นค่าคงที่ของ material) จากนั้นจึงวาด `overlay_images` กับ `overlay_texts` บน mesh ที่สอง
- บานประตูที่ถูกยืดวาดเป็นคอลัมน์กว้าง 1 พิกเซลทีละคอลัมน์ เลือกคอลัมน์ต้นทาง `floor((i + 0.5) × กว้างต้นทาง / กว้างปลายทาง)` ซึ่งตรงกับตัวยืดของ SDL ในภาพนิ่งทุกภาพที่มีประตูหมุน

เหตุผลที่ไม่ใช้ game object หนึ่งตัวต่อ sprite แบบที่ Defold ใช้ทั่วไป: draw list ของเกมนี้เป็นแบบ immediate ที่สร้างใหม่ทุกเฟรม มีการตัดภาพบางส่วน (ผนังบ้าน) การยืดภาพ (บานประตู) สี่เหลี่ยมกว้าง 1 พิกเซลหลายสิบชิ้น (แทรมโพลีน) และข้อความที่ต้องแทรกระหว่างเลเยอร์ภาพ ซึ่ง sprite กับ label ของ Defold ทำได้ไม่ตรง หรือต้องจัดลำดับ z ข้ามชนิด component ตัววาดบน mesh คงความเป็น 1:1 กับ `SdlRenderer` และเทียบพิกเซลกันได้ ถ้าต่อไปอยากแก้ฉากด้วย editor ค่อยย้ายบางส่วนไปเป็น game object

## 8. เสียง

- `sync-assets` คัดลอก `assets/audio/*.wav` และสร้าง game object ที่มี sound component หนึ่งตัวต่อไฟล์ (21 ไฟล์) พร้อม component แบบวนซ้ำสำหรับ `bgm_main` และ `bgm_main_hurry` ซึ่งเป็นสองไฟล์เดียวที่ลอจิกสั่ง `loop:`
- แปลงคำสั่งจาก `drain_sfx` แบบเดียวกับ `dispatch_audio_event` ใน `main.cpp`: `name` เล่นครั้งเดียว, `loop:name` เล่นวน, `stop:name` หยุดไฟล์นั้น, `stop_all` หยุดทั้งหมด และหยุดทั้งหมดเมื่อออกจากโหมด attract
- เมนู Pause หยุดเสียงชั่วคราวด้วย `sound.pause`
- (ผลเฟส 5) `sync-assets` สร้าง `generated/audio.go` มี component สองตัวต่อไฟล์ (`NAME` เล่นครั้งเดียว และ `NAME_loop` เล่นวน) ทุกไฟล์ เพื่อไม่ต้องรู้ล่วงหน้าว่าไฟล์ไหนถูกสั่ง `loop:` รวม 42 component จึงตั้ง `[sound] max_component_count = 64` ใน `game.project` (ค่าเริ่ม 32 ทำให้ engine ปิดตัว)
- เกณฑ์ตรวจเสียงอยู่ที่ระดับเหตุการณ์ (`sfx` ใน intent) เหมือน `reimpl/` ไม่เทียบรูปคลื่น

## 9. Input

- `input/game.input_binding` ผูกคีย์ตามตาราง "ปุ่มควบคุม" ใน `reimpl/README.md`: `1`/`Enter`/`Keypad Enter`, `←`/`→`/`A`/`D`, `Space`/`Z`/`Ctrl ซ้าย`, `↑`/`↓`/`W`/`S` ในเมนู Pause, `R`, `N`/`Tab`, `L`, `Esc` และปุ่มจอย (D-pad, ก้านซ้าย, Start, ปุ่มหน้า)
- `game.script` เก็บสถานะกดค้างเป็น `ControlState` แล้วคำนวณ `compute_step_events(prev, curr)` ทุกสเต็ป รวมการกันปุ่มค้างข้ามเมนู (`suppress_start1_until_release`, `suppress_door_until_release`) แบบเดียวกับ `main.cpp`
- deadzone ของก้านใช้ค่าเริ่มต้นเดียวกับ `reimpl/`
- (ตัดสิน 2026-12-22) Defold ไม่ใช้ `joystick.ini` และ `reimpl/control-setup` อนาคตจะมีเมนู option ตั้งปุ่มในเกม (เขียนทับ `BINDINGS`) ตอนนี้ใช้ปุ่มตายตัว (ตกลงกับเจ้าของงาน 2026-12-22, อยู่ใน `BINDINGS` ของ `defold/main/controls.lua`): คีย์บอร์ด `←`/`A` และ `→`/`D` เดิน, `Space`/`Z`/`Ctrl ซ้าย` ประตู, `1`/`Enter`/`Keypad Enter` Start, `Esc` เมนู Pause (ใน attract คือออกจากเกม), `↑`/`W`/`Keypad 8` และ `↓`/`S`/`Keypad 2` เลื่อนเมนู; จอย D-pad หรือก้านซ้าย (deadzone 0.30) เดินและเลื่อนเมนู, ปุ่ม A (ปุ่มล่าง ✕) ประตู, Start เริ่มเกมและเปิดเมนู Pause, ไม่มีปุ่ม quit บนจอย ไม่มีปุ่ม debug ของ `reimpl/` (`R` เริ่มใหม่, `N`/`Tab` ฉากถัดไป, `L` เปิดปิดการวน attract) ทั้งคีย์บอร์ดและจอย และ attract วนเสมอ
- (อัปเดต 2026-12-24) จอย Linux ใช้ LuaJIT FFI เรียก `SDL_JoystickRumble` ที่ความแรง 56%/70% นาน 115 ms ตาม `core/rumble_events.lua` รับปุ่มด้วย Defold เหมือนเดิม ยังไม่พอร์ตตัวบันทึกอินพุต (`--record`)

## 10. สัญญากับเครื่องมือทดสอบ

`tools/defold/mappy-headless` รับตัวเลือกชุดเดียวกับ `reimpl/mappy --headless` แล้วเรียก `dmengine_headless` กับ build ใน `defold/build/default/` โดยส่งค่าเป็น `--config=mappy.*` และเลือก `headless.collection` เป็นจุดเริ่ม exit code เหมือนเดิม (0 สำเร็จ, 2 ผิดพลาด)

| ตัวเลือก | ผู้เรียก | ฝั่ง Defold |
| --- | --- | --- |
| `--headless N` | ทุกตัว | รัน N สเต็ปรวดเดียวใน `init()` แล้ว `sys.exit(0)` ไม่รอเวลาจริง |
| `--input FILE` | ทุกตัว | อ่านด้วย `io.open` บรรทัดละ `สเต็ป ปุ่ม press\|release` |
| `--trace-intent FILE` | `intent-check` | state หลังสเต็ป, draw และ sfx |
| `--trace-state FILE` | `transition-matrix`, `check_trace_state` | state ก่อนสเต็ปและ sfx |
| `--cat-choices FILE` | เคสที่ตรึงการเลือกข้างของแมว | อ่านด้วย `io.open` |
| `--round N` | เคส `name-entry` แบบพิเศษใน `tools/lib/intent_baseline.py` (`--round 2`) | |
| `--scene NAME` | ใช้ตอนพัฒนา เริ่มที่ฉากใดก็ได้ (เครื่องมือทดสอบไม่ได้ใช้) | |
| `--assets DIR` | การทดสอบอิสระจากไฟล์สื่อ | อ่าน `data/*.tsv` จาก DIR |
| env `MAPPY_TEST_POKE`, `MAPPY_TEST_SUBSTEPS` | เคสที่ตั้งค่ากลางการเล่น | ตัวห่อส่งต่อเป็น `--config` ต้องพอร์ตคำสั่ง poke ครบทุกชนิดใน `parse_test_pokes` |
| `--dump-frames` | `tools/lib/av_trace.py` (ใช้โดย `pixel-diff` และการเทียบภาพของเคสใน `tools/lib/cases.py`) | ทำไม่ได้ใน headless เพราะไม่มีการวาดจริง ใช้ภาพนิ่งตามเฟส 5 แทน |

เครื่องมือที่ต้องแก้: `tests/check_trace_state.py` ใช้พาธ `reimpl/mappy` ตายตัว ต้องเพิ่ม `--program` ส่วน `tools/intent-check.py` และ `tools/transition-matrix.py` รับ `--program` อยู่แล้ว

## 11. ลำดับงาน

### เฟส 0: เตรียมโครงและพิสูจน์จุดเสี่ยง

- สร้าง `defold/` (`game.project`, collection ว่าง), `tools/defold/build.sh` และ `mappy-headless` ที่รับตัวเลือกครบแต่ยังเขียน trace ว่าง
- `support/`: `trunc`, `idiv`, `lround`, `clamp`, MT19937 และตัวเขียน JSON พร้อมเทสต์หน่วยที่รันใน `dmengine_headless` (`tests/check_defold_support.py`) รวมการเทียบ MT19937 กับ C++ 10,000 ค่า
- ทดลองตัววาด: mesh กับ render target 224×288 วาดภาพหนึ่งชิ้นและข้อความหนึ่งบรรทัดใต้ Xvfb จับภาพด้วย `import` แล้วเทียบกับภาพเดียวกันจาก `reimpl/mappy --dump-frames`
- **เสร็จเมื่อ** เทสต์หน่วยผ่าน และภาพทดลองตรงทุกพิกเซล หรือรู้สาเหตุที่ไม่ตรงพร้อมทางแก้
- **ผลเฟส 0 (2026-12-21, เสร็จ)**
  - `tests/check_defold_support.py`: ผ่าน 20,427 รายการ (`std::mt19937` 20,000 ค่าจาก seed `0x4D415050` และ 5489, ข้อความตัวเลข `%.3f`, การปัด, การหารและมอดูโลจำนวนเต็ม, `clamp`)
  - `tools/defold/still-diff.py` ทำงานเกินกว่าภาพทดลองชิ้นเดียว: วาด draw list จริงของ `reimpl/` ทุกเลเยอร์ยกเว้นประตูกับแทรมโพลีน (ยกไปเฟส 5) ไตเติลสเต็ป 600 และเกมเล่นจริงสเต็ป 8000, 10000, 10300 (อินพุต `tests/inputs/name-entry-play.inputs` แปลงด้วย `cases.translate_master_events_for_reimpl`) ตรงทุกพิกเซล ส่วนสเต็ป 900, 1500, 2500, 4000, 6000 ต่างเฉพาะในพื้นที่ประตูและแทรมโพลีน
  - ปัญหาที่พบและแก้แล้ว: ค่า v ของ UV กลับด้าน (ดูข้อ 7) และ glyph `∞` จาก Pillow ต่างจาก SDL_ttf 9 พิกเซลเพราะ hinting จึงสร้างแผ่นตัวอักษรด้วย SDL_ttf ตามแผนรับมือในข้อ 13

### เฟส 1: แกนและตัวรันทดสอบ

- พอร์ต `core/` ทั้งหมด (`constants`, `draw_commands`, `hud`, `scene` กับ `SceneSequence`, `control_events`, `input`, `rumble_events`), `app/input_script`, `app/attract_sequence`, โครงของ `app/game_session` และตัวรัน headless (snapshot, ตัวเขียน trace ทั้งสองแบบ, ตัวอ่าน poke)
- **เสร็จเมื่อ** trace ของ Defold มีสคีมาตรงกับ C++ ตรวจด้วย `check_trace_state.py --program` แม้ค่ายังไม่ตรง
- **ผลเฟส 1 (2026-12-21, เสร็จ)**
  - พอร์ตแล้ว: `core/` ครบ 7 ไฟล์ (`draw_commands`, `constants`, `control_events` ที่รวม `input.hpp`, `hud`, `scene`, `rumble_events`), `app/input_script`, `app/attract_sequence`, `app/game_session` เต็มตัว, `app/headless_runner` (snapshot, ตัวเขียน trace ทั้งสองแบบ, ตัวอ่าน poke ทุกชนิด และการตรวจตัวเลือกของ `cli_options.cpp`), `world/cat_side_script` เต็มตัว, ตัวช่วยตาราง TOP 5 จาก `scenes/top5_scene` และ `is_bonus_round` จาก `world/round_difficulty`
  - ฉากและโลกที่ยังไม่พอร์ตใช้ตัวแทนใน `defold/mappy/scenes/pending.lua`: มีเมธอดครบตามที่ session และ snapshot เรียก แต่ไม่จบ ไม่วาด ไม่มีเสียง และโลกว่าง ตัวแทนเข้ารอบโบนัสตามกฎ `is_bonus_round` เหมือน `PlayScene::start_new_game` เพื่อให้ snapshot ของรอบโบนัสถูกตรวจรูปแบบได้ตั้งแต่ตอนนี้ ไฟล์ข้อมูลที่ฉากจะอ่าน (`boot_sprite_test.tsv`, `demo_play_inputs.tsv`, `demo_cat_decisions.tsv`) ถูกตรวจว่ามีแล้ว ข้อความผิดพลาดเหมือนเดิม
  - เกณฑ์เสร็จเปลี่ยนเล็กน้อย: `check_trace_state.py` ตรวจค่าของเกมเพลย์ด้วย (เช่น ภาพของรอบ 8, การกดปุ่มจาก attract ไปถึงเล่น, ความลับรอบโบนัส 11) ซึ่งต้องรอฉากจริง เมื่อเพิ่ม `--program` แล้วรันกับ Defold ผ่านทุกข้อที่เป็นรูปแบบ (คีย์, จำนวนบรรทัด, 8 เลเยอร์, `color_role`, state หลังสเต็ปตรงกับ state ก่อนสเต็ปถัดไป) และไม่ผ่าน 5 ข้อที่เป็นเกมเพลย์ จึงเพิ่ม `tests/check_defold_schema.py` เป็นด่านของเฟสนี้: รันทั้งสองโปรแกรมด้วยตัวเลือกเดียวกัน 14 จุดเริ่ม (attract, attract `--round 8`, ทุก `--scene` และ play รอบ 8 นาน 320 สเต็ป) แล้วเทียบทุกบรรทัดของ trace ทั้งสองแบบตามรูปแบบ (คีย์และลำดับ ชนิดค่า และสมาชิกของลิสต์ที่มีทั้งสองฝั่ง) ผ่านครบ 14 จุด และ `--input`/`--cat-choices` แปลก 24 ไฟล์ได้ exit status เหมือนกันทุกไฟล์
  - ค่าที่ตรงแล้ว: state trace ของ attract 100 สเต็ปตรงทุกไบต์ และ `--scene title` กด Start ที่สเต็ป 5 เปลี่ยนเป็น credit ที่สเต็ปเดียวกัน 30 สเต็ปตรงทุกค่า `mode`
  - ตัวนับข้อ 12: `intent-check verify --all --program tools/defold/mappy-headless` ผ่าน 0/57 และทุกเคสต่างที่สเต็ปแรกที่เทียบ (สเต็ปที่ตรง 0) ตามคาด เพราะทุกเคสเริ่มเทียบเมื่อมีภาพบนจอแล้ว

### เฟส 2: ฉาก attract ที่ไม่มีบ้าน

- `sprite_test_scene`, `boot_self_test_scene`, `title_scene`, `starring_scene`
- **เสร็จเมื่อ** `intent-check verify idle --program tools/defold/mappy-headless` ตรงถึงสเต็ป 1564 และต่างครั้งแรกที่สเต็ป 1565 ซึ่งเป็นจุดเริ่มฉาก how-to (สเต็ป = เฟรมของ master ลบ 410)
- **ผลเฟส 2 (2026-12-21, เสร็จ)**
  - พอร์ต `sprite_test_scene` (อ่าน `boot_sprite_test.tsv` พร้อมข้อความผิดพลาดเดิม), `boot_self_test_scene`, `title_scene`, `starring_scene` และเอาตัวแทนของสี่ฉากนี้ออกจาก `pending.lua`
  - ตัวเลขในเกณฑ์เดิมคลาดไป 2 สเต็ป: ใน trace ของ `reimpl/mappy` เองบ้านของ how-to ปรากฏครั้งแรกที่สเต็ป 1563 (เฟรม 1973) ผลจริงคือ `idle` ตรงทุกสเต็ปถึง 1562 และต่างครั้งแรกที่ 1563 ซึ่งตรงกับเจตนาของเกณฑ์ (ตรงจนถึงก่อนฉาก how-to)
  - เริ่มด้วย `--scene` ทีละฉาก (`boot-sprite-test`, `boot-self-test`, `title`, `starring`) intent trace ตรงกับ reimpl ทุกไบต์จนถึงสเต็ปก่อนบ้าน how-to ปรากฏ (1562, 1225, 1170, 955 ตามลำดับ)
  - เพิ่ม `tools/defold/progress.py` เป็นตัวนับในข้อ 12: สเต็ปที่ตรง 14,993 / 149,745 (10.0%) เคสที่ผ่าน 0/57 34 เคสต่างครั้งแรกที่สเต็ป 395 ซึ่งกด Start เข้าหน้า credit ที่ยังเป็นตัวแทน (พอร์ตในเฟส 4)

### เฟส 3: โลกของบ้าน

- พอร์ตจากล่างขึ้นบนตามลำดับ include: `mansion_layout`, `camera`, `door`, `trampoline`, `trap_floor`, `bell`, `microwave`, `item_system`, `round_difficulty`, `cat_side_script`, `demo_cat_script`, `mappy_actor`, `cat_actor`, `gosenzo_actor`, `mansion_world` แล้วจึง `howto_scene`, `demo_script`, `play_scene` (โหมดสาธิต) และ `top5_scene`
- **เสร็จเมื่อ** `idle` ตรงครบ 5,902 สเต็ป (how-to สเต็ป 1565–3221, เดโมและ TOP 5 สเต็ป 3222–5901)
- **ผลเฟส 3 (2026-12-21, เสร็จ)**
  - พอร์ตโมดูลโลกทั้ง 15 ไฟล์ตามลำดับข้างบน แล้ว `howto_scene`, `demo_script`, `play_scene` และฉาก `top5_scene` ต่อเข้า `attract_sequence.lua` กับ `game_session.lua` แทนตัวแทนใน `pending.lua`
  - `play_scene` พอร์ตทั้งไฟล์ (ทั้งโหมดสาธิตและโหมดเล่น) เพราะเป็นไฟล์เดียวกัน แต่ที่ตรวจแล้วมีแค่โหมดสาธิต โหมดเล่นตรวจในเฟส 4 รอบโบนัสยังเป็นตัวแทน (`pending.bonus_round_scene()`)
  - ช่วงจริงใน trace: how-to สเต็ป 1563–3220, เดโม 3221–4892, TOP 5 4893–5901 (ตัวเลขในเกณฑ์คลาดไป 2 สเต็ปแบบเดียวกับเฟส 2)
  - `intent-check verify idle --program tools/defold/mappy-headless` ตรงครบ 5,902 สเต็ป ทั้งใน `dmengine_headless` (หลัง `tools/defold/build.sh`) และใน `luajit` ตรง (`MAPPY_DEFOLD_LUAJIT=1`) เดโมรวมทุกการเลือกทางของแมวจาก `demo_cat_decisions.tsv` ตรงตั้งแต่รอบแรกที่รัน
  - layout ของ how-to, รอบ 1 และรอบ 1–17 จาก Lua เทียบกับ C++ (dump ด้วยโปรแกรม g++ ชั่วคราว) ตรงทุกบรรทัด
  - ตัวนับข้อ 12: สเต็ปที่ตรง 20,124 / 149,745 (13.4%) เคสที่ผ่าน 2/57 (`idle`, `top5-big`) เคสอื่นต่างครั้งแรกเมื่อเข้าหน้า credit หรือเริ่มเล่น ซึ่งเป็นงานเฟส 4
  - เพิ่ม `tools/defold/luajit_main.lua`: รัน Lua ชุดเดียวกับ `main/headless.script` ใน `luajit` ตรง ไม่ต้อง build เปิดด้วย `MAPPY_DEFOLD_LUAJIT=1` กับ `tools/defold/mappy-headless` ใช้ระหว่างพัฒนาเท่านั้น ผลที่นับเป็นเกณฑ์ต้องรันใน engine
  - ข้อความที่มีอักขระนอก ASCII ใช้ escape ฐานสิบ (`"\194\169"`) ไม่ใช้ `\x` เพราะ Lua 5.1 (ตัวที่ Defold ใช้บน HTML5) ไม่รู้จัก `\x`

### เฟส 4: การเล่นจริง

- `credit_scene`, `story_intro_scene`, `play_scene` (โหมดเล่น), `bonus_round_scene`, `name_entry_scene`, ลอจิกของ `pause_menu`, `game_session` ฉบับเต็ม และคำสั่ง poke ทุกชนิด
- **เสร็จเมื่อ** `intent-check verify --all --program tools/defold/mappy-headless` ผ่าน 57/57 และ `transition-matrix.py check --program tools/defold/mappy-headless` ผ่านครบ
- **ผลเฟส 4 (2026-12-22, เสร็จ)**
  - พอร์ต `credit_scene`, `story_intro_scene`, `bonus_round_scene`, `name_entry_scene` และ `app/pause_menu.lua` แล้วลบ `defold/mappy/scenes/pending.lua` ทิ้ง ไม่เหลือฉากตัวแทน `game_session` มีเมธอดครบตาม `game_session.cpp` ส่วนคำสั่ง poke ครบทุกชนิดตั้งแต่เฟส 1 และ `play_scene` โหมดเล่นพอร์ตไว้ตั้งแต่เฟส 3
  - ใน `dmengine_headless` (หลัง `tools/defold/build.sh`) `intent-check verify --all --program tools/defold/mappy-headless` ผ่าน 57/57 (149,745 สเต็ป) และ `transition-matrix.py check --program tools/defold/mappy-headless --no-cache` ผ่านครบ: layer 1 transitions 81/81, input guards 30/30, layer 2 63/63, ไม่มีการละเมิดใน 56 เคส MAME ต้องใส่ `--no-cache` เพราะ cache ผูกกับ hash ของไฟล์ตัวห่อ ซึ่งไม่เปลี่ยนเมื่อแก้ Lua
  - ตัวนับข้อ 12: 149,745 / 149,745 (100.0%) เคสที่ผ่าน 57/57
  - แก้ `support/json_out.lua`: `string.format("%.3f")` ของ LuaJIT ปัดค่ากึ่งกลางพอดี (เช่น `381.0625`) ขึ้นเสมอ ต่างจาก glibc ที่ปัดไปหาเลขคู่ ตอนนี้ `num()` ปัดแบบ glibc แล้ว และเพิ่มค่ากึ่งกลางเหล่านี้ใน `tests/check_defold_support.py`
  - `pause_menu` ไม่มี trace ใดใช้ (เมนูมีแค่ในเกมแบบหน้าต่าง) ตรวจแค่ด้วยสคริปต์ลองใน `luajit` ว่าเลื่อนเมนู เลือก และจำนวนคำสั่งวาดตรงกับโค้ด C++ ส่วนการต่อเข้าเกมและการตรวจภาพอยู่ในเฟส 5

### เฟส 5: เกมในหน้าต่าง

- ตัววาดเต็มรูป (ข้อ 7), เสียง (ข้อ 8), input (ข้อ 9), ลูปสเต็ปคงที่, overlay ของเมนู Pause, ปุ่มลัด `R`/`N`/`L`/`Esc`, การขยายหน้าต่างกับ letterbox
- ตรวจภาพด้วยโหมดภาพนิ่ง: เดินถึงสเต็ป S แล้วหยุดเดินแต่ยังวาดต่อ จับจอใต้ Xvfb แล้วเทียบกับเฟรม S ของ `reimpl/mappy --dump-frames` ชุดตัวอย่างมีอย่างน้อยหนึ่งภาพต่อชนิดคำสั่งวาดและต่อฉาก: บูต, ไตเติล, starring, how-to ทุกหัวข้อ, เดโม, TOP 5, เล่นจริง, โบนัส, ใส่ชื่อ และเมนู Pause
- เฟสนี้เริ่มคู่ขนานกับเฟส 2–4 ได้หลังจบเฟส 1 เพราะใช้แค่ draw list
- **เสร็จเมื่อ** ภาพนิ่งทุกภาพตรงทุกพิกเซล และเจ้าของงานลองเล่นบนเครื่องที่มีจอ (คีย์บอร์ด จอย เสียง) แล้วยอมรับ
- **ผล (2026-12-22): ส่วนที่ตรวจในเครื่องได้เสร็จแล้ว รอเจ้าของงานลองเล่นและยอมรับ**
  - `main/game.script` พอร์ต `run_windowed` ของ `main.cpp`: สเต็ปคงที่ 0.0165 วินาที (dt ตัดที่ 0–0.25), ปุ่มลัด `R` เริ่มใหม่, `N`/`Tab` ฉากถัดไป, `L` วน attract, `Esc` เปิดเมนู Pause เมื่อหยุดได้ ไม่เช่นนั้นออกจากเกม, Start เปิดเมนูตาม `should_start_open_pause`, การกันปุ่มค้าง, หยุดเสียงทั้งหมดเมื่อออกจาก attract และวนกลับ title เมื่อจบรอบ attract ตัวคำนวณปุ่ม (`main/controls.lua`) และตัวเล่นเสียง (`main/audio.lua`) แยกเป็นโมดูล
  - ตัววาดครบทุกชนิดคำสั่ง: ประตู (ปกติและประตูพลัง คีย์เฟรมและบานยืด) แทรมโพลีน (ยุบ ดีด ขาด) และสี่เหลี่ยมของ overlay (ข้อ 7)
  - โหมดภาพนิ่งใหม่: `game.script` รับ `still_step S` (และ `input`, `cat_choices`, `round`, `poke`, `still_pause`) แล้วเดินสเต็ปเองด้วยฟังก์ชันเดียวกับตัวรันทดสอบ (`headless_runner.open_session`/`start_session`/`advance`) แทนการอ่าน draw list จาก JSON แบบเฟส 0
  - `tools/defold/still-diff.py --set`: ภาพนิ่ง 34 ภาพตรงทุกพิกเซล ครอบคลุมบูต (ทดสอบ sprite, ทดสอบตัวเอง), ไตเติล, starring, how-to ทุกหัวข้อ, เดโม, TOP 5, เล่นจริง (`round8`), แทรมโพลีนขาด (`bonus-life-20000`), โบนัส (`bonus-r3`), ใส่ชื่อ (`name-entry-tail`) และเมนู Pause ทั้งสามตัวเลือกบน `replay-wander` สเต็ป 1500 ภาพเมนู Pause อ้างอิงจาก `tools/defold/pause-check.cpp` ซึ่งลิงก์ object ของ `reimpl/` (session, `PauseMenu`, `SdlRenderer` แบบ software) เพราะ `--dump-frames` ไม่วาดเมนู
  - ภาพนิ่งเจอบั๊กสองข้อที่แก้แล้ว: แผ่นตัวอักษรขาด `─` (U+2500 ใช้ใน TOP 5 และหน้าใส่ชื่อ) และการผสมสีของสี่เหลี่ยมโปร่งแสง (ข้อ 7)
  - ลอจิกเมนู Pause: `tests/check_defold_pause.py` ป้อนลำดับปุ่มชุดเดียวกันให้ `PauseMenu` ของ C++ และ Lua (ใน `dmengine_headless`) ตรงกัน 547 การเรียก (3,382 บรรทัด: action, ตัวเลือก และคำสั่งวาด overlay)
  - ลองเล่นใต้ Xvfb ด้วย `xdotool` (หน้าต่าง 672×864 คือ 3 เท่า): กด `1` จนเข้าเกม, Start เปิดเมนู, `→` เลื่อนตัวเลือก, `Esc` ปิดเมนู, `Esc` ใน attract ออกจากเกม และเลือก QUIT ในเมนูแล้วเกมปิด ไม่มีข้อผิดพลาดของ Lua
  - ตรวจซ้ำใน engine หลัง build: `intent-check` 57/57 (149,745 สเต็ป), transition matrix ผ่านครบ (81/81, 30/30, 63/63, 0 violations ใน 56 เคส), `check_defold_schema.py`, `check_defold_support.py` (20,463 รายการ), `smoke.sh` และกฎโค้ดสะอาดของไฟล์ใน `defold/` ไม่พบคำต้องห้าม
  - ตรวจไม่ได้ใน container: เสียงจริง (ไม่มีอุปกรณ์เสียง OpenAL เปิดไม่ได้ แต่เกมรันต่อ), จอยจริง และความรู้สึกตอนเล่น จึงยังต้องให้เจ้าของงานลองบนเครื่องจริง
  - ข้อจำกัดที่รู้: ตอนจบเฟส 5 เกมอ่านข้อมูลจาก `assets/` บนดิสก์ (แก้แล้วในเฟส 6), ไม่มีโปรไฟล์จอย การสั่น และตัวบันทึกอินพุต (ข้อ 9)

### เฟส 6: ประตูตรวจประจำวันและเอกสาร

- `make test-defold`: build, เทสต์หน่วย, กฎโค้ดสะอาดของ Lua, `intent-check` 57/57, transition matrix และภาพนิ่ง (เมื่อมี Xvfb)
- `defold/README.md`, อัปเดต `docs/setup.md`, roadmap และ handoff
- ทางเลือก: bundle เป็นโปรแกรมสำหรับ Linux, Windows และ macOS ด้วย `bob bundle`
- **ผล (2026-12-22): เสร็จ**
  - `make test-defold` รันครบใน 2 นาที 15 วินาที ผ่านทุกด่าน: `build.sh`, `check_defold_support.py` (20,463), `check_defold_clean_source.py` (74 ไฟล์), `check_defold_schema.py` (14 จุดเริ่ม), `check_defold_pause.py` (547 การเรียก), `intent-check` 57/57 (149,745 สเต็ป), transition matrix (81/81, 30/30, 63/63, 0 violations) และ `still-diff.py --set` 34/34 (ข้ามพร้อมข้อความถ้าไม่มี `xvfb-run` หรือ `import`)
  - `tests/check_defold_clean_source.py` ใหม่: อ่าน pattern คำต้องห้าม ข้อยกเว้น (`"RAM OK"`, `"ROM OK"`, ...) และกฎ `*_frames` ของชั้นเกมจาก `check_reimpl_clean_source` ตรงๆ จึงเป็นกฎเดียวกันเสมอ และตรวจว่าลอจิกใน `defold/mappy/` ไม่เรียกโมดูลของ engine (`go.`, `sys.`, `hash(` ...) ลองใส่ไฟล์ที่ผิดทั้งสามแบบแล้วจับได้ครบ
  - ข้อมูลเกมอยู่ใน bundle แล้ว: `sync-assets` คัดลอก `assets/data/*.tsv` สามไฟล์ (ตรวจกับ `assets.sha256`) ลง `generated/data/`, `game.project` ตั้ง `custom_resources = /generated/data` และลอจิกเปิดไฟล์ผ่าน `mappy/support/files.lua` ซึ่ง `game.script` ติดตั้งตัวอ่าน `sys.load_resource` เมื่อไม่ได้ส่ง `assets` (ตัวรันทดสอบ โหมดภาพนิ่ง และ `luajit` ยังอ่านจากดิสก์) เกมจึงรันจากโฟลเดอร์ไหนก็ได้
  - `tools/defold/bundle.sh` สร้าง bundle แบบ release ของ `x86_64-linux`, `x86_64-win32`, `x86_64-macos`, `arm64-macos` ลง `build/defold-bundle/` (14–19 MB ต่อชุด) ใน 20 วินาที ไม่ต้องใช้เน็ตเพราะ `bob.jar` มี engine ของทุกแพลตฟอร์ม ตรวจแล้วว่าชุด Linux ที่คัดลอกไปไว้โฟลเดอร์อื่นเปิดได้ถึงหน้า STARRING ใต้ Xvfb (หน้าต่าง 3 เท่า) ส่วนชุด Windows และ macOS ยังไม่ได้ลองเปิด และชุด macOS ไม่ได้ลงนาม (Gatekeeper จะเตือน)
  - bundle มีไฟล์สื่อของเกม จึงอยู่นอก Git (`build/`) เหมือนผลอื่นที่สร้างจาก `assets/`
  - เกณฑ์ข้อสุดท้ายของเฟส 5 (เจ้าของงานลองเล่นบนเครื่องจริง) ยังค้างอยู่ bundle ช่วยให้ลองบนเครื่องที่ไม่มีเครื่องมือ Defold ได้

### หลังจบแผน

- (2026-12-22) เลขสุ่มใช้ `math.random` ของ Defold แทน `support/mt19937.lua` ซึ่งลบออกแล้ว (`D003`) เกมจริงตั้ง seed จากนาฬิกาตอนเปิด รอบทดสอบใช้ seed 2 ส่วนที่พูดถึง MT19937 ในแผนนี้เป็นประวัติ
- (2026-12-22) เจ้าของงานตัดสินให้เกม Defold แตกสายจาก baseline ได้ตามที่เห็นเหมาะ ความต่างที่ตั้งใจลงทะเบียนใน `defold/divergences.yaml` และ `make test-defold` ใช้ `tests/check_defold_divergences.py` แทน `intent-check verify --all` ดู [ความต่างที่ตั้งใจของเกม Defold](defold-divergences.md)

## 12. การวัดความคืบหน้า

| ตัวนับ | วัดอย่างไร | เป้า |
| --- | --- | --- |
| สเต็ปที่ตรง | รวมสเต็ปที่ตรงก่อนจุดต่างแรกของทุกเคส: `python3 tools/defold/progress.py` | 149,745 |
| เคสที่ผ่าน | จากคำสั่งเดียวกัน | 57 |
| โมดูลที่พอร์ต | โมดูลลอจิกที่มีไฟล์ Lua แล้ว | 39 |
| ภาพนิ่งที่ตรง | จากชุดภาพนิ่งของเฟส 5 | ครบชุด |

## 13. ความเสี่ยงและการรับมือ

| ความเสี่ยง | การรับมือ |
| --- | --- |
| ผลทศนิยมต่างระหว่าง C++ กับ LuaJIT | ทั้งคู่ใช้ double ตามมาตรฐาน IEEE 754 และลอจิกใช้แค่ `floor`/`ceil`/`round`/`lround`/`abs`/`min`/`max`/`clamp` ซึ่งได้ผลตรงทุกบิต (ไม่มี `sqrt` หรือฟังก์ชันตรีโกณ) คัดลอกนิพจน์ตามเดิม ตรวจบนเครื่อง x86-64 เท่านั้น เพราะบน ARM64 คอมไพเลอร์อาจรวมคูณบวกเป็นคำสั่งเดียว (FMA) ทำให้แม้ C++ เองก็ได้ผลต่างจากฐานอ้างอิง |
| ดัชนีเริ่ม 0 กับ 1 คลาดกัน | กฎในข้อ 6 และ `intent-check` ชี้ฟิลด์แรกที่ต่าง |
| ความหมายของจำนวนเต็ม (หาร มอดูโล แปลงชนิด unsigned) | ตัวช่วยใน `support/` และรายการตรวจในข้อ 6 ทุกครั้งที่รีวิว |
| MT19937 ไม่ตรง | เทสต์หน่วยเทียบ 10,000 ค่าแรกในเฟส 0 |
| ตรวจภาพไม่ได้ทุกเฟรมเพราะไม่มี API อ่านพิกเซล | ภาพนิ่งใต้ Xvfb ครอบคลุมทุกชนิดคำสั่งวาด ส่วนความถูกต้องรายสเต็ปมาจาก intent ซึ่งตรวจ draw list ทุกสเต็ป ถ้ายังไม่พอ ค่อยเพิ่ม native extension |
| ตัวอักษรไม่ตรงกับ SDL_ttf | เกิดจริงในเฟส 0 (`∞`) แก้แล้วด้วยการสร้างแผ่นตัวอักษรด้วย SDL_ttf เอง ภาพนิ่งเฟส 5 เจอตัวที่ขาดอีกหนึ่งตัว (`─`) เพิ่มช่วง U+2500–U+257F แล้ว ภาพที่มีข้อความมาก (หน้าทดสอบตัวเอง, TOP 5, ใส่ชื่อ) ตรงทุกพิกเซล |
| `reimpl/` เปลี่ยนระหว่างพอร์ต | งดแก้เกมเพลย์ หรือแก้ `reimpl/` ก่อนแล้วพอร์ตตามพร้อมอัดฐานอ้างอิงเฉพาะเคส |
| คำต้องห้ามชนกับศัพท์ของ Defold (`tile`, `frames`) | ตรวจเฉพาะไฟล์ Lua ของลอจิก และไม่ใช้ `tilemap`/`.tilesource` |
| ข้อจำกัด local และ upvalue ของ Lua 5.1 ในไฟล์ใหญ่ | รวมค่าคงที่ไว้ในตาราง |
| คนเปิด editor โดยยังไม่ได้ sync assets | `build.sh` เรียก `sync-assets` ก่อนเสมอ และ `defold/README.md` บอกขั้นตอน |

## 14. เรื่องที่ขอให้เจ้าของงานตัดสิน

เจ้าของงานอนุมัติตามข้อเสนอทุกข้อ (2026-12-21) ข้อ 6 ตัดสินตอนจบเฟส 6 ตามเดิม

1. วางโปรเจกต์ไว้ที่ `defold/` ตรงรากของ repo (เสนอ)
2. ตัววาดบน mesh ตามข้อ 7 (เสนอ) หรือ game object หนึ่งตัวต่อ sprite
3. ตรวจภาพด้วยภาพนิ่งใต้ Xvfb (เสนอ) หรือเพิ่ม native extension อ่านพิกเซลเพื่อใช้ `pixel-diff` ได้ทุกเฟรม ซึ่งต้องอนุญาต build server ของ Defold หรือตั้ง build server เองด้วย Docker
4. ตัด TUI ตั้งปุ่ม การสั่นจอย และ `--record-input` ออกจากรอบนี้ (เสนอ)
5. งดแก้เกมเพลย์ใน `reimpl/` ระหว่างพอร์ต (เสนอ)
6. หลังพอร์ตเสร็จ จะดูแล `reimpl/` (C++) ต่อคู่กัน หรือหยุดไว้ที่ tag (ตัดสินตอนจบเฟส 6)
   - **ตัดสินแล้ว (เจ้าของงาน 2026-12-22): หยุด `reimpl/` ไว้ที่ tag `reimpl-final`** ย้าย tag จาก `c35df09` มาที่ `dad6e7a` (`main` ล่าสุด ซึ่งเป็นตัวที่ Defold พอร์ตมา มีเล่นฟรี เมนู Pause และงานจอย) พร้อมข้อความที่บอกว่างาน reimplementation จาก MAME สิ้นสุดที่นี่ ต่อจากนี้พัฒนาเกมที่ Defold และจะแตะ `reimpl/` อีกเฉพาะเมื่อพอร์ตลงบอร์ดเล็กอย่าง Raspberry Pi
7. แก้บรรทัดท้าย `AGENTS.md` ที่ยังให้ทำงานบนสาขา `reimpl` ซึ่งลบไปแล้ว ให้เป็นสาขาที่ใช้จริง (`main` และ `defold`)
