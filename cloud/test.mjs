import { test } from 'node:test'
import { strict as assert } from 'node:assert'
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import { timingSafeEqual, randomUUID } from 'node:crypto'
import worker, {identity} from './worker.mjs'

crypto.subtle.timingSafeEqual ??= timingSafeEqual
function setup() {
  const db=new DatabaseSync(':memory:')
  db.exec(readFileSync(new URL('./migrations/0001_reading.sql',import.meta.url),'utf8'))
  const env={PEPPER:randomUUID(), DB:{
    prepare(query) {
      const stmt=db.prepare(query)
      return {bind:(...args)=>({
        first:()=>stmt.get(...args),run:()=>({meta:stmt.run(...args)}),all:()=>({results:stmt.all(...args)})
      })}
    },batch:async list=>list.map(s=>s.run())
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
