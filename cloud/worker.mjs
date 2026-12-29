import {notifications,drain,tick} from './push.mjs'
import {management,localDay,selected,summary} from './club.mjs'
import {majlis,upload} from './majlis.mjs'
import {safety,mayWrite,decent,apart,ENOUGH} from './safety.mjs'
import {page} from './pages.mjs'
import {RAKWA} from './rakwa.mjs'
const enc = new TextEncoder()
const bytes = x => enc.encode(x)
const hex = buf => Array.from(new Uint8Array(buf), b => b.toString(16).padStart(2,'0')).join('')
const random = () => hex(crypto.getRandomValues(new Uint8Array(32)))
const digest = async value => hex(await crypto.subtle.digest('SHA-256',bytes(value)))
async function protect(secret, value) {
  const key = await crypto.subtle.importKey('raw',bytes(secret),{name:'HMAC',hash:'SHA-256'},false,['sign'])
  return hex(await crypto.subtle.sign('HMAC',key,bytes(value)))
}
async function passwordHash(secret, password, salt) {
  const key = await crypto.subtle.importKey('raw',bytes(password),'PBKDF2',false,['deriveBits'])
  const bits = await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:bytes(salt),iterations:100000},key,256)
  return protect(secret,'password:'+hex(bits))
}
const reply = (data,status=200) => Response.json(data,{status,headers:{
  'X-Waqti-Version':'2.8.0',
  'Cache-Control':'no-store', 'X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'"
}})
function check(ok,status=400,error='invalid') { if (!ok) throw reply({error},status) }
function clean(v,max,min=1) {
  check(typeof v==='string' && v.trim().length>=min && v.length<=max && !/[\u0000-\u0008\u202a-\u202e\u2066-\u2069]/.test(v))
  return v.trim()
}
export function identity(s) {
  const value=clean(s,254).toLowerCase().replace(/[٠-٩]/g,c=>String(c.charCodeAt(0)-1632))
  if (/^[^\s@]{1,64}@[^\s@.]+(\.[^\s@.]+)+$/.test(value)) return value
  const phone=value.replace(/[- ()]/g,'')
  check(/^\+[1-9]\d{7,14}$/.test(phone),400,'identifier')
  return phone
}
const rounds = [
  ['في أي كتاب يروي بيدبا حكاياته للملك دبشليم؟',['كليلة ودمنة','العقد الفريد','البخلاء'],0],
  ['مَن كتب «حي بن يقظان»؟',['ابن المقفع','ابن طفيل','الجاحظ'],1],
  ['أيّ كتاب من تأليف الجاحظ؟',['المقدمة','رسالة الغفران','البخلاء'],2],
  ['مَن صاحب «رسالة الغفران»؟',['أبو العلاء المعري','أبو تمام','ابن حزم'],0],
  ['ما جمع كلمة فهرس؟',['فهرسات فقط','فهارس','فراس'],1],
  ['ما الاسم الذي اشتهر به صاحب المقدّمة في علم العمران؟',['ابن خلدون','ابن بطوطة','ابن سينا'],0],
  ['أيّ الأسماء لقب لأحمد شوقي؟',['شاعر النيل','شاعر القطرين','أمير الشعراء'],2],
  ['أيّ الكتب يتناول طبائع الحيوان عند الجاحظ؟',['الحيوان','الأغاني','الفهرست'],0],
  ['إلى أي لغة نقل ابن المقفع «كليلة ودمنة»؟',['الفارسية','العربية','اليونانية'],1],
  ['من صاحب كتاب «طوق الحمامة»؟',['ابن رشد','ابن تيمية','ابن حزم'],2],
  ['ما الفن الذي اشتهر به ابن بطوطة؟',['المقامات','أدب الرحلات','الموشحات'],1],
  ['أيّ هذه الأعمال معجم؟',['لسان العرب','الأيام','حي بن يقظان'],0]
]
async function dispatch(request, env, ctx) {
  const {DB,PEPPER}=env
  const url = new URL(request.url), path=request.method+' '+url.pathname
  const sql=(query,...args)=>DB.prepare(query).bind(...args)
  const now=Date.now()
  if(/^(GET|HEAD)$/.test(request.method)&&!url.pathname.startsWith('/v1/')) return page(url.pathname)
  if(path==='GET /v1/selection') return reply(await selected(sql,localDay(now)))
  if(path==='GET /v1/rakwa') return reply(RAKWA)
  check(PEPPER,503,'offline')
  const post=request.method==='POST'
  check(post || request.method==='GET',405)
  let body={}
  const raw=path==='POST /v1/admin/file'
  if(post && !raw) {
    check(request.headers.get('content-type')?.startsWith('application/json'),415)
    const size=Number(request.headers.get('content-length')??-1)
    check(size>0 && size<=(path==='POST /v1/shelf'?1000000:path==='POST /v1/admin/majlis/compose'?2800000:4096),413,'size')
    try { body=await request.json() } catch { check(false) }
    check(body && typeof body==='object' && !Array.isArray(body))
  }
  async function limit(key,max) {
    const time=Math.floor(now/600000)
    const bucket=await protect(PEPPER,'limit:'+time+':'+key)
    const result=await sql('INSERT INTO quotas VALUES(?,1,?) ON CONFLICT(bucket) DO UPDATE SET tally=tally+1 RETURNING tally',bucket,(time+1)*600000).first()
    check(result.tally<=max,429,'limit')
  }
  if (Math.random()<.03) ctx.waitUntil(DB.batch([sql('DELETE FROM quotas WHERE expires<?',now),sql('DELETE FROM sessions WHERE expires<?',now)]))
  if (path==='POST /v1/register'||path==='POST /v1/login') {
    const register=path.endsWith('register')
    const ip=request.headers.get('CF-Connecting-IP')||'local'
    await limit('auth:'+ip,24)
    const identifier=await protect(PEPPER,'identity:'+identity(body.identifier))
    await limit('id:'+identifier,10)
    clean(body.password,128,12)
    const reader=register?null:await sql('SELECT * FROM readers WHERE identifier=?',identifier).first()
    const salt=reader?.salt||random(), verifier=await passwordHash(PEPPER,body.password,salt)
    const id=reader?.id||crypto.randomUUID(), handle=register?clean(body.name,32,2):reader?.handle
    if(register) check(decent(handle),422,'words')
    if (register) {
      await limit('new:'+ip,6)
      const saved=await sql('INSERT OR IGNORE INTO readers VALUES(?,?,?,?,?,?)',id,handle,identifier,salt,verifier,now).run()
      check(saved.meta.changes===1,409,'unavailable')
    } else check(reader && crypto.subtle.timingSafeEqual(bytes(reader.verifier),bytes(verifier)),401,'credentials')
    const token=random()
    await sql('INSERT INTO sessions VALUES(?,?,?)',await digest(token),id,now+30*86400000).run()
    return reply({id,name:handle,token})
  }
  const token=request.headers.get('Authorization')??''
  check(/^Bearer [a-f0-9]{64}$/.test(token),401,'session')
  const hash=await digest(token.slice(7))
  const row=await sql('SELECT reader FROM sessions WHERE digest=? AND expires>?',hash,now).first()
  check(row,401,'session')
  const user=row.reader
  const tools={path,url,request,sql,DB,BUCKET:env.BUCKET,user,now,body,limit,reply,check,clean,env}
  if(url.pathname.startsWith('/v1/push/')||path==='POST /v1/admin/announce')return notifications({...tools,hash})
  if(raw) return upload(tools)
  if(/^\/v1\/majlis(\/|$)/.test(url.pathname)) return majlis(tools)
  if(url.pathname==='/v1/role'||url.pathname.startsWith('/v1/admin'))
    return management(tools)
  const answer=await safety(tools); if(answer) return answer
  if(path==='POST /v1/logout') { await sql('DELETE FROM sessions WHERE digest=?',hash).run(); return reply({ok:true}) }
  if(path==='POST /v1/delete') {
    check(!await sql('SELECT 1 FROM administrators WHERE reader=?',user).first(),403,'owner')
    const account=await sql('SELECT salt, verifier FROM readers WHERE id=?',user).first()
    clean(body.password,128,12)
    await limit('delete:'+user,6)
    check(crypto.subtle.timingSafeEqual(bytes(account.verifier),bytes(await passwordHash(PEPPER,body.password,account.salt))),403,'credentials')
    await sql('DELETE FROM readers WHERE id=?',user).run()
    return reply({ok:true})
  }
  if(path==='GET /v1/shelf') {
    const state=await sql('SELECT version,payload FROM shelves WHERE reader=?',user).first()
    return reply({version:state?.version||0,data:JSON.parse(state?.payload||'{}')})
  }
  if(path==='POST /v1/shelf') {
    check(body.data && typeof body.data==='object' && Number.isSafeInteger(body.version) && body.version>=0)
    await limit('save:'+user,180)
    const payload=JSON.stringify(body.data)
    const update = body.version===0?
      sql('INSERT OR IGNORE INTO shelves VALUES (?,1,?)',user,payload):
      sql('UPDATE shelves SET payload=?, version=version+1 WHERE reader=? AND version=?',payload,user,body.version)
    const [out] = await DB.batch([update,
      sql('INSERT OR REPLACE INTO usage_summary(reader,activity,minutes,completed,read_count) SELECT ?,?,?,?,? WHERE changes()=1',user,...summary(body.data))
    ])
    check(out.meta.changes===1,409,'conflict')
    return reply({version:body.version+1})
  }
  if(path==='GET /v1/posts') {
    const book=url.searchParams.get('book')||''
    const posts=await sql('SELECT p.id, p.reader=? AS mine, r.handle AS name, book,title,stars,body,created FROM posts p JOIN readers r ON p.reader=r.id WHERE (?="" OR book=?) AND NOT EXISTS(SELECT 1 FROM reports WHERE post=p.id AND reader=?) AND (p.reader=? OR (SELECT COUNT(*) FROM reports WHERE post=p.id)<'.replace('=""',"=''")+ENOUGH+') AND '+apart('p.reader')+' ORDER BY created DESC LIMIT 50',user,book,book,user,user,user,user).all()
    return reply({items:posts.results})
  }
  if(path==='POST /v1/posts') {
    await limit('posts:'+user,12)
    const {book,title,stars,body:text}=body
    check(Number.isInteger(stars)&&stars>=0&&stars<=5)
    await mayWrite(tools,clean(text,600,3))
    await sql('INSERT INTO posts VALUES(?,?,?,?,?,?,?)',crypto.randomUUID(),user,clean(book,120),clean(title,160),stars,clean(text,600,3),now).run()
    return reply({ok:true})
  }
  if(path==='POST /v1/remove') {
    await sql('DELETE FROM posts WHERE id=? AND reader=?',clean(body.id,40),user).run()
    return reply({ok:true})
  }
  if(path==='POST /v1/report') {
    await limit('reports:'+user,30)
    await sql('INSERT OR IGNORE INTO reports SELECT ?,id FROM posts WHERE id=?',user,clean(body.id,40)).run()
    return reply({ok:true})
  }
  if(path==='GET /v1/quiz'||path==='POST /v1/quiz') {
    const date=new Date(now+10800000), day=date.toISOString().slice(0,10)
    const [question,options,correct]=rounds[Math.floor(date.getTime()/86400000)%rounds.length]
    if(post) {
      check(body.day===day && [0,1,2].includes(body.answer))
      await sql('INSERT OR IGNORE INTO scores VALUES(?,?,?)',user,day,body.answer===correct?10:0).run()
    }
    const own=await sql('SELECT score FROM scores WHERE reader=? AND day=?',user,day).first()
    const board=await sql("SELECT handle AS name,SUM(score) AS points FROM scores JOIN readers ON readers.id=scores.reader WHERE day>=date(?,'-6 days') GROUP BY reader HAVING SUM(score)>0 ORDER BY points DESC,handle LIMIT 12",day).all()
    return reply({day,question,options,score:own?.score??-1,correct:own?correct:-1,board:board.results})
  }
  return reply({error:'route'},404)
}
export default {
 async scheduled(event,env,ctx){ctx.waitUntil(tick(env,event.scheduledTime))},
 async fetch(request,env,ctx) {
  try {
    const response=await dispatch(request,env,ctx)
    if(response.ok&&request.method==='POST'&&/[/](plan|cancel|announce|benefit|thank)$/.test(new URL(request.url).pathname))
      ctx.waitUntil(drain(env))
    return response
  }
  catch(e) { return e instanceof Response?e:reply({error:'internal'},500) }
}}
