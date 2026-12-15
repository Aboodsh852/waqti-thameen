// Run against a fresh deployment. No community content is posted.
import {randomBytes} from 'node:crypto'
import assert from 'node:assert/strict'
const endpoint=process.argv[2] || 'http://localhost:8787/v1/'
const password=randomBytes(24).toString('hex')
async function call(action,data,token,status=200) {
  const res=await fetch(endpoint+action,{method:data?'POST':'GET',headers:{
    'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})
  },body:data?JSON.stringify(data):undefined})
  const r=await res.json()
  console.log(action,res.status,r.error||'')
  assert.equal(res.status,status)
  return r
}
await call('selection')
await call('shelf',null,null,401)
const accounts=[]
try {
  for (const identifier of ['test-'+crypto.randomUUID()+'@example.invalid','+120255501'+String(Math.floor(Math.random()*100)).padStart(2,'0')]) {
    const data={identifier,password,name:'اختبار'}
    const reg=await call('register',data)
    accounts.push(reg.token)
    await call('login',{...data,password:password+'x'},null,401)
    const login=await call('login',data)
    assert.equal(reg.id,login.id)
    const s=await call('shelf',null,login.token)
    assert.equal(s.version,0)
    await call('shelf',{version:0,data:{goal:25}},login.token)
    await call('shelf',{version:0,data:{}},login.token,409)
    assert.equal((await call('shelf',null,reg.token)).data.goal,25)
    await call('posts',null,reg.token)
    const q=await call('quiz',null,reg.token)
    assert.equal(q.correct,-1)
    await call('logout',{},login.token)
    await call('shelf',null,login.token,401)
  }
} finally {
  for (const token of accounts) await call('delete',{password},token)
}
