// What is left of the free share at the end of the day is lost at midnight (UTC). Before that it answers the questions that are asked most (seeds.txt in the bucket,
// the matters round which the most fatwas lie), one after another, as any reader would ask them. Who asks one of them later finds it ready, for a sixth of the price.
// Nothing is ever paid for here: it stops before the free share ends.
import { bankOf } from './bank.mjs';
export async function fill(env, send, { count = 8, at = 4, each = 130, bank = bankOf(env) } = {}) {
  if (env.FORTY==='1' || env.FILL !== '1' || !bank || !env.LIBRARY) return 0; const most = +env.FREE_NEURONS || 9300, day = new Date().toISOString().slice(0, 10);
  const used = async () => (await env.DB.prepare("SELECT n FROM uses WHERE day=?1 AND who='neurons'").bind(day).first())?.n || 0; if (await used() + at * each > most) return 0;
  const file = await env.LIBRARY.get('seeds.txt'); if (!file) return 0; const Q = (await file.text()).split('\n').map(x => x.trim()).filter(Boolean); let done = 0;
  while (done < count && await used() + at * each <= most) { const L = []; for (let k = 0; k < at; k++) { const { n } = await bank('next'); if (Q[n]) L.push(Q[n]); } if (!L.length) break; await Promise.all(L.map(q => send(q).catch(() => {}))); done += L.length; } return done;
}
