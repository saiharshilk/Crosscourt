// Exercise the shipped page with simulated Safari events. Run with node Tests/phone.js.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const source=fs.readFileSync('Assets/racket.html','utf8').split('<script>')[1].split('</script>')[0]
const ui={},listeners={},sent=[]
const page={isSecureContext:true,location:{hash:'#private'},navigator:{},crypto:require('node:crypto'),sessionStorage:{},performance,
  document:{body:{},querySelector(s){return ui[s]={}},addEventListener(k,f){listeners[k]=f}},
  addEventListener(k,f){listeners[k]=f},DeviceMotionEvent:{async requestPermission(){return 'granted'}},
  setInterval(){},setTimeout,clearTimeout,AbortController,async fetch(url,options){
    assert.equal(url,'/motion');assert.equal(options.headers['X-Racket'],'private')
    sent.push(JSON.parse(options.body));return {ok:true,status:204}
  }}
page.window=page
vm.runInNewContext(source,page)
async function test(){
 const sample={rotationRate:{alpha:1,beta:2,gamma:3},accelerationIncludingGravity:{x:0,y:9.8,z:0}}
 await listeners.devicemotion(sample);assert.equal(sent.length,0)
 await ui['#go'].onclick();assert.equal(page.document.body.className,'live')
 listeners.deviceorientation({alpha:45,beta:0,gamma:-90})
 await listeners.devicemotion(sample);assert.deepEqual(sent[0].rate,[1,2,3])
 assert.deepEqual(sent[0].angles,[45,0,-90])
 await ui['#go'].onclick();await listeners.devicemotion(sample)
 assert.equal(sent[1].tap,1);assert.equal(sent[1].id,sent[0].id)
 const inFlight=listeners.devicemotion(sample)
 listeners.devicemotion({...sample,rotationRate:{alpha:52}})
 listeners.devicemotion({...sample,rotationRate:{alpha:4}})
 await inFlight
 assert.equal(sent[3].rate[0],52)
 await listeners.devicemotion({...sample,rotationRate:null})
 assert.deepEqual(sent[4].rate,[0,0,0])
 page.document.hidden=true;listeners.visibilitychange()
 await listeners.devicemotion(sample);assert.equal(sent.length,5)
 console.log('Phone page simulation passed. Permission, rate axes, tap, session and hidden-page stop.')
}
test().catch(e=>{console.error(e);process.exitCode=1})
