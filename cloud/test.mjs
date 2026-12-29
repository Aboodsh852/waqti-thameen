import { test } from 'node:test'
import { strict as assert } from 'node:assert'
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import { timingSafeEqual, randomUUID } from 'node:crypto'
import worker, {identity} from './worker.mjs'
import { sampleWard } from './question.mjs'
import { decent, plain } from './safety.mjs'
import { page } from './pages.mjs'

crypto.subtle.timingSafeEqual ??= timingSafeEqual
function setup(manager=null) {
  const db=new DatabaseSync(':memory:')
  db.exec(readFileSync(new URL('./migrations/0001_reading.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0002_plans.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0003_majlis.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0004_safety.sql',import.meta.url),'utf8')); db.exec('PRAGMA foreign_keys=ON')
  db.exec(readFileSync(new URL('./migrations/0005_push.sql',import.meta.url),'utf8'))
  if(manager)manager.db=db
  if(manager)manager.grant=id=>db.prepare("INSERT INTO administrators VALUES (?,?)").run(id,Date.now())
  const shelf=new Map()
  const asks=new DatabaseSync(':memory:'); asks.exec(readFileSync(new URL('./ask/schema.sql',import.meta.url),'utf8')); if(manager)manager.asks=asks
  const wrap=db=>({
    prepare(query) {
      const stmt=db.prepare(query)
      return {bind:(...args)=>({
        first:async()=>stmt.get(...args),run:async()=>({meta:stmt.run(...args)}),all:async()=>({results:stmt.all(...args)}),now:()=>({meta:stmt.run(...args)})
      })}
    },batch:async list=>list.map(s=>s.now())
  })
  const env={PEPPER:randomUUID(), AI:manager?.ai, ASKS:wrap(asks), BUCKET:{
    put:async(k,b)=>{ shelf.set(k,new Uint8Array(await new Response(b).arrayBuffer())) },
    get:async k=>{ const b=shelf.get(k); return b&&{body:b,size:b.length,arrayBuffer:async()=>b.buffer,text:async()=>new TextDecoder().decode(b)} },
    delete:async k=>{ shelf.delete(k) }
  }, DB:{
    prepare(query) {
      const stmt=db.prepare(query)
      return {bind:(...args)=>({
        first:()=>stmt.get(...args),run:()=>({meta:stmt.run(...args)}),all:()=>({results:stmt.all(...args)})
      })}
    },batch:async list=>{
      db.exec("BEGIN")
      try {const results=list.map(s=>s.run()); db.exec("COMMIT");return results}
      catch(e){ db.exec("ROLLBACK"); throw e }
    }
  }}
  if(manager)manager.env=env
  return async function call(name,data=null,token='',expected=200) {
    const body=typeof data==='string'?data:data?JSON.stringify(data):undefined
    const headers={'Content-Type':'application/json','Authorization':'Bearer '+token,
      'Content-Length':String(Buffer.byteLength(body||''))}
    const r=await worker.fetch(new Request('https://example.invalid/v1/'+name,{method:body?'POST':'GET',headers,body}),env,{waitUntil:()=>{}})
    assert.equal(r.status,expected,name)
    return r.headers.get('content-type').includes('json')?r.json():r.text()
  }
}
test('the public selection returns a build marker without authentication', async () => {
  const r = await worker.fetch(new Request('https://example.invalid/v1/selection'), {
    DB: { prepare: () => ({ bind: () => ({ first: () => null, all: () => ({results: []}) }) }) }
  }, {})
  assert.equal(r.status, 200)
  assert.equal(r.headers.get('X-Waqti-Version'), '2.8.0')
})
test('the café: its facts need no account, and both apps carry the same ones for the first opening', async () => {
  const r=await setup()('rakwa'), read=p=>JSON.parse(readFileSync(new URL('../'+p,import.meta.url),'utf8'))
  for(const file of ['android/app/src/main/assets/rakwa.json','ios/Content/rakwa.json']) assert.ok(read(file).v<=r.v&&(read(file).v<r.v||Object.keys(read(file)).every(k=>k in r)),file)
  for(const [day,[from,to]] of Object.entries(r.hours)) assert.ok(+day>=1&&+day<=7&&from>=0&&from<to&&to<=1440,day)
  assert.ok(!(r.women in r.hours)&&Number.isInteger(r.books)&&/^\+962\d{9}$/.test(r.phone)&&r.photos.every(x=>x.length===3))
  for(const k of ['map','facebook','instagram','film']) assert.ok(r[k].startsWith('https://'),k)
})
test('identifier normalization',()=>{
  assert.equal(identity(' +٩٦٢ ٧٩-١٢٣٤٥٦٧ '),'+962791234567')
  assert.equal(identity(' Test@Example.COM '),'test@example.com')
  assert.throws(()=>identity('123'))
})
test('privacy, reviews, reporting and quiz',async()=>{
  const call=setup()
  const password=randomUUID()
  const create=async name=>(await call('register',{identifier:name+'@example.invalid',name,password})).token
  const a=await create('reader-a'),b=await create('reader-b')
  await call('shelf',{data:{note:'private'},version:0},a)
  assert.deepEqual((await call('shelf',null,b)).data,{})
  await call('posts',{title:'عنوان',book:'one',body:'رائع جدا',stars:4},a)
  const {items:[p]}=await call('posts?book=one',null,b)
  assert.equal(p.mine,0)
  await call('remove',{id:p.id},b)
  assert.equal((await call('posts',null,b)).items.length,1)
  await call('report',{id:p.id},b)
  assert.equal((await call('posts',null,b)).items.length,0)
  assert.equal((await call('posts',null,a)).items.length,1)
  const {day,correct}=await call('quiz',null,b)
  assert.equal(correct,-1)
  const first=await call('quiz',{day,answer:0},b)
  const retry=await call('quiz',{day,answer:first.score?((first.correct+1)%3):first.correct},b)
  assert.equal(retry.score,first.score)
  await call('delete',{password},a)
  await call('shelf',null,a,401)
  assert.equal((await call('posts',null,b)).items.length,0)
})
test('administration, fixed schedule, privacy, conflicts and automatic transition',async()=>{
  const manager={}, call=setup(manager)
  const create=async name=>call('register',{identifier:name+'@example.invalid',name,password:randomUUID(),admin:true})
  const owner=await create('owner')
  const reader=await create('reader')
  await call('admin',null,owner.token,403)
  manager.grant(owner.id)
  const {today}=await call('admin',null,owner.token)
  const plan={title:'القارئ',author:'مؤلف',first:5,last:14,parts:3,start:today,pdf_id:'sh-26537',prompt:'كيف تغيّرت فكرتك؟'}
  await call('admin/plan',plan,reader.token,403)
  await call('admin/plan',{...plan,parts:50},owner.token,400)
  await call('admin/plan',{...plan,start:'2028-02-31'},owner.token,400)
  const current=await call('admin/plan',plan,owner.token,201)
  assert.deepEqual(current.days.map(d=>[d.from,d.to]),[[5,7],[8,10],[11,14]])
  await call('admin/plan',plan,owner.token,409)
  await call('admin/cancel',{id:current.id},owner.token,409)
  const future=await call('admin/plan',{...plan,start:new Date(Date.parse(today)+86400000*7).toISOString().slice(0,10)},owner.token,201)
  const schedule=await call('selection')
  assert.equal(schedule.id,current.id)
  assert.equal(schedule.next.id,future.id)
  await call('admin/cancel',{id:future.id},owner.token)
  assert.equal((await call('selection')).next,null)
  const data={['min-'+today]:15,'done-one':true,'total-one':10,'note-one':'personal notes'}
  await call('shelf',{version:0,data},reader.token)
  await call('shelf',{version:0,data:{}},reader.token,409)
  await call('posts',{title:'عنوان',book:'x',body:'مثال قصير',stars:5},reader.token)
  const id=(await call('posts',null,owner.token)).items[0].id
  await call('report',{id},owner.token)
  const stats=await call('admin',null,owner.token)
  assert.equal(stats.metrics.minutes,15)
  assert.equal(stats.metrics.active,1)
  assert.equal(stats.metrics.completed,1)
  assert.equal(stats.flags[0].id,id)
  assert.equal(JSON.stringify(stats).includes('personal notes'),false)
  await call('admin/moderate',{id,action:'remove'},owner.token)
  assert.equal((await call('posts',null,reader.token)).items.length,0)
  assert.equal(stats.metrics.today,1); assert.ok(stats.metrics.fresh>=2)
})

test('the administration sees how many questions were asked, and settles an answer that readers reported',async()=>{
  const manager={}, call=setup(manager), password=randomUUID()
  const owner=await call('register',{identifier:'asks@example.invalid',name:'مدير',password}), reader=await call('register',{identifier:'asker@example.invalid',name:'قارئ',password})
  manager.grant(owner.id)
  const {today,asks:none}=await call('admin',null,owner.token)
  assert.deepEqual(none,{days:[],sure:0,books:0,none:0,failed:0,spent:0,cents:0,flagged:[]})
  const db=manager.asks, use=(day,who,n)=>db.prepare('INSERT INTO uses VALUES(?,?,?)').run(day,who,n), utc=new Date().toISOString().slice(0,10)
  use(today,'d:phone-a',4); use(today,'d:phone-b',1); use(today,'try:phone-a',9); use(today,'w:phone-a:x',1)
  for(const [k,n] of [['sure',3],['tool heirs',1],['near',2],['none',1],['busy',1],['sec5',6]]) use(utc,'log:'+k,n)
  use(utc,'neurons',30000)
  const flag=(id,who)=>db.prepare('INSERT INTO flags VALUES(?,?,?,?,?,?)').run(id,who,1,'wrong','ما السؤال؟','الجواب')
  flag('one','a'); flag('one','b'); flag('two','a'); db.prepare("INSERT INTO answers(id,made,body) VALUES('one',1,'{}')").run()
  const {asks}=await call('admin',null,owner.token)
  assert.deepEqual(asks.days,[{day:today,count:5,readers:2}])
  assert.deepEqual([asks.sure,asks.books,asks.none,asks.failed,asks.spent,asks.cents],[4,2,1,1,75,22])
  assert.deepEqual(asks.flagged.map(f=>[f.id,f.flags]).sort(),[['one',2],['two',1]])
  assert.equal(JSON.stringify(asks).includes('phone'),false)
  await call('admin/answer',{id:'one',action:'remove'},reader.token,403)
  await call('admin/answer',{id:'one',action:'remove'},owner.token); await call('admin/answer',{id:'two',action:'keep'},owner.token)
  assert.deepEqual((await call('admin',null,owner.token)).asks.flagged,[])
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM answers').get().n,0); assert.equal(db.prepare("SELECT COUNT(*) AS n FROM flags WHERE who='owner'").get().n,1)
})
test('a circle: join, read in order, answer once, share, and every point has one reason',async()=>{
  const book='الوقت أنفس ما عني الإنسان بحفظه وهو أسهل ما يضيع عليه في كل يوم من أيام عمره.\n'.repeat(120)
  const said='# ما أنفس ما يحفظه الإنسان؟\n+ وقته\n- ماله\n- داره\n- ثوبه\n> الوقت أنفس ما عني الإنسان بحفظه'
  const tell=t=>new Response('data: '+JSON.stringify({choices:[{delta:{content:t}}]})+'\n\n').body
  const manager={ai:{run:async(m,i)=>{ const u=i.messages[1].content, t=i.messages[0].content.includes('قارئ دقيق')?/(\d)\) وقته/.exec(u)[1]:said; return i.stream?tell(t):{choices:[{message:{content:t}}]} }}}, call=setup(manager)
  const create=async name=>call('register',{identifier:name+'@example.invalid',name,password:randomUUID()})
  const owner=await create('owner'),a=await create('reader-a'),b=await create('reader-b'); manager.grant(owner.id)
  assert.equal((await call('majlis',null,a.token)).none,true)
  await call('admin/file?kind=txt',book,a.token,403)
  await call('admin/file?kind=pdf',book,owner.token,400)
  const {id:file}=await call('admin/file?kind=txt',book,owner.token,201)
  const {today}=await call('admin',null,owner.token)
  const p=await call('admin/plan',{title:'قيمة الوقت',author:'مؤلف',first:1,last:6,parts:3,start:today,pdf_id:file},owner.token,201)
  const ward=async(who,n=0)=>call(`majlis/ward?id=${p.id}&part=${n}`,null,who.token), me=async who=>call('majlis',null,who.token)
  await call('majlis/file?id='+p.id,null,a.token,403)
  for(const who of [a,a,b]) await call('majlis/join',{id:p.id},who.token)
  assert.equal(await call('majlis/file?id='+p.id,null,a.token),book)
  assert.deepEqual(await ward(a),{locked:true,count:0})
  await call('majlis/benefit',{id:p.id,part:0,body:'فائدة قبل القراءة'},a.token,409)
  await call('majlis/done',{id:p.id,part:1},a.token,409)
  assert.equal((await call('majlis/done',{id:p.id,part:0},a.token)).gained,15)
  assert.equal((await call('majlis/done',{id:p.id,part:0},a.token)).gained,0)
  assert.equal((await me(a)).points,15)
  assert.deepEqual([(await ward(a)).question,(await ward(a)).pending],[null,true]); await call('majlis/ask',{id:p.id,part:0},a.token)
  const w=await ward(a), right=w.question.options.indexOf('وقته')
  assert.equal(w.question.options.length,4); assert.equal('correct' in w.question,false)
  const first=await call('majlis/answer',{id:p.id,part:0,choice:(right+1)%4},a.token)
  assert.equal(first.gained,2); assert.equal(first.question.correct,right); assert.match(first.question.quote,/^الوقت أنفس/)
  assert.equal((await call('majlis/answer',{id:p.id,part:0,choice:right},a.token)).question.choice,(right+1)%4)
  await call('admin/majlis/question',{id:p.id,part:0,question:'سؤال بديل هنا؟',options:['أ','ب'],correct:0},owner.token,409)
  assert.equal((await call('majlis/benefit',{id:p.id,part:0,body:'الوقت رأس المال'},a.token)).gained,5)
  assert.equal((await call('majlis/benefit',{id:p.id,part:0,body:'فائدة ثانية هنا'},a.token)).gained,0)
  await call('majlis/done',{id:p.id,part:0},b.token)
  const gem=(await ward(b)).items.find(x=>x.body==='الوقت رأس المال')
  for(const _ of [1,2]) await call('majlis/thank',{benefit:gem.id,on:true},b.token)
  await call('majlis/thank',{benefit:gem.id,on:true},a.token,400)
  await call('majlis/benefit',{id:p.id,part:0,body:'أحسنت النقل',parent:gem.id},b.token)
  const now=await me(a)
  assert.deepEqual([now.points,now.rank,now.members,now.board[0].me,now.done[0].wrote],[23,1,2,1,2])
  assert.equal((await ward(a)).items[0].replies[0].body,'أحسنت النقل')
  await call('majlis/report',{benefit:gem.id},b.token)
  assert.equal((await ward(b)).items.length,1)
  const desk=await call('admin/majlis?id='+p.id,null,owner.token)
  assert.deepEqual([desk.flags[0].id,desk.wards[0].done,desk.questions.length],[gem.id,2,1])
  await call('admin/majlis?id='+p.id,null,a.token,403)
  await call('admin/majlis/moderate',{id:p.id,benefit:gem.id,action:'remove'},owner.token)
  assert.equal((await me(a)).points,22)
  await call('majlis/done',{id:p.id,part:1},a.token,409) // tomorrow's pages wait for tomorrow
  const q=await call('admin/majlis/compose',{id:p.id,part:2},owner.token); assert.equal(q.options[q.correct],'وقته')
  await call('majlis/leave',{id:p.id},a.token); assert.equal((await me(a)).joined,false); assert.equal((await me(b)).members,1)
})
test('the ward sample represents the end of a long reading, and skips identical pages',()=>{
  const pages = Array.from({length:7}, (_,i)=>`الباب ${i}. `+'كلمات من هذا الباب. '.repeat(90))
  const sample=sampleWard(pages)
  assert.ok(sample.length<4650)
  for(let i=0;i<7;i++) assert.ok(sample.includes('الباب '+i))
  assert.equal(sampleWard([pages[0],pages[0]]),pages[0].trim())
})

test('foul words are refused as whole words, and a book\'s own words pass',()=>{
  for(const t of ['يا كــلب','انت شَرموطة','what the FUCK','ابن الكلب']) assert.equal(decent(t),false,t)
  for(const t of ['قصة أصحاب الكهف وكلبهم','من ولغ الكلب في إنائه','وللعاهر الحجر','حكم سؤر الحمار','باب الزنا والقذف','من قال لأخيه يا كافر']) assert.equal(decent(t),true,t)
  assert.equal(plain('زوروا https://x.example'),false); assert.equal(plain('قرأت من ص ٣ إلى ص ٥'),true)
})
test('a reader blocks another, and the administration stops one who abuses',async()=>{
  const manager={}, call=setup(manager), password=randomUUID(), create=async name=>call('register',{identifier:name+'@example.invalid',name,password})
  const owner=await create('owner'),a=await create('reader-a'),b=await create('reader-b'),c=await create('reader-c'),d=await create('reader-d'); manager.grant(owner.id)
  const write=(who,body,code=200)=>call('posts',{title:'عنوان',book:'one',body,stars:4},who.token,code), seen=async who=>(await call('posts?book=one',null,who.token)).items.map(p=>p.body)
  assert.equal((await write(a,'يا كلب',422)).error,'words'); assert.equal((await write(a,'تعال www.spam.example',422)).error,'links')
  await call('register',{identifier:'z@example.invalid',name:'شرموطة',password},'',422)
  await write(a,'رأي أول'); await write(b,'رأي ثان')
  const post=(await call('posts?book=one',null,b.token)).items.find(p=>p.body==='رأي أول')
  await call('block',{post:post.id},a.token,400) // not oneself
  await call('block',{post:post.id},b.token)
  assert.deepEqual(await seen(b),['رأي ثان']); assert.deepEqual(await seen(a),['رأي أول']); assert.equal((await seen(c)).length,2) // neither sees the other
  const [kept]=(await call('blocks',null,b.token)).items; assert.equal(kept.name,'reader-a')
  await call('unblock',{id:kept.id},b.token); assert.equal((await call('blocks',null,b.token)).items.length,0); assert.equal((await seen(a)).length,2)
  // three reports hide it from everyone but its writer; the administration then stops the writer
  await call('report',{id:post.id},c.token); await call('report',{id:post.id},d.token)
  assert.ok(!(await seen(owner)).includes('رأي أول')); assert.ok((await seen(a)).includes('رأي أول'))
  assert.ok((await call('admin',null,owner.token)).flags.some(f=>f.id===post.id))
  await call('admin/moderate',{id:post.id,action:'mute'},owner.token)
  assert.ok(!(await seen(a)).includes('رأي أول')); assert.equal((await write(a,'أكتب بعد الإيقاف',403)).error,'muted')
})
test('the public pages stand alone, and one of them deletes an account',async()=>{
  for(const [path,word] of [['/privacy','الشاملة'],['/terms','الحظر'],['/support','alerteqaa.jo@gmail.com'],['/delete-account','<form'],['/','سياسة الخصوصية']]) {
    const r=await page(path), t=await r.text(); assert.equal(r.status,200); assert.match(r.headers.get('content-type'),/text\/html/); assert.ok(t.includes(word),path); assert.ok(t.includes('dir="rtl"')); assert.doesNotMatch(r.headers.get('content-security-policy'),/unsafe/) }
  assert.equal((await page('/nothing')).status,404)
  const r=await worker.fetch(new Request('https://example.invalid/privacy',{method:'HEAD'}),{DB:{prepare(){}}},{waitUntil(){}}); assert.equal(r.status,200)
})

import {drain,tick} from './push.mjs'

test('push: targeted events, replay, privacy, membership, daily reminders and sign-out',async()=>{
  const manager={},call=setup(manager),{db,env}=manager
  const create=name=>call('register',{name,password:randomUUID(),identifier:name+'@example.invalid'})
  const owner=await create('Owner'),a=await create('ReaderA'),b=await create('ReaderB'),c=await create('ReaderC')
  manager.grant(owner.id)
  const register=(u,d,choices)=>call('push/device',{device:d.repeat(64),installation:u.id,choices},u.token)
  const inbox=async u=>(await call('push/inbox',null,u.token)).items
  const kinds=['plans','daily','messages','replies','thanks']
  await register(a,'a',kinds);await register(b,'b',['replies','messages']);await register(c,'c',['messages'])
  await call('push/device',{device:'a',installation:a.id,choices:['plans']},a.token,400)
  await call('push/inbox',null,'',401)
  const now=Date.now(),today=new Date(now+10800000).toISOString().slice(0,10)
  const p=await call('admin/plan',{title:'كتاب الوقت',author:'كاتب',first:1,last:20,parts:4,start:today,pdf_id:'sh-147927'},owner.token,201)
  for(const u of [a,b])await call('majlis/join',{id:p.id},u.token)
  const announcement={members:true,body:'لقاء المجلس اليوم',nonce:randomUUID()}
  await call('admin/announce',announcement,c.token,403)
  for(const i of [1,2])await call('admin/announce',announcement,owner.token)
  assert.equal((await inbox(c)).some(x=>x.kind==='messages'),false)
  assert.equal((await inbox(a)).filter(x=>x.kind==='messages').length,1)
  for(const u of [a,b])await call('majlis/done',{id:p.id,part:0},u.token)
  await call('majlis/benefit',{id:p.id,part:0,body:'القراءة مفيدة'},a.token)
  const parent=db.prepare('SELECT id FROM benefits').get().id
  await call('majlis/benefit',{id:p.id,part:0,parent,body:'أحسنت النقل'},b.token)
  for(const i of [1,2])await call('majlis/thank',{benefit:parent,on:true},b.token)
  assert.equal((await inbox(a)).filter(x=>x.kind==='replies').length,1)
  assert.equal((await inbox(b)).some(x=>x.kind==='replies'),false)
  assert.equal((await inbox(a)).filter(x=>x.kind==='thanks').length,1)
  db.exec('UPDATE push_queue SET due=0')
  const sent=[],send=async(_,device,n)=>{sent.push(device[0]+':'+n.kind);return {ok:true}}
  await Promise.all([drain({...env,APNS_KEY:'test'},send),drain({...env,APNS_KEY:'test'},send)])
  assert.deepEqual(sent.sort(),['a:messages','a:plans','a:replies','a:thanks','b:messages'])
  await call('majlis/benefit',{id:p.id,part:0,parent,body:'فائدة جديدة'},b.token)
  db.prepare('INSERT INTO blocks VALUES(?,?,?)').run(a.id,b.id,now)
  await drain({...env,APNS_KEY:'test'},send)
  assert.equal(sent.length,5)
  assert.equal((await inbox(a)).some(x=>x.kind==='replies'),false)
  const morning=Date.parse(today+'T06:00:00Z')+86400000
  await tick(env,morning);await tick(env,morning+300000)
  assert.equal((await inbox(a)).filter(x=>x.kind==='daily').length,1)
  assert.equal((await inbox(c)).some(x=>x.kind==='daily'),false)
  await call('logout',{},a.token)
  assert.equal(db.prepare('SELECT count(*) n FROM push_queue').get().n,0)
  await register(b,'b',[])
  await call('admin/announce',{...announcement,members:false,nonce:randomUUID()},owner.token)
  assert.equal(db.prepare('SELECT count(*) n FROM push_queue').get().n,1)
  await drain({...env,APNS_KEY:'test'},async()=>({invalid:true}))
  assert.equal(db.prepare('SELECT count(*) n FROM push_devices').get().n,0)
})

test('Apple push transport stays on the APNs origin without forwarding credentials or private text',async()=>{
  const {deliver}=await import('./push.mjs')
  const pair=await crypto.subtle.generateKey({name:'ECDSA',namedCurve:'P-256'},true,['sign','verify'])
  const APNS_KEY=Buffer.from(await crypto.subtle.exportKey('pkcs8',pair.privateKey)).toString('base64')
  const original=globalThis.fetch
  try {
    globalThis.fetch=async(url,opts)=>{
      assert.equal(url,'https://api.push.apple.com/3/device/'+'0'.repeat(64))
      assert.equal(opts.redirect,'manual')
      assert.equal(opts.headers['apns-topic'],'app.waqti.thameen')
      assert.equal(opts.headers['apns-push-type'],'alert')
      assert.equal(JSON.parse(opts.body).open,'inbox')
      assert.ok(!opts.body.includes('private example'))
      return Response.json({reason:'BadDeviceToken'},{status:400})
    }
    const r=await deliver({APNS_KEY},'0'.repeat(64),{kind:'messages',title:'رسالة الإدارة',body:'private example',id:'message'})
    assert.equal(r.invalid,true)
  } finally { globalThis.fetch=original }
})
