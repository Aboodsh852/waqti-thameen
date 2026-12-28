import { memory } from './learning.mjs';
// The door of the question server. A question is handed to the desk, which sits beside the library (parts.mjs) and answers it there.
// If the desk cannot be reached the worker answers by itself, from the bucket: slower, never silent.
import { handle, polish } from './worker.mjs';
import { Vault, bankOf } from './bank.mjs';
import { fill } from './night.mjs';
import { Clerk, Heads, NEARBY, Part, chaptersOf } from './parts.mjs';

export { Heads, Part };
export class Desk extends Clerk { async fetch(req) {
  // the desk called «memory» keeps the answers and nothing else; from outside nobody reaches it, the door hands over questions alone
  const u = new URL(req.url);
  if (/^\/memory\/(hints|learn|forget)$/.test(u.pathname)) return Response.json(await memory(this.ctx.storage,u.pathname.slice(8),await req.json()));
  if (u.pathname.startsWith('/memory/')) return Response.json(await (this.vault ||= new Vault(this.ctx.storage.sql)).serve(u.pathname.slice(8), await req.json()));
  const env = this.near(); env.BANK ||= bankOf(this.env); env.CHAPTERS ||= this.env.HEADS && chaptersOf(this.env); return handle(req, env, this.ctx); } }
// one desk does one thing at a time: a reader always sits at the same one of a few, and does not wait for all the others
const stub = (env, who) => { let h = 0; for (const c of who || '') h = (h * 31 + c.charCodeAt(0)) >>> 0; const n = h % (+env.DESKS || 3); return env.DESK.get(env.DESK.idFromName(n ? 'desk' + n : 'desk'), NEARBY); };

export default {
  async fetch(req, env, ctx) {
    // only a question goes to the desk; the rest needs no library
    if (!env.DESK || req.method !== 'POST' || new URL(req.url).pathname !== '/v1/ask') return handle(req, env, ctx);
    const again = req.clone(); try { const r = await stub(env, req.headers.get('x-device')).fetch(req); if (r.status < 500 || env.FORTY==='1') return r; } catch { /* the desk may already have spent the budget */ }
    if (env.FORTY==='1') return Response.json({error:'busy'},{status:503});
    return handle(again, env, ctx);
  },
  // after midnight the old things are swept away; before the next midnight the rest of the free share is put to use
  scheduled: (at, env, ctx) => ctx.waitUntil(at.cron?.startsWith('17 2') ? polish({ ...env, BANK: bankOf(env) }) : fill(env, async q => { const who = 'night-' + crypto.randomUUID(); await (await stub(env, who).fetch('https://desk/v1/ask', { method: 'POST', headers: { 'x-device': who }, body: JSON.stringify({ q, mode: 'ask' }) })).text(); })),
};
