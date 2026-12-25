import {isFile,manage} from './majlis.mjs'
import {mute} from './safety.mjs'
const isInt = (x,min,max) => Number.isInteger(x) && x>=min && x<=max
export const localDay = now => new Date(now+10800000).toISOString().slice(0,10)
const format = d => d.toISOString().slice(0,10)
const plus = (date, days) => format(new Date(Date.parse(date)+days*86400000))
const libraryId = /^sh-\d{1,7}$/
const query = 'SELECT s.*,p.start,p.first_page,p.last_page,p.pdf_id,p.prompt FROM selections s LEFT JOIN plans p ON s.id=p.id '

export function splitPlan(plan) {
  if(!plan?.start) return plan
  const pages = plan.last_page - plan.first_page + 1
  const days = Array.from({length:plan.parts},(_,index) => ({
    day:plus(plan.start,index),
    from:plan.first_page+Math.floor(index*pages/plan.parts),
    to:plan.first_page+Math.floor((index+1)*pages/plan.parts)-1
  }))
  return {...plan,days}
}

export function summary(data) {
  let minutes=0, completed=0, read=0, latest=null
  for(const [key,value] of Object.entries(data)) {
    if(/^min-\d{4}-\d\d-\d\d$/.test(key)&&isInt(value,1,1440)){
      minutes+=value
      if(!latest || latest<key.slice(4)) latest=key.slice(4)
    }
    if(key.startsWith('done-')&&value===true)completed++
    if(key.startsWith('total-')&&isInt(value,1,200000))read++
  }
  return [latest,minutes,completed,read]
}

export async function selected(sql, today) {
  const current=await sql(query+"WHERE p.start<=? OR p.start IS NULL ORDER BY COALESCE(p.start,s.period||'-01') DESC LIMIT 1",today).first()
  const next=await sql(query+'WHERE p.start>? ORDER BY p.start LIMIT 1',today).first()
  return {...splitPlan(current),next:splitPlan(next)??null}
}

// What «اسأل الكتب» did this week, in counts. Its questions are kept with no name, and none is shown here but those that readers reported.
// The service keeps its counts for seven days. A thousand neurons cost 1.1 cents, after ten thousand free ones each day.
const FREE=10000, HOUSE=40000
export async function questions(env,today) {
  if(!env.ASKS) return null
  const q=(text,...a)=>env.ASKS.prepare(text).bind(...a).all().then(r=>r.results)
  try {
    const [days,kinds,power,flagged]=await Promise.all([
      q("SELECT day,SUM(n) AS count,COUNT(*) AS readers FROM uses WHERE who LIKE 'd:%' AND day BETWEEN date(?1,'-6 days') AND ?1 GROUP BY day ORDER BY day",today),
      q("SELECT substr(who,5) AS kind,SUM(n) AS n FROM uses WHERE who LIKE 'log:%' AND who NOT LIKE 'log:sec%' AND day>=date(?1,'-6 days') GROUP BY who",today),
      q("SELECT day,n FROM uses WHERE who='neurons' AND day>=date(?1,'-6 days') ORDER BY day DESC",today),
      q("SELECT id,MAX(q) AS q,MAX(lead) AS lead,GROUP_CONCAT(DISTINCT reason) AS reasons,COUNT(*) AS flags FROM flags GROUP BY id HAVING SUM(who='owner')=0 ORDER BY MAX(made) DESC LIMIT ?1",20)
    ])
    const tally={sure:0,books:0,none:0,failed:0}
    for(const {kind,n} of kinds) tally[kind==='sure'||kind.startsWith('tool ')?'sure':['near','books','open','stopped','ok'].includes(kind)?'books':['none','outside','absent'].includes(kind)?'none':'failed']+=n
    const now=new Date().toISOString().slice(0,10), spent=power.find(p=>p.day===now)?.n||0
    return {days,...tally,spent:Math.min(100,Math.round(spent/HOUSE*100)),cents:Math.round(power.reduce((sum,p)=>sum+Math.max(0,p.n-FREE),0)*.0011),flagged}
  } catch { return null }
}

export async function management(tools) {
  const {path,sql,DB,BUCKET,user,now,body,limit,reply,check,clean,env}=tools
  const today=localDay(now)
  const privileged=!!await sql("SELECT 1 FROM administrators WHERE reader=?",user).first()
  if(path==='GET /v1/role')return reply({admin:privileged})
  check(privileged,403,'admin')
  if(/ \/v1\/admin\/majlis(\/|$)/.test(path)) return manage(tools)
  if(path==='GET /v1/admin'){
    const metrics=await sql("SELECT (SELECT COUNT(*) FROM readers) AS members,(SELECT COUNT(*) FROM posts) AS posts,(SELECT COUNT(*) FROM reports) AS reports,(SELECT COUNT(*) FROM scores WHERE day=?) AS answers,COALESCE(SUM(minutes),0) AS minutes,COALESCE(SUM(completed),0) AS completed,COALESCE(SUM(read_count),0) AS books,COUNT(CASE WHEN activity BETWEEN date(?,'-6 days') AND ? THEN 1 END) AS active,COUNT(CASE WHEN activity=? THEN 1 END) AS today,(SELECT COUNT(*) FROM readers WHERE joined>?) AS fresh FROM usage_summary",today,today,today,today,now-7*86400000).first()
    const plans=await sql(query+'WHERE p.start IS NOT NULL ORDER BY p.start DESC LIMIT 12').all()
    const flagged=await sql("SELECT p.id,p.title,p.body,COUNT(*) AS flags FROM reports r JOIN posts p ON p.id=r.post GROUP BY p.id ORDER BY flags DESC LIMIT 20").all()
    const quiz=await sql("SELECT day,COUNT(*) AS count FROM scores WHERE day BETWEEN date(?,'-6 days') AND ? GROUP BY day ORDER BY day",today,today).all()
    return reply({metrics,plans:plans.results,flags:flagged.results,quiz:quiz.results,today,asks:await questions(env,today)})
  }
  if(path==='POST /v1/admin/moderate'){
    await limit('moderation:'+user,45)
    const id=clean(body.id,40)
    check(['keep','remove','mute'].includes(body.action))
    if(body.action==='mute') { const p=await sql('SELECT reader FROM posts WHERE id=?',id).first(); check(p,404,'missing'); check(await mute(tools,p.reader),403,'owner'); await sql('DELETE FROM posts WHERE id=?',id).run() }
    else if(body.action==='remove')await sql('DELETE FROM posts WHERE id=? AND EXISTS(SELECT 1 FROM reports WHERE post=?)',id,id).run()
    else await sql('DELETE FROM reports WHERE post=?',id).run()
    return reply({ok:true})
  }
  if(path==='POST /v1/admin/answer'){
    await limit('moderation:'+user,45)
    const id=clean(body.id,80)
    check(['keep','remove'].includes(body.action)&&env.ASKS)
    const q=text=>env.ASKS.prepare(text).bind(id)
    if(body.action==='remove') await env.ASKS.batch([q('DELETE FROM answers WHERE id=?1'),q('DELETE FROM flags WHERE id=?1'),q("INSERT INTO flags(id,who,made,reason,q,lead) VALUES(?1,'owner',unixepoch(),'other','','')")])
    else await q('DELETE FROM flags WHERE id=?1').run()
    return reply({ok:true})
  }
  if(path==='POST /v1/admin/plan'){
    await limit('publish:'+user,12)
    const {start,first,last,parts}=body
    check(typeof start==='string'&&/^\d{4}-\d\d-\d\d$/.test(start)&&Number.isFinite(Date.parse(start))&&plus(start,0)===start&&start>=today&&start<=plus(today,730),400,'date')
    check(isInt(first,1,100000)&&isInt(last,first,100000)&&isInt(parts,1,Math.min(60,last-first+1)),400,'pages')
    const title=clean(body.title,145),author=clean(body.author,110),prompt=clean(body.prompt??'',300,0)
    const pdf=clean(body.pdf_id??'',80,0)
    check(!pdf || libraryId.test(pdf) || isFile(pdf) && await sql('SELECT 1 FROM files WHERE id=?',pdf).first())
    const id='club-'+crypto.randomUUID(),period=start.slice(0,7)
    const end=plus(start,parts-1)
    const source=libraryId.test(pdf)?'https://shamela.ws/book/'+pdf.slice(3):'https://t.me/Waqti_th'
    // Both writes are transactional. Reject a second plan that overlaps an announced reading.
    try {
      await DB.batch([
        sql('INSERT INTO selections(id,title,author,period,parts,source) SELECT ?,?,?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM plans p JOIN selections s ON s.id=p.id WHERE p.start<=? AND date(p.start,printf("+%d days",s.parts-1))>=?)'.replace('"+%d days"', "'+%d days'"),id,title,author,period,parts,source,end,start),
        sql('INSERT INTO plans(id,start,first_page,last_page,pdf_id,prompt,created_by,created) VALUES(?,?,?,?,?,?,?,?)',id,start,first,last,pdf,prompt,user,now)
      ])
    } catch(e) {
      if(/constraint/i.test(String(e)))check(false,409,'overlap')
      throw e
    }
    return reply(splitPlan(await sql(query+'WHERE p.id=?',id).first()),201)
  }
  if(path==='POST /v1/admin/cancel'){
    const id=clean(body.id,50)
    const gone=await sql('SELECT pdf_id FROM plans WHERE id=? AND start>?',id,today).first()
    const [deleted]=await DB.batch([
      sql('DELETE FROM plans WHERE id=? AND start>?',id,today),
      sql('DELETE FROM selections WHERE id=? AND changes()=1 AND NOT EXISTS(SELECT 1 FROM plans WHERE id=?)',id,id)
    ])
    check(deleted.meta.changes===1,409,'started')
    if(isFile(gone?.pdf_id||'')) { await BUCKET.delete('books/'+gone.pdf_id); await sql('DELETE FROM files WHERE id=?',gone.pdf_id).run() }
    return reply({ok:true})
  }
  return reply({error:'route'},404)
}
