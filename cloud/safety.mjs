// Readers write to one another in the circle and under books. Here: words that are never let in, blocking, and stopping one who abuses.
const FOUL = ['شرموط','شرموطه','شراميط','قحبه','قحاب','منيوك','منيوكه','متناك','متناكه','نيك','انيك','ينيك','نيكني','كسمك','كسختك','طيز','طيزك','زبي','زبك','عرص','معرص','سكس','fuck','fucking','fucker','shit','bitch','porn','xxx','sex','nigger','faggot']
const PAIRS = ['كس امك','كس اختك','ابن الكلب','بنت الكلب','ولاد الكلب','يا كلب','يا حمار','يا حيوان','يا خنزير','ابن الحرام','يلعن ابوك','يلعن دينك','يلعن امك']
const bare = s => s.normalize('NFKC').toLowerCase().replace(/[\u0610-\u061a\u064b-\u065f\u0670\u0640\u200b-\u200f]/g,'').replace(/[أإآٱ]/g,'ا').replace(/ى/g,'ي').replace(/ة/g,'ه').replace(/(.)\1{2,}/g,'$1').replace(/[^\p{L}\p{N}]+/gu,' ').trim()
/** Whole words only, so that a book's own words (الكلب، الحمار) pass. */
export function decent(text) {
  const t=' '+bare(text)+' '
  return !FOUL.some(w=>t.includes(' '+w+' ')||t.includes(' يا '+w+' ')) && !PAIRS.some(w=>t.includes(' '+w+' '))
}
export const plain = text => !/(https?:\/\/|www\.|t\.me\/|wa\.me\/|bit\.ly)/i.test(text)
/** After this many reports a writing is hidden from everyone but its writer until the administration has read it. */
export const ENOUGH = 3
/** SQL: the writer is not one whom this reader blocked, nor one who blocked them. Takes the reader twice. */
export const apart = column => `NOT EXISTS(SELECT 1 FROM blocks k WHERE (k.reader=? AND k.blocked=${column}) OR (k.blocked=? AND k.reader=${column}))`
export async function mayWrite({sql,user,check},...texts) {
  check(!await sql('SELECT 1 FROM muted WHERE reader=?',user).first(),403,'muted')
  check(texts.every(decent),422,'words'); check(texts.every(plain),422,'links')
}
export async function safety({path,sql,user,now,body,limit,reply,check,clean}) {
  if(path==='GET /v1/blocks') return reply({items:(await sql('SELECT r.id,r.handle AS name,k.created FROM blocks k JOIN readers r ON r.id=k.blocked WHERE k.reader=? ORDER BY k.created DESC LIMIT 200',user).all()).results})
  if(path==='POST /v1/block') {
    await limit('block:'+user,60)
    const from=body.benefit?'benefits':'posts', id=clean(body.benefit??body.post,40)
    const row=await sql(`SELECT reader FROM ${from} WHERE id=?`,id).first()
    check(row,404,'missing'); check(row.reader!==user)
    await sql('INSERT OR IGNORE INTO blocks VALUES(?,?,?)',user,row.reader,now).run()
    // one who blocks also tells the administration why
    await sql(from==='posts'?'INSERT OR IGNORE INTO reports SELECT ?,id FROM posts WHERE id=?':'INSERT OR IGNORE INTO benefit_reports(reader,benefit) SELECT ?,id FROM benefits WHERE id=?',user,id).run()
    return reply({ok:true})
  }
  if(path==='POST /v1/unblock') { await sql('DELETE FROM blocks WHERE reader=? AND blocked=?',user,clean(body.id,40)).run(); return reply({ok:true}) }
  return null
}
/** The administration stops a writer: what they wrote and was reported goes, and they read without writing. */
export async function mute({sql,DB,now},reader) {
  if(await sql('SELECT 1 FROM administrators WHERE reader=?',reader).first()) return false
  await DB.batch([sql('INSERT OR IGNORE INTO muted VALUES(?,?)',reader,now),
    sql('DELETE FROM posts WHERE reader=? AND EXISTS(SELECT 1 FROM reports WHERE post=posts.id)',reader),
    sql('DELETE FROM benefits WHERE reader=? AND EXISTS(SELECT 1 FROM benefit_reports WHERE benefit=benefits.id)',reader)])
  return true
}
