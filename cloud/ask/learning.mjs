// Stored on the existing memory desk. A bounded list per curated topic, no reader
// identifiers or raw queries. A hint can recover a page but cannot certify it.
const DAY=86400000, MAX=16;
export const scopeKey=(edition,topic)=>'finder:v1:'+edition+':'+topic;
export async function memory(storage,what,o,now=Date.now()){
  const {edition,topic,at,id}=o;
  if(!Number.isInteger(edition)||!Number.isInteger(topic)||topic<0||topic>200)return [];
  const key=scopeKey(edition,topic);
  if(what==='hints'){
    const rows=await storage.get(key)||[];
    return rows.filter(r=>now-r.time<30*DAY&&r.ids.length>=2).sort((a,b)=>b.ids.length-a.ids.length||b.time-a.time).slice(0,3).map(r=>r.at);
  }
  return storage.transaction(async txn=>{
    let rows=(await txn.get(key)||[]).filter(r=>now-r.time<30*DAY);
    if(what==='forget'){
      rows=rows.filter(r=>r.at!==at&&!r.ids.includes(id));
    }else if(what==='learn'&&Number.isSafeInteger(at)&&at>=0&&at<8e8&&/^[a-f0-9]{64}$/.test(id)){
      const old=rows.find(r=>r.at===at);
      if(old?.ids.includes(id))return false;
      rows=rows.filter(r=>r!==old);
      rows.unshift({at,time:now,ids:[id,...(old?.ids||[])].slice(0,6)});
    }else return false;
    await txn.put(key,rows.slice(0,MAX));return true;
  });
}
