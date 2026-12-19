import { test } from 'node:test'
import { strict as assert } from 'node:assert'
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import { timingSafeEqual, randomUUID } from 'node:crypto'
import worker, {identity} from './worker.mjs'
import { sampleWard } from './question.mjs'

crypto.subtle.timingSafeEqual ??= timingSafeEqual
function setup(manager=null) {
  const db=new DatabaseSync(':memory:')
  db.exec(readFileSync(new URL('./migrations/0001_reading.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0002_plans.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0003_majlis.sql',import.meta.url),'utf8')); db.exec('PRAGMA foreign_keys=ON')
  if(manager)manager.grant=id=>db.prepare("INSERT INTO administrators VALUES (?,?)").run(id,Date.now())
  const shelf=new Map()
  const env={PEPPER:randomUUID(), AI:manager?.ai, BUCKET:{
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
  assert.equal(r.headers.get('X-Waqti-Version'), '2.3.0')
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
