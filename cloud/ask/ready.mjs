// The owner's word (2026-12-26): the ruling is taken from the books of the scholars, never from a ready-made fatwa. Fatwas of the sites, and the collections of the
// muftis of our time, are shown last and only as company. The fatwas of the old (Ibn al-Salah, al-Nawawi, Ibn Taymiyya, al-Subki, the Hindiyya) are books like others.
import { BOOKS } from './books.mjs';
const FATWA_SHELF = 22, OURS = 1350, MORE = new Set([1156, 6394, 7470, 7686, 8599, 9209, 11377, 36570, 36575]);
/** journals and books of today print questions sent to muftis with their answers: such a passage is a ready fatwa too */
const LETTER = /(^|[\s.:؟])(س\s*[\d٠-٩]*\s*[:：]|السؤال\s*(الأول|الثاني|الثالث)?\s*[:：]|فتوى رقم|اللجنة الدائمة للبحوث العلمية والإفتاء)/;
const ofToday = b => { const k = BOOKS.get(+b); return !k?.died || k.died >= OURS; };
export const readyBook = b => MORE.has(+b) || BOOKS.get(+b)?.cat === FATWA_SHELF && ofToday(b);
/** a card of the fatwas ('m' is the Kuwaiti encyclopedia, a book) or a passage of a book */
export const ready = o => 'kind' in o ? o.kind !== 'm' : readyBook(o.b) || ofToday(o.b) && LETTER.test((o.text || '').slice(0, 700));
/** a source as the reader sees it */
export const readySource = c => !!c && (['web', 'fatwa'].includes(c.of) || c.of === 'book' && +c.b > 0 && readyBook(c.b));
/** the last guard, whichever engine answered: a ready fatwa that stands as the ruling goes down among the company, and the answer is no longer certain */
export function booksOnly(a) {
  if (a.none || a.kind || !readySource(a.from)) return a; const { lead, from, parts, split, asked, ...rest } = a;
  return { ...rest, lead: '', from: null, asked: '', split: false, level: 'books', points: [...(a.points || []), { text: 'من الفتاوى المعاصرة', kind: 'fatwa', cites: [{ ...from, quote: from.quote || lead }] }] };
}
/** the books in which the matters of our time are studied */
export const TODAY = new Set([8356, 14474, 10776, 1532, 2031, 37700, 12249, 17800, 945, 17354, 17832, 10815, 16083, 17804, 37642, 21759, 968, 7377, 30079, 384]);
