const path=require('path'),fs=require('fs');
const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
(async()=>{
const browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true});
const page=await browser.newPage({viewport:{width:580,height:138}});
await page.setContent('<style>*{margin:0}canvas{width:580px;height:138px;image-rendering:pixelated}</style><canvas></canvas>');
await page.addScriptTag({path:path.join(__dirname,'../panel/ui/landscape.js')});
await page.evaluate(()=>drawLandscape(document.querySelector('canvas')));
await page.screenshot({path:path.join(__dirname,'../lib/banner.png')});
await browser.close();
})();
