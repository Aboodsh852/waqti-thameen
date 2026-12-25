// مجلس القراءة. Every point is a row with its reason, so nothing can be earned twice and everything can be explained.
import {splitPlan,localDay} from './club.mjs'
import {compose} from './question.mjs'
import {mayWrite,mute,apart,ENOUGH} from './safety.mjs'
export const WORTH={ward:10,onday:5,right:10,tried:2,benefit:5,thanks:1,whole:50}
const query='SELECT s.*,p.start,p.first_page,p.last_page,p.pdf_id,p.prompt FROM selections s JOIN plans p ON s.id=p.id '
const FILE=/^(pdf|txt)-[0-9a-f-]{36}$/
export const isFile=id=>FILE.test(id)
const MAX=40*1024*1024

export async function find(sql,id,today) {
  if(id) return splitPlan(await sql(query+'WHERE p.id=?',id).first())
  return splitPlan(await sql(query+'WHERE p.start<=? ORDER BY p.start DESC LIMIT 1',today).first()
    ||await sql(query+'WHERE p.start>? ORDER BY p.start LIMIT 1',today).first())
}

// the sentence that proves the answer is told only to those who have answered
const hide=(q,choice)=>!q?null:choice==null?{question:q.question,options:q.options}:{...q,choice}

export async function majlis(tools) {
  const {path,url,sql,DB,BUCKET,user,now,body,limit,reply,check,clean,env}=tools
  const today=localDay(now), route=path.replace('/v1/majlis','').trim()
  const give=(plan,reason,value,who=user)=>sql('INSERT OR IGNORE INTO points SELECT ?,?,?,? WHERE EXISTS(SELECT 1 FROM members WHERE plan=? AND reader=?)',plan,who,reason,value,plan,who)
  const plan=async id=>{ const p=await find(sql,clean(id??'',50),today); check(p,404,'missing'); return p }
  const member=async p=>check(await sql('SELECT 1 FROM members WHERE plan=? AND reader=?',p.id,user).first(),403,'join')
  const part=(p,n)=>{ check(Number.isInteger(n)&&n>=0&&n<p.parts); return n }

  if(route==='GET') {
    const p=await find(sql,url.searchParams.get('id')?.slice(0,50)||'',today)
    if(!p) return reply({none:true})
    const [mine,mates,total,board,upcoming]=await Promise.all([
      sql('SELECT m.joined,(SELECT COALESCE(SUM(value),0) FROM points WHERE plan=m.plan AND reader=m.reader) AS points FROM members m WHERE plan=? AND reader=?',p.id,user).first(),
      sql('SELECT COUNT(*) AS n FROM members WHERE plan=?',p.id).first(),
      sql('SELECT part,COUNT(*) AS n FROM wards WHERE plan=? GROUP BY part',p.id).all(),
      sql('SELECT r.handle AS name,m.reader=? AS me,COALESCE(SUM(t.value),0) AS points,(SELECT COUNT(*) FROM wards w WHERE w.plan=m.plan AND w.reader=m.reader) AS wards FROM members m JOIN readers r ON r.id=m.reader LEFT JOIN points t ON t.plan=m.plan AND t.reader=m.reader WHERE m.plan=? GROUP BY m.reader ORDER BY points DESC,m.joined LIMIT 20',user,p.id).all(),
      sql(query+'WHERE p.start>? AND p.id<>? ORDER BY p.start LIMIT 1',today,p.id).first()
    ])
    const done=mine?(await sql('SELECT w.part,w.choice,(SELECT COUNT(*) FROM benefits b WHERE b.plan=w.plan AND b.part=w.part AND b.reader=w.reader AND b.parent IS NULL) AS wrote FROM wards w WHERE plan=? AND reader=? ORDER BY part',p.id,user).all()).results:[]
    const rank=mine?(await sql('SELECT COUNT(*)+1 AS n FROM (SELECT SUM(value) AS s FROM points WHERE plan=? GROUP BY reader) WHERE s>?',p.id,mine.points).first()).n:0
    return reply({...p,today,joined:!!mine,points:mine?.points||0,rank,members:mates.n,wards:total.results,board:board.results,done,worth:WORTH,next:splitPlan(upcoming)??null})
  }
  if(route==='POST /join') {
    await limit('join:'+user,20)
    const p=await plan(body.id)
    await sql('INSERT OR IGNORE INTO members VALUES(?,?,?)',p.id,user,now).run()
    return reply({ok:true})
  }
  if(route==='POST /leave') {
    const p=await plan(body.id)
    await DB.batch([sql('DELETE FROM benefits WHERE plan=? AND reader=?',p.id,user),sql('DELETE FROM members WHERE plan=? AND reader=?',p.id,user)])
    return reply({ok:true})
  }
  if(route==='POST /done') {
    await limit('done:'+user,60)
    const p=await plan(body.id); await member(p)
    const n=part(p,body.part), day=p.days[n].day
    check(day<=today,409,'early')
    const before=await sql('SELECT COUNT(*) AS n FROM wards WHERE plan=? AND reader=? AND part<?',p.id,user,n).first()
    check(before.n===n,409,'order')
    const last=n===p.parts-1
    const [made]=await DB.batch([
      sql('INSERT OR IGNORE INTO wards(plan,reader,part,done) VALUES(?,?,?,?)',p.id,user,n,now),
      give(p.id,'ward:'+n,WORTH.ward),
      ...(day===today?[give(p.id,'day:'+n,WORTH.onday)]:[]),
      ...(last?[give(p.id,'whole',WORTH.whole)]:[])
    ])
    return reply({ok:true,gained:made.meta.changes===1?WORTH.ward+(day===today?WORTH.onday:0)+(last?WORTH.whole:0):0})
  }
  if(route==='GET /ward') {
    const p=await plan(url.searchParams.get('id')); await member(p)
    const n=part(p,Number(url.searchParams.get('part')??-1))
    const mine=await sql('SELECT choice FROM wards WHERE plan=? AND reader=? AND part=?',p.id,user,n).first()
    // what others drew from these pages opens to those who have read them
    if(!mine) return reply({locked:true,count:(await sql('SELECT COUNT(*) AS n FROM benefits WHERE plan=? AND part=? AND parent IS NULL',p.id,n).first()).n})
    const q=await sql('SELECT body FROM questions WHERE plan=? AND part=?',p.id,n).first()
    const rows=(await sql(`SELECT b.id,b.parent,b.body,b.created,r.handle AS name,b.reader=? AS mine,
      (SELECT COUNT(*) FROM thanks t WHERE t.benefit=b.id) AS thanks,EXISTS(SELECT 1 FROM thanks t WHERE t.benefit=b.id AND t.reader=?) AS thanked
      FROM benefits b JOIN readers r ON r.id=b.reader WHERE b.plan=? AND b.part=? AND NOT EXISTS(SELECT 1 FROM benefit_reports x WHERE x.benefit=b.id AND x.reader=?)
      AND (b.reader=? OR (SELECT COUNT(*) FROM benefit_reports x WHERE x.benefit=b.id)<${ENOUGH}) AND ${apart('b.reader')}
      ORDER BY b.created DESC LIMIT 400`,user,user,p.id,n,user,user,user,user).all()).results
    const items=rows.filter(r=>!r.parent).map(r=>({...r,replies:rows.filter(x=>x.parent===r.id).reverse()})).sort((a,b)=>b.thanks-a.thanks||b.created-a.created)
    return reply({question:hide(q&&JSON.parse(q.body),mine.choice),pending:!q&&legible(p),items})
  }
  // the first reader to finish a ward whose question was not prepared asks for it, and it serves everyone after
  if(route==='POST /ask') {
    const p=await plan(body.id); await member(p)
    const n=part(p,body.part), mine=await sql('SELECT choice FROM wards WHERE plan=? AND reader=? AND part=?',p.id,user,n).first()
    check(mine,409,'order')
    let q=await sql('SELECT body FROM questions WHERE plan=? AND part=?',p.id,n).first()
    if(!q&&legible(p)) q=await prepare({sql,p,n,env,now,limit}).catch(()=>null)
    return reply({question:hide(q&&JSON.parse(q.body),mine.choice)})
  }
  if(route==='POST /answer') {
    const p=await plan(body.id); await member(p)
    const n=part(p,body.part), row=await sql('SELECT body FROM questions WHERE plan=? AND part=?',p.id,n).first()
    check(row,404,'missing')
    const q=JSON.parse(row.body)
    check(Number.isInteger(body.choice)&&body.choice>=0&&body.choice<q.options.length)
    const saved=await sql('UPDATE wards SET choice=? WHERE plan=? AND reader=? AND part=? AND choice IS NULL',body.choice,p.id,user,n).run()
    const mine=await sql('SELECT choice FROM wards WHERE plan=? AND reader=? AND part=?',p.id,user,n).first()
    check(mine,409,'order')
    const gained=mine.choice===q.correct?WORTH.right:WORTH.tried
    await give(p.id,'question:'+n,gained).run()
    return reply({question:hide(q,mine.choice),gained:saved.meta.changes===1?gained:0})
  }
  if(route==='POST /benefit') {
    await limit('benefit:'+user,20)
    const p=await plan(body.id); await member(p)
    const n=part(p,body.part), text=clean(body.body,700,3)
    await mayWrite(tools,text)
    check(await sql('SELECT 1 FROM wards WHERE plan=? AND reader=? AND part=?',p.id,user,n).first(),409,'order')
    const parent=body.parent?clean(body.parent,40):null
    if(parent) check(await sql('SELECT 1 FROM benefits WHERE id=? AND plan=? AND part=? AND parent IS NULL',parent,p.id,n).first(),404,'missing')
    const first=!parent&&!await sql('SELECT 1 FROM points WHERE plan=? AND reader=? AND reason=?',p.id,user,'benefit:'+n).first()
    await DB.batch([
      sql('INSERT INTO benefits VALUES(?,?,?,?,?,?,?)',crypto.randomUUID(),p.id,n,user,parent,text,now),
      ...(first?[give(p.id,'benefit:'+n,WORTH.benefit)]:[])
    ])
    return reply({ok:true,gained:first?WORTH.benefit:0})
  }
  if(route==='POST /thank') {
    await limit('thank:'+user,120)
    const b=await sql('SELECT id,plan,reader FROM benefits WHERE id=?',clean(body.benefit,40)).first()
    check(b,404,'missing'); check(b.reader!==user); await member({id:b.plan})
    const reason='thanks:'+b.id+':'+user
    if(body.on) await DB.batch([sql('INSERT OR IGNORE INTO thanks VALUES(?,?)',b.id,user),give(b.plan,reason,WORTH.thanks,b.reader)])
    else await DB.batch([sql('DELETE FROM thanks WHERE benefit=? AND reader=?',b.id,user),sql('DELETE FROM points WHERE plan=? AND reader=? AND reason=?',b.plan,b.reader,reason)])
    return reply({ok:true})
  }
  if(route==='POST /remove') {
    const b=await sql('SELECT * FROM benefits WHERE id=? AND reader=?',clean(body.benefit,40),user).first()
    check(b,404,'missing')
    await erase(sql,DB,b)
    return reply({ok:true})
  }
  if(route==='POST /report') {
    await limit('reports:'+user,30)
    await sql('INSERT OR IGNORE INTO benefit_reports SELECT id,? FROM benefits WHERE id=?',user,clean(body.benefit,40)).run()
    return reply({ok:true})
  }
  if(route==='GET /file') {
    const p=await plan(url.searchParams.get('id')); await member(p)
    check(isFile(p.pdf_id),404,'missing')
    const o=await BUCKET.get('books/'+p.pdf_id); check(o,404,'missing')
    return new Response(o.body,{headers:{'Content-Type':'application/octet-stream','Content-Length':String(o.size),'Cache-Control':'private, no-store','X-Content-Type-Options':'nosniff'}})
  }
  return reply({error:'route'},404)
}

const legible=p=>!!p.pdf_id&&!p.pdf_id.startsWith('pdf-')
async function erase(sql,DB,b) {
  await DB.batch([
    sql('DELETE FROM points WHERE plan=? AND reader=? AND reason LIKE ?',b.plan,b.reader,'thanks:'+b.id+':%'),
    sql('DELETE FROM benefits WHERE id=?',b.id),
    sql('DELETE FROM points WHERE plan=? AND reader=? AND reason=? AND NOT EXISTS(SELECT 1 FROM benefits WHERE plan=? AND reader=? AND part=? AND parent IS NULL)',b.plan,b.reader,'benefit:'+b.part,b.plan,b.reader,b.part)
  ])
}

// a question that someone has already answered is never changed under them
async function prepare({sql,p,n,env,now,limit,images}) {
  await limit('compose:'+p.id+':'+n,4)
  const q=await compose(env,p,p.days[n],images)
  if(!q) return null
  await sql('INSERT INTO questions VALUES(?,?,?,?) ON CONFLICT(plan,part) DO UPDATE SET body=excluded.body,created=excluded.created WHERE NOT EXISTS(SELECT 1 FROM wards WHERE plan=excluded.plan AND part=excluded.part AND choice IS NOT NULL)',p.id,n,JSON.stringify(q),now).run()
  return sql('SELECT body FROM questions WHERE plan=? AND part=?',p.id,n).first()
}

// the raw body of a book, before the JSON road begins
export async function upload({request,url,sql,BUCKET,user,now,limit,reply,check}) {
  check(await sql('SELECT 1 FROM administrators WHERE reader=?',user).first(),403,'admin')
  await limit('upload:'+user,12)
  const kind=url.searchParams.get('kind'), size=Number(request.headers.get('content-length')??-1)
  check(['pdf','txt'].includes(kind)); check(size>0&&size<=(kind==='txt'?3000000:MAX),413,'size')
  const id=kind+'-'+crypto.randomUUID()
  await BUCKET.put('books/'+id,request.body)
  if(kind==='pdf') {
    const head=new TextDecoder('latin1').decode(await (await BUCKET.get('books/'+id,{range:{offset:0,length:1024}})).arrayBuffer())
    if(!head.includes('%PDF-')) { await BUCKET.delete('books/'+id); check(false,400,'file') }
  }
  await sql('INSERT INTO files VALUES(?,?,?,?)',id,user,size,now).run()
  return reply({id},201)
}

export async function manage(tools) {
  const {path,url,sql,DB,user,now,body,limit,reply,check,clean,env}=tools
  const route=path.replace('/v1/admin/majlis','').trim(), today=localDay(now)
  const p=await find(sql,clean((path.startsWith('GET')?url.searchParams.get('id'):body.id)??'',50),today)
  check(p,404,'missing')
  const n=body.part, inside=()=>check(Number.isInteger(n)&&n>=0&&n<p.parts)
  if(route==='GET') {
    const [count,wards,questions,flags]=await Promise.all([
      sql('SELECT COUNT(*) AS n FROM members WHERE plan=?',p.id).first(),
      sql("SELECT w.part,COUNT(*) AS done,COUNT(w.choice) AS answered,(SELECT COUNT(*) FROM points t WHERE t.plan=w.plan AND t.reason='question:'||w.part AND t.value>=?) AS correct FROM wards w WHERE plan=? GROUP BY part",WORTH.right,p.id).all(),
      sql('SELECT part,body FROM questions WHERE plan=? ORDER BY part',p.id).all(),
      sql('SELECT b.id,b.body,r.handle AS name,COUNT(*) AS flags FROM benefit_reports x JOIN benefits b ON b.id=x.benefit JOIN readers r ON r.id=b.reader WHERE b.plan=? GROUP BY b.id ORDER BY flags DESC LIMIT 30',p.id).all()
    ])
    return reply({...p,today,members:count.n,wards:wards.results,questions:questions.results.map(q=>({part:q.part,...JSON.parse(q.body)})),flags:flags.results})
  }
  if(route==='POST /compose') {
    inside(); await limit('composer:'+user,90)
    const images=body.images??[]
    check(Array.isArray(images)&&images.length<=3&&images.every(x=>typeof x==='string'&&/^[A-Za-z0-9+/=]{100,900000}$/.test(x)))
    let row=null
    try { row=await prepare({sql,p,n,env,now,limit,images}) } catch(e) { if(e instanceof Response) throw e; check(false,503,'compose') }
    check(row,422,'compose')
    return reply({part:n,...JSON.parse(row.body)})
  }
  if(route==='POST /question') {
    inside()
    check(Array.isArray(body.options)&&body.options.length>=2&&body.options.length<=4&&Number.isInteger(body.correct)&&body.correct>=0&&body.correct<body.options.length)
    check(!await sql('SELECT 1 FROM wards WHERE plan=? AND part=? AND choice IS NOT NULL',p.id,n).first(),409,'answered')
    const q={question:clean(body.question,300,5),options:body.options.map(o=>clean(o,160)),correct:body.correct,quote:clean(body.quote??'',500,0)}
    await sql('INSERT OR REPLACE INTO questions VALUES(?,?,?,?)',p.id,n,JSON.stringify(q),now).run()
    return reply({part:n,...q})
  }
  if(route==='POST /moderate') {
    check(['keep','remove','mute'].includes(body.action))
    const b=await sql('SELECT * FROM benefits WHERE id=? AND plan=?',clean(body.benefit,40),p.id).first(); check(b,404,'missing')
    if(body.action==='mute') { check(await mute(tools,b.reader),403,'owner'); await erase(sql,DB,b) }
    else if(body.action==='remove') await erase(sql,DB,b); else await sql('DELETE FROM benefit_reports WHERE benefit=?',b.id).run()
    return reply({ok:true})
  }
  return reply({error:'route'},404)
}
