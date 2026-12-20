// Renders tool/social_preview/social_preview.html to docs/social-preview.png (1280x640),
// the image to upload under GitHub Settings > General > Social preview:
//   node tool/social_preview/render.js "$PWD/tool/social_preview/social_preview.html" docs/social-preview.png
// Needs Node.js and Playwright with Chromium.
const { chromium } = require('playwright');
(async () => { const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1280, height: 640 }, deviceScaleFactor: 1 });
await p.goto('file://' + process.argv[2]); await p.waitForTimeout(500);
await p.screenshot({ path: process.argv[3] }); await b.close(); })();
