const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright-core');
(async()=>{
  const base=path.resolve(__dirname,'..'),temp=path.resolve(base,'../build/ig');
  const browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true});
  try{
    for(const [width,height] of [[1440,1000],[390,844]]){
      const page=await browser.newPage({viewport:{width,height}});
      const errors=[];
      page.on('pageerror',e=>errors.push(e.message));
      page.on('requestfailed',r=>{if(r.failure().errorText!=='net::ERR_ABORTED')errors.push(r.url())});
      // Verify the clipboard payload without changing the user's clipboard.
      await page.addInitScript(()=>Object.defineProperty(navigator,'clipboard',{value:{writeText:async value=>{window.lastCopy=value}}}));
      await page.goto(pathToFileURL(path.join(base,'preview/index.html')).href);
      await page.evaluate(async()=>{await document.fonts.ready;await Promise.all([...document.images].filter(i=>i.hasAttribute("src")).map(i=>i.decode()))});
      const shot=label=>page.screenshot({path:path.join(temp,label+'-'+width+'.jpg'),quality:89});
      await shot('gallery');
      assert.equal(await page.locator('article').count(),48);
      assert.equal(await page.evaluate(()=>[...document.querySelectorAll('article img')].every(i=>i.alt&&i.naturalWidth>0)),true);
      for(const [id,count] of Object.entries({feed_posts:15,square_posts:5,stories:5,reel_covers:5,profile:28,carousels:18})){
        await page.click('[data-filter="'+id+'"]');
        assert.equal(await page.locator('article').count(),count);
        assert.ok(await page.evaluate(()=>document.body.scrollWidth<=window.innerWidth));
        if(id==='profile')await shot('profile');
      }
      await page.click('[data-open="C101"]');
      await page.locator('#full').evaluate(i=>i.decode());
      assert.equal(await page.locator('#thumbrow button').count(),6);
      await page.click('#next');
      await page.locator('#full').evaluate(i=>i.decode());
      await shot('detail');
      assert.equal(await page.locator('#counter').textContent(),'Slide 2 / 6');
      await page.click('#copy');
      assert.equal(await page.evaluate(()=>window.lastCopy),await page.locator('#caption').textContent());
      await page.keyboard.press('Escape');
      await page.click('[data-filter="all"]');
      await page.fill('input','F03');
      assert.equal(await page.locator('article').count(),1);
      await page.click('.picture');
      await page.locator('#full').evaluate(i=>i.decode());
      assert.equal(await page.locator('#full').evaluate(i=>i.naturalWidth),1080);
      assert.ok((await page.getAttribute('#download','href')).endsWith('.png'));
      await page.click('#close');
      assert.deepEqual(errors,[]);
      console.log('Gallery passed',width,height);
      await page.close();
    }
  } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
