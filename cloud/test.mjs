import { test } from 'node:test'
import { strict as assert } from 'node:assert'
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import { timingSafeEqual, randomUUID } from 'node:crypto'
import worker, {identity} from './worker.mjs'

crypto.subtle.timingSafeEqual ??= timingSafeEqual
function setup(manager=null) {
  const db=new DatabaseSync(':memory:')
  db.exec(readFileSync(new URL('./migrations/0001_reading.sql',import.meta.url),'utf8'))
  db.exec(readFileSync(new URL('./migrations/0002_plans.sql',import.meta.url),'utf8'))
  if(manager)manager.grant=id=>db.prepare("INSERT INTO administrators VALUES (?,?)").run(id,Date.now())
  const env={PEPPER:randomUUID(), DB:{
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
    const body=data?JSON.stringify(data):undefined
    const headers={'Content-Type':'application/json','Authorization':'Bearer '+token,
      'Content-Length':String(Buffer.byteLength(body||''))}
    const r=await worker.fetch(new Request('https://example.invalid/v1/'+name,{method:body?'POST':'GET',headers,body}),env,{waitUntil:()=>{}})
    assert.equal(r.status,expected,name)
    return r.json()
  }
}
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
  const plan={title:'القارئ',author:'مؤلف',first:5,last:14,parts:3,start:today,pdf_id:'h61851406',prompt:'كيف تغيّرت فكرتك؟'}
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
