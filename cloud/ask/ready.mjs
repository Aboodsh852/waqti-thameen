import { plain } from './shelf.mjs';
// The owner's word (2026-12-26): the ruling is taken from the books of the scholars, never from a ready-made fatwa. Fatwas of the sites, and the collections of the
// muftis of our time, are shown last and only as company. The fatwas of the old (Ibn al-Salah, al-Nawawi, Ibn Taymiyya, al-Subki, the Hindiyya) are books like others.
import { BOOKS } from './books.mjs';
const FATWA_SHELF = 22, OURS = 1350, MORE = new Set([1156, 6394, 7470, 7686, 8599, 9209, 11377, 36570, 36575, 31252]);
/** journals and books of today print questions sent to muftis with their answers: such a passage is a ready fatwa too */
const LETTER = /(^|[\s.:؟])(س\s*[\d٠-٩]*\s*[:：]|السؤال\s*(الأول|الثاني|الثالث)?\s*[:：]|فتوى رقم|اللجنة الدائمة للبحوث العلمية والإفتاء)/;
// Lecture transcripts often print the question and answer as bare headings.
const hasLetter = t => LETTER.test(t) || /(?:^|[\s.])(?:السائل\s*[:：]|[وف]?سئل (?:الشيخ|فضيله)|[وف]?اجاب\s*[:：]|نص السؤال|جواب فضيله الشيخ|سؤال رقم)/.test(plain(t)) || /(?:؟|\?)\s*(?:الجواب|ج|فأجاب)\s*[:：]/.test(t) || /(?:^|[\s.])السؤال(?:\s+(?:الأول|الثاني|الثالث))?[\s:：]+[^]{1,1200}?(?:[\s؟.])(?:الجواب|الاجابة|الإجابة)(?:[\s:：]|$)/.test(t) || /(?:^|\n)\s*(?:السؤال|الجواب)\s*\n/.test(t);
const ofToday = b => { const k = BOOKS.get(+b); return !k?.died || k.died >= OURS; };
export const modernCollection=(b,title)=>ofToday(b)&&/(?:^|[\s«(])(?:ال)?(?:فتاوي|فتوي)(?:[\s»):]|$)/.test(plain(title||''));
export const readyBook = b => MORE.has(+b) || BOOKS.get(+b)?.cat === FATWA_SHELF && ofToday(b);
/** a card of the fatwas ('m' is the Kuwaiti encyclopedia, a book) or a passage of a book */
export const ready = o => 'kind' in o ? o.kind !== 'm' : readyBook(o.b) || ofToday(o.b) && hasLetter(o.text || '');
/** a source as the reader sees it */
export const readySource = c => !!c && (['web', 'fatwa'].includes(c.of) || +c.b > 0 && readyBook(c.b) || /^فتوى\s/.test(String(c.at||'').trim()) ||
  /^(?:اسلام ويب|الاسلام سوال وجواب)$/.test(plain((c.author||'').trim())));
/** the last guard, whichever engine answered: a ready fatwa that stands as the ruling goes down among the company, and the answer is no longer certain */
export function booksOnly(a) {
  if (a.none || a.kind || !readySource(a.from)) return a; const { lead, from, parts, split, asked, ...rest } = a;
  return { ...rest, lead: '', from: null, asked: '', split: false, level: 'books', points: [...(a.points || []), { text: 'من الفتاوى المعاصرة', kind: 'fatwa', cites: [{ ...from, quote: from.quote || lead }] }] };
}
/** the books in which the matters of our time are studied */
export const TODAY = new Set([8356, 14474, 10776, 1532, 2031, 37700, 12249, 17800, 945, 17354, 17832, 10815, 16083, 17804, 37642, 21759, 968, 7377, 30079, 384]);

export const excluded = s => /دار\s*(?:ال)?افتا[ء]?\s*(?:ال)?مصريه|(?:^|[\s./])dar-alifta\.(?:org|eg)/i.test(plain(s||''));
const blocked = c => excluded([c?.title,c?.author,c?.url,c?.quote].join(' '));
const fatwa = c => readySource(c) || c?.of==='book' && ofToday(+c.b) && hasLetter(c.quote||'');
// A single gate for chosen shelves, memory, direct answers and cached responses.
export function guard(a) {
  if(!a || a.none)return a;
  if(a.kind&&a.kind!=='where'&&!blocked(a.from)&&!(a.points||[]).some(p=>(p.cites||[]).some(blocked)))return a;
  const points=[];
  let extra=null,changed=false,missing=false;
  for(const point of a.points||[]){
    const cites=[];
    for(const c of point.cites||[]){
      if(blocked(c)){changed=true;if(point.kind==='rest')missing=true;continue}
      if(fatwa(c)||point.kind==='fatwa'){
        if(point.kind==='rest')missing=true;
        if(!extra)extra=c;
        changed=true;continue;
      }
      cites.push(c);
    }
    if(cites.length)points.push({...point,cites});
  }
  const old=a.from;
  if(old&&(blocked(old)||fatwa(old))){
    if(!blocked(old))extra={...old,quote:old.quote||a.lead};
    a={...a,from:null,lead:'',asked:'',level:'books',split:false,parts:undefined,by:undefined,other:false,note:'لم يثبت في الكتب جواب تام لهذه الصورة.'};
    changed=true;
  }
  if(!changed)return a;
  if(missing&&a.from)a={...a,level:'near',parts:undefined,split:false,note:'لا يكفي النص وحده للإجابة عن كل ما سألت.'};
  if(extra)points.push({kind:'fatwa',text:'للاستئناس',cites:[extra]});
  return !a.lead&&!points.length?{none:true}:{...a,points};
}
