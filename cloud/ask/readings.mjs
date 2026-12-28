// Bounded reformulations for retrieval only. A different wording never votes
// for the literal attribution and is never used for a hadith or legal ruling.
const pairs=[
 ['في كل يوم','كل يوم'],['في كل ليلة','كل ليلة'],['في كل سنة','كل سنة'],
 ['في ذلك الوقت','حينئذ'],['في ذلك اليوم','يومئذ'],['في ذلك الحين','حينئذ'],
 ['من أجل ذلك','لذلك'],['من أجل هذا','لهذا'],['بسبب ذلك','لذلك'],
 ['في هذا الوقت','الآن'],['في الوقت نفسه','في نفس الوقت'],
 ['على الدوام','دائما'],['على سبيل المثال','مثلا'],['من غير أن','دون أن'],
 ['من دون أن','دون أن'],
 ['لا شك في أن','لا شك أن'],['لا ريب في أن','لا شك في أن'],
 ['لا فرق بين','ليس هناك فرق بين'],

 ['كل واحد منهم','كل منهم'],['كل واحد منا','كل منا'],
 ['واحدا بعد واحد','واحدا تلو الآخر'],['من حين إلى آخر','بين الحين والآخر'],
 ['على كل حال','على أي حال'],['في بعض الأحيان','أحيانا'],
 ['استغفر الله','استغفرالله'],['ها هنا','هاهنا'],['بن','ابن'],
 ['عبد الله','عبدالله'],['عبد الرحمن','عبدالرحمن']
];
const clean=t=>t.replace(/[\u064b-\u065f\u0670\u0640]/g,'').replace(/[،.؛؟!«»"():]/g,' ').replace(/\s+/g,' ').trim();
export function readings(text){
 const s=clean(text), terms=s.split(' ');
 if(terms.length<8||terms.length>45||/[^ء-ي ]/.test(s))return [];
 const out=new Set(),line=' '+s+' ';
 for(const [a,b] of pairs)for(const [from,to] of [[a,b],[b,a]]){
   const phrase=' '+from+' ',at=line.indexOf(phrase);
   if(at<0||at!==line.lastIndexOf(phrase)||terms.length-from.split(' ').length<6)continue;
   out.add(line.replace(phrase,' '+to+' ').trim());
 }
 // A devotional parenthesis can occur inside a report. Do not drop a
 // sentence boundary or a following condition to make a match.
 for(const title of ['تعالى','سبحانه','عز وجل','سبحانه وتعالى']){
   const full=' الله '+title+' ';
   if(line.includes(full))out.add(line.replace(full,' الله ').trim());
   else if(/ الله (?!تعالى |سبحانه |عز وجل )/.test(line))
     out.add(line.replace(/ الله (?!تعالى |سبحانه |عز وجل )/,full).trim());
 }
 return [...out].slice(0,6);
}
export function sameReading(text,quotation){
 const observed=clean(quotation);
 return readings(text).includes(observed);
}

