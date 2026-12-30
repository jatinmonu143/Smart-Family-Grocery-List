const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright-core');
const base=path.resolve(__dirname,'..');
const scratch=path.resolve(base,'../build/ig');
const locale=process.argv[2];
const config=JSON.parse(fs.readFileSync(path.join(scratch,'campaign.json')));
if(locale){
  const localText=JSON.parse(fs.readFileSync(path.join(base,config.localeOverrides[locale])));
  config.language=locale;
  config.entries.forEach(r=>Object.assign(r,localText[r.id]));
}
const launch={headless:true,executablePath:process.env.CHROME_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'};
async function render(){
  const browser=await chromium.launch(launch);
  const geometry={};
  try{
    const page=await browser.newPage({viewport:{width:1080,height:1920},deviceScaleFactor:1});
    page.on('pageerror',e=>{throw e});
    await page.goto(pathToFileURL(path.resolve(base,'design_templates/post.html')).href);
    const entries=config.entries;
    for(const row of entries){
      const report=await page.evaluate(([c,r])=>window.paint(c,r),[config,row]);
      geometry[row.id]=report;
      if(report.errors.length)console.error(row.id,report.errors.join('; '));
      const file=locale?path.join(scratch,'proof-'+locale,row.path):path.join(base,row.path);
      fs.mkdirSync(path.dirname(file),{recursive:true});
      await page.screenshot({path:file,clip:{x:0,y:0,width:1080,height:row.height},type:'png',animations:'disabled'});
      process.stdout.write(row.id+' ');
    }
    fs.writeFileSync(path.join(scratch,locale?'geometry-'+locale+'.json':'geometry.json'),JSON.stringify(geometry,null,2));
    console.log('\nExported '+entries.length+' PNGs');
  }finally{await browser.close()}
}
render().catch(e=>{console.error(e);process.exitCode=1});
