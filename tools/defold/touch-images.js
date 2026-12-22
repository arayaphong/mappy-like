// Draws defold/touch/*.png from defold/touch/controls.svg, at twice the size on a common phone.
// Run by hand after editing the svg: node tools/defold/touch-images.js (needs Playwright's Chromium).
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
(async () => {
  const dir = path.join(__dirname, "../../defold/touch");
  const svg = fs.readFileSync(path.join(dir, "controls.svg"), "utf8");
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 500, height: 200 }, deviceScaleFactor: 2 });
  await page.setContent(`<body style="margin:0;background:transparent">${svg}</body>`);
  await page.addStyleTag({ content: "body > svg { display: block; width: 500px; height: 200px }" });
  for (const part of await page.$$eval("svg svg", all => all.map(e => ["id", "x", "y", "width", "height"].map(a => e.getAttribute(a))))) {
    const [x, y, width, height] = part.slice(1).map(Number);
    await page.screenshot({ path: path.join(dir, part[0] + ".png"), omitBackground: true, clip: { x, y, width, height } });
  }
  await browser.close();
})();
