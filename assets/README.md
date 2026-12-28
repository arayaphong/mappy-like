# ต้นฉบับภาพ โมเดล และสื่อของเกม

ถ้าจะแก้รูปตัวละคร ให้เปิด [models/](models/) แล้วเลือกชื่อตัวละคร ถ้าจะดูภาพเคลื่อนไหวที่ความเร็วจริงในโปรแกรม 3D ให้ใช้ไฟล์ GLB จาก [Act Lab](../tools/acts/README.md) ส่วนรุ่นสำหรับ Defold ปรับเวลาคีย์เฟรมให้เหมาะกับการนำเข้าแล้วใช้ Lua ควบคุมจังหวะขณะเล่น

## ภาพที่ใช้ในเกม

| สิ่งที่ต้องการแก้ | ต้นฉบับใน Git |
| --- | --- |
| แมนชั่น หลังคา อิฐ และฉากโบนัส | [svg/house.mjs](svg/house.mjs) สร้าง SVG 23 ภาพจากรูปทรงและสีที่ใช้ร่วมกัน |
| ของสะสม 5 ชิ้น | [svg/items/](svg/items/) |
| ป้ายนีออนหน้าไตเติล | [svg/neon.mjs](svg/neon.mjs) ใช้แบบ A พร้อมแสงฟุ้ง |
| ลูกโป่ง ระฆัง คะแนนระฆัง และคลื่น Power Door | [msvg/](msvg/) เปิดไฟล์ SVG ในเบราว์เซอร์เพื่อดูการเคลื่อนไหวได้ |
| คะแนนของสะสม ตัวคูณ และคะแนนคลื่น | [svg/scores/](svg/scores/) |
| ไอคอนชีวิต จำนวนรอบ และตัวโน้ต | [svg/hud/](svg/hud/) แบบ B ทั้งห้า |
| GAME OVER, HURRY และป้ายโกโร่ | [svg/signs/](svg/signs/) |
| ฟอนต์ | [fonts/mappy.ttf](fonts/mappy.ttf) |

รัน `node tools/house-svg/build.mjs` เพื่อดู SVG แมนชั่นทีละภาพใน `build/art/house/` บิลด์เกมอ่านต้นฉบับโดยตรง แบบทดลองอื่นอยู่ใน [เครื่องมือเปรียบเทียบภาพ](../tools/house-svg/README.md)

## ข้อมูลอ้างอิง

[data/](data/) เก็บบทเดโมเดิมของแมพปี้และแมวไว้ศึกษาเทียบกับต้นฉบับ ส่วน `boot_sprite_test.tsv` ใช้ตรวจฉากเปิดเครื่อง ตัวเกมตั้งแต่ D086 เล่นเดโมเองและบิลด์ได้โดยไม่ใช้ TSV ทั้งสามไฟล์

## โมเดล 3D

| ตัวละคร | ไฟล์แก้รูปทรงและท่าทาง | ผลจาก `make defold` ใน `defold/generated/` |
| --- | --- | --- |
| แมปปี้ | [รูปทรง](models/mappy/model.mjs) · [ใบหน้า A](models/mappy/proposals.mjs) · [ท่าเดินและท่าอื่น](models/mappy/motion.mjs) · [ท่า M06](models/mappy/seated.mjs) | `mappy.glb` |
| โกโร่ | [รูปทรง](models/goro/model.mjs) · [ตา](models/goro/eyes.mjs) · [ป้าย](models/goro/sign.mjs) · [ท่าทาง](models/goro/motion.mjs) | `goro.glb` |
| เหมียวกี้ | [รูปทรง](models/meowky/model.mjs) · [ใบหน้า](models/meowky/face-a.mjs) · [ท่าทาง](models/meowky/motion.mjs) | `meowky.glb` |
| โกเซ็นโซ่ | [เหรียญ](models/gosenzo/coin.mjs) · [หน้า A5b](models/gosenzo/A5b.svg) | `gosenzo.glb` และ `gosenzo.png` |

[models/shared/](models/shared/) เก็บโค้ดสร้างพื้นผิวและโครงกระดูกที่ตัวละครใช้ร่วมกัน [Act Lab](../tools/acts/README.md) ใช้ต้นฉบับชุดเดียวกันและส่งออก GLB สำหรับเปิดดูแยกใน `build/web-preview/<ชื่อตัวละคร>/`

Defold อ้างไฟล์ [ประตูธรรมดา](../defold/doors/b.glb) และ [Power Door](../defold/doors/d.glb) พร้อมพื้นผิวจาก [defold/doors/](../defold/doors/) โดยตรง [ปุ่มสัมผัส](../defold/touch/) และ [ไอคอนแอป](../defold/icon/) อยู่ในโปรเจกต์ Defold เช่นกัน

## ไฟล์ที่เตรียมในเครื่อง

รันคำสั่งจากรากโปรเจกต์ ดู[วิธีเตรียมเครื่อง](../docs/setup.md) สำหรับการติดตั้งครั้งแรก

| ต้องการใช้งาน | คำสั่ง | ตำแหน่งไฟล์ |
| --- | --- | --- |
| เตรียมสื่อและสร้างไฟล์สำหรับ Defold ในคำสั่งเดียว | [`./rebuild-assets.sh`](../rebuild-assets.sh) | `assets/local/game/` และ `defold/generated/` |
| ดึงเฉพาะสื่อเกมจาก ZIP | `make rip-assets` | `assets/local/game/` มีโลโก้ NAMCO ใน `ui/` และ WAV 21 ไฟล์ใน `audio/` |
| เทียบภาพและรันทดสอบ | `make rip-reference-assets` | `assets/local/reference/` มี PNG 47 ไฟล์ใน `house/`, `sprites/` และ `ui/` |
| เปิดเกมด้วย Defold | `make defold` | `defold/generated/` มีแอตลาส โมเดล และไฟล์ที่เกมอ่าน |

เครื่องที่ใช้โครงสร้างก่อน D082 รัน `npm ci` แล้ว `make migrate-assets` เพื่อย้ายไฟล์จากชุดเดิมได้โดยไม่ต้องใช้ ZIP คำสั่งนี้ตรวจไฟล์ก่อนย้ายและข้ามปลายทางที่มีอยู่แล้ว ตรวจแยกด้วย `make check-assets` และ `make check-reference-assets` ได้ทุกเมื่อ

Git เก็บต้นฉบับไว้ในโฟลเดอร์ตามตารางด้านบน ส่วน `assets/local/`, `defold/generated/` และ `build/` อยู่เฉพาะในเครื่อง การบิลด์ครั้งถัดไปอาจเขียนทับไฟล์ที่สร้างไว้
