// SPDX-License-Identifier: MIT
// TC-PAGE-005 TC-PAGE-006 TC-PAGE-007 TC-PAGE-008 TC-PAGE-009 TC-PAGE-010
module.exports=async({page,gpu,width,assert,url})=>{
  const text=id=>page.locator('#'+id).textContent()
  const click=id=>page.locator('#'+id).click()
  assert(await page.locator('#run').isDisabled())
  for(let n=0;n<6;n++)await click('step')
  assert.equal(await text('sent'),'20')
  assert.equal(await text('queue'),'4 / 8')
  if(process.env.COLLECT_CAPTURE&&gpu)await page.locator('#demo').screenshot({path:process.env.COLLECT_CAPTURE+width+'.png'})
  if(!gpu)assert(await page.locator('#fallback').isVisible())
  await page.locator('#batches button').last().click()
  assert.match(await text('detail'),/Batch 6/)
  await click('replay')
  assert(await page.locator('#RATE_N').isDisabled())
  for(let i=0;i<4;i++)await click('step')
  assert.equal(await text('refused'),'10')
  await click('sim')
  assert.equal(await text('queue'),'0 / 8')
  if(gpu&&width===1440) {
    await click('step')
    const selected=await text('detail')
    await page.evaluate(()=>document.querySelector('canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext())
    await page.locator('#fallback').waitFor({state:'visible'})
    assert.equal(selected,await text('detail'))
    await page.route('**/manifest.json',route=>route.fulfill({json:{schema:0}}))
    await page.reload()
    await page.locator('#error').waitFor({state:'visible'})
    assert.match(await text('error'),/Invalid recording manifest/)
    await page.unroute('**/manifest.json')
    await click('retry')
    await page.waitForFunction(()=>window.sceneReady===true)
  }
}
