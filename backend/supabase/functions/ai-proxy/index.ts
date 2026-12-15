// Turns one unrecognised command into structured JSON for the app.
// Off unless AI_PROVIDER is set. Provider keys live only in server secrets.
// The request text is never logged or stored; only a per-user daily count is.
import { env, json, serviceRest, userIdFrom } from '../_shared/http.ts';

const INTENTS = [
  'addExpense', 'addIncome', 'addDebt', 'addReminder', 'addShoppingItem', 'addTask', 'addNote',
  'addMedicationReminder', 'addBill', 'addSavingsGoal', 'createLocationReminder', 'recordWater', 'recordWeight', 'searchRecords',
];

export interface CommandProvider {
  /** Returns a JSON object shaped like the app's ParsedCommand, or null. */
  interpret(text: string, language: string, today: string): Promise<Record<string, unknown> | null>;
}

/**
 * No paid provider is wired in by default. To add one, implement
 * CommandProvider, register it here, set AI_PROVIDER and its key with
 * `supabase secrets set`, and get approval before turning on billing.
 */
const providers: Record<string, () => CommandProvider> = {};

export const SYSTEM_PROMPT = `You convert one short personal-organiser command (English, Urdu or Roman Urdu) into JSON.
Reply with JSON only: {"intent": one of ${INTENTS.join(', ')}, "amount": number|null, "currency": "PKR"|ISO code|null,
"category": string|null, "person": string|null, "date": "YYYY-MM-DD"|null, "time": minutes after midnight|null,
"recurrence": "daily"|"weekly"|"monthly"|"yearly"|null, "items": string[], "description": string|null}.
Never invent amounts, dates or people that are not in the text. If unsure, use null.`;

export function sanitize(out: Record<string, unknown>): Record<string, unknown> | null {
  if (!INTENTS.includes(String(out.intent))) return null;
  const allowed = ['intent', 'amount', 'currency', 'category', 'person', 'date', 'time', 'recurrence', 'items', 'description'];
  return Object.fromEntries(Object.entries(out).filter(([k]) => allowed.includes(k)));
}

export async function handler(req: Request): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const name = env('AI_PROVIDER');
  const make = name ? providers[name] : undefined;
  if (!make) return json({ error: 'disabled' }, 503);

  const userId = await userIdFrom(req);
  if (!userId) return json({ error: 'sign_in_required' }, 401);

  let body: { text?: unknown; language?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const text = typeof body.text === 'string' ? body.text.trim() : '';
  const language = typeof body.language === 'string' ? body.language.slice(0, 5) : 'en';
  if (!text || text.length > 500) return json({ error: 'bad_request' }, 400);

  const limit = Number(env('AI_DAILY_LIMIT') ?? '20');
  const day = new Date().toISOString().slice(0, 10);
  const cur = await serviceRest(`ai_usage?user_id=eq.${userId}&day=eq.${day}&select=requests`);
  const used = cur.ok ? ((await cur.json())[0]?.requests ?? 0) : 0;
  if (used >= limit) return json({ error: 'quota' }, 429);
  await serviceRest('ai_usage?on_conflict=user_id,day', {
    method: 'POST',
    headers: { prefer: 'resolution=merge-duplicates' },
    body: JSON.stringify({ user_id: userId, day, requests: used + 1 }),
  });

  try {
    const out = await make().interpret(text, language, day);
    const clean = out ? sanitize(out) : null;
    return clean ? json(clean) : json({ error: 'not_understood' }, 422);
  } catch {
    return json({ error: 'provider_failed' }, 502);
  }
}

if (import.meta.main) Deno.serve(handler);
