import {localDay} from './club.mjs'

const topic='app.waqti.thameen'
const channels=['plans','daily','replies','thanks','messages']
let credential
const bytes=s=>new TextEncoder().encode(s)
const b64=buf=>btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/=/g,'').replace(/\+/g,'-').replace(/\//g,'_')
const encode=obj=>b64(bytes(JSON.stringify(obj)))
async function auth(env) {
  const now=Math.floor(Date.now()/1000)
  if(credential && now-credential.time<2700)return credential.jwt
  const pem=env.APNS_KEY.replace(/-----[^-]+-----|\s/g,'')
  const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(pem),x=>x.charCodeAt(0)),{name:'ECDSA',namedCurve:'P-256'},false,['sign'])
  const input=encode({alg:'ES256',kid:'NBX69PJ3P5'})+'.'+encode({iss:'YW33BB8STX',iat:now})
  const jwt=input+'.'+b64(await crypto.subtle.sign({name:'ECDSA',hash:'SHA-256'},key,bytes(input)))
  credential={jwt,time:now}
  return jwt
}

export async function deliver(env,device,n){
  if(!/^(?:[a-f0-9]{2}){32,100}$/.test(device))throw Error('device')
  const id=b64(await crypto.subtle.digest('SHA-256',bytes(n.id)))
  // Keep replies and administrative texts behind the app's login.
  const message=n.kind==='messages'?'افتح وقتي ثمين لقراءة الرسالة.':n.body
  const jwt=await auth(env).catch(()=>{throw Error('provider')})
  const response=await fetch('https://api.push.apple.com/3/device/'+device,{
    method:'POST',redirect:'manual',signal:AbortSignal.timeout(9000),
    headers:{authorization:'bearer '+jwt,'apns-topic':topic,'apns-priority':'10','apns-push-type':'alert',
      'apns-collapse-id':id,'apns-expiration':String(Math.floor(Date.now()/1000)+3600),'content-type':'application/json'},
    body:JSON.stringify({aps:{alert:{title:n.title,body:message},sound:'default','thread-id':n.kind},open:'inbox'})
  })
  if(response.status===200)return {ok:true}
  const {reason}=await response.json().catch(()=>({}))
  if(reason==='ExpiredProviderToken')credential=null
  return {ok:false,status:response.status,reason,invalid:response.status===410||['BadDeviceToken','DeviceTokenNotForTopic','Unregistered'].includes(reason)}
}

// Apply the same checks to the inbox and the queue, including blocks made after enqueue.
const visible=reader=>`
 (n.recipient IS NULL OR n.recipient=${reader})
 AND (n.members=0 OR EXISTS(SELECT 1 FROM members m WHERE m.reader=${reader} AND m.plan=n.plan AND m.joined<=n.created))
 AND (n.actor IS NULL OR (n.actor<>${reader} AND NOT EXISTS(SELECT 1 FROM blocks k WHERE
 (k.reader=n.actor AND k.blocked=${reader}) OR (k.blocked=n.actor AND k.reader=${reader}))))
 AND (n.kind<>'thanks' OR EXISTS(SELECT 1 FROM thanks t WHERE t.benefit=n.benefit AND t.reader=n.actor))
 AND (n.benefit IS NULL OR NOT EXISTS(SELECT 1 FROM benefit_reports r WHERE r.benefit=n.benefit GROUP BY r.benefit HAVING COUNT(*)>=3 OR MAX(r.reader=${reader})))
 AND (n.kind<>'daily' OR NOT EXISTS(SELECT 1 FROM wards w WHERE w.plan=n.plan AND w.part=n.part AND w.reader=${reader}))`

export async function notifications(t){
  const {sql,path,user,body,hash,reply,check,limit,clean,now,env}=t
  if(path==='GET /v1/push/inbox'){
    const {results}=await sql(`SELECT n.id,n.kind,n.title,n.body,n.plan,n.part,n.created FROM notices n JOIN readers u ON u.id=?
      WHERE n.created>=u.joined AND ${visible('u.id')} ORDER BY n.created DESC,n.id LIMIT 60`,user).all()
    return reply({items:results})
  }
  if(path==='POST /v1/admin/announce'){
    check(await sql('SELECT 1 FROM administrators WHERE reader=?',user).first(),403,'admin')
    await limit('announce:'+user,12)
    const text=clean(body.body,500),nonce=clean(body.nonce,36)
    check(/^[a-f0-9-]{36}$/i.test(nonce)&&typeof body.members==='boolean')
    let plan=null
    if(body.members){
      const day=localDay(now)
      plan=(await sql("SELECT p.id FROM plans p JOIN selections s ON s.id=p.id WHERE p.start<=? AND date(p.start,printf('+%d days',s.parts-1))>=? ORDER BY p.start DESC LIMIT 1",day,day).first())?.id
      check(plan,409,'missing')
    }
    await sql("INSERT OR IGNORE INTO notices(id,kind,title,body,plan,members,created) VALUES(?,'messages','رسالة من إدارة وقتي ثمين',?,?,?,?)",'msg:'+user+':'+nonce,text,plan,Number(body.members),now).run()
    return reply({ok:true})
  }
  const installation=clean(body.installation,36)
  check(/^[a-f0-9-]{36}$/i.test(installation))
  if(path==='POST /v1/push/device'){
    await limit('push:'+user,120)
    const {device,choices}=body
    check(Array.isArray(choices)&&choices.length<=channels.length&&choices.every(c=>channels.includes(c)))
    if(!choices.length||device===''){
      await sql('DELETE FROM push_devices WHERE installation=? AND session=?',installation,hash).run()
    }else{
      check(typeof device==='string'&&/^(?:[a-f0-9]{2}){32,100}$/.test(device))
      const prefs=','+[...new Set(choices)].sort().join(',')+','
      const old=await sql('SELECT session,device,choices FROM push_devices WHERE installation=?',installation).first()
      if(old?.session===hash&&old.device===device){
        await sql('UPDATE push_devices SET choices=?,updated=? WHERE installation=? AND session=?',prefs,now,installation,hash).run()
      }else{
        await sql('INSERT OR REPLACE INTO push_devices(device,installation,session,choices,updated) VALUES(?,?,?,?,?)',device,installation,hash,prefs,now).run()
      }
    }
    return reply({ok:true})
  }
  if(path==='POST /v1/push/test'){
    await limit('test:'+user,4)
    const d=await sql('SELECT device FROM push_devices WHERE session=? AND installation=?',hash,installation).first()
    check(d,404,'missing')
    const result=await deliver(env,d.device,{id:crypto.randomUUID(),kind:'test',title:'وقتي ثمين',body:'وصل إشعار الاختبار إلى هذا الجهاز.'}).catch(e=>{throw reply({error:e.message==='provider'?'push-signing':e.name==='TimeoutError'?'push-timeout':'push-transport'},503)})
    if(result.invalid)await sql('DELETE FROM push_devices WHERE session=? AND installation=? AND device=?',hash,installation,d.device).run()
    check(result.ok,503,result.invalid?'push-device':result.status===403?'push-auth':'push')
    return reply({ok:true})
  }
  return reply({error:'route'},404)
}

export async function drain(env,send=deliver){
  if(!env.APNS_KEY)return
  const sql=(q,...a)=>env.DB.prepare(q).bind(...a),now=Date.now()
  const {results}=await sql(`SELECT q.notice,q.device,q.attempts,d.session,n.kind,n.title,n.body,n.id,
    (s.expires>? AND instr(d.choices,','||n.kind||',')>0 AND ${visible('s.reader')}) eligible
    FROM push_queue q JOIN notices n ON n.id=q.notice JOIN push_devices d ON d.device=q.device JOIN sessions s ON s.digest=d.session
    WHERE q.due<=? ORDER BY q.due LIMIT 12`,now,now).all()
  for(let i=0;i<results.length;i+=4)await Promise.all(results.slice(i,i+4).map(async n=>{
    const claim=await sql('UPDATE push_queue SET due=?,attempts=attempts+1 WHERE notice=? AND device=? AND due<=? AND attempts=?',now+60000*2**n.attempts,n.notice,n.device,now,n.attempts).run()
    if(!claim.meta.changes)return
    const r=n.eligible?await send(env,n.device,n).catch(()=>({ok:false})):{ok:true}
    if(r.invalid)await sql('DELETE FROM push_devices WHERE device=? AND session=? AND updated<=?',n.device,n.session,now).run()
    if(r.ok||r.invalid||n.attempts>=5)await sql('DELETE FROM push_queue WHERE notice=? AND device=?',n.notice,n.device).run()
  }))
}

export async function tick(env,now=Date.now()){
  const sql=(q,...a)=>env.DB.prepare(q).bind(...a)
  const day=localDay(now),hour=new Date(now+10800000).getUTCHours()
  if(hour===9){
    await sql(`INSERT OR IGNORE INTO notices(id,kind,title,body,plan,part,members,created)
    SELECT 'daily:'||p.id||':'||?,'daily','وِرد المجلس اليوم',s.title||' · الوِرد '||(1+CAST(julianday(?)-julianday(p.start) AS INTEGER)),
    p.id,CAST(julianday(?)-julianday(p.start) AS INTEGER),1,? FROM plans p JOIN selections s ON s.id=p.id
    WHERE p.start<=? AND julianday(?)-julianday(p.start)<s.parts`,day,day,day,now,day,day).run()
  }
  if(hour===3&&new Date(now).getUTCMinutes()<5){
    await sql('DELETE FROM notices WHERE created<?',now-30*86400000).run()
    await sql('DELETE FROM push_devices WHERE session IN (SELECT digest FROM sessions WHERE expires<=?)',now).run()
  }
  await drain(env)
}
