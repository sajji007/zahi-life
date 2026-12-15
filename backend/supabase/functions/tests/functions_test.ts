import { assertEquals } from 'jsr:@std/assert@1';
import { handler as ai, sanitize } from '../ai-proxy/index.ts';
import { handler as verify } from '../verify-purchase/index.ts';

const post = (body: unknown) => new Request('http://x/', { method: 'POST', body: JSON.stringify(body) });

Deno.test('ai proxy is off without a configured provider', async () => {
  Deno.env.delete('AI_PROVIDER');
  const res = await ai(post({ text: 'hello', language: 'en' }));
  assertEquals(res.status, 503);
  assertEquals((await res.json()).error, 'disabled');
});

Deno.test('ai output keeps only known intents and fields', () => {
  assertEquals(sanitize({ intent: 'dropTables' }), null);
  assertEquals(sanitize({ intent: 'addTask', description: 'x', secret: 'y' }), { intent: 'addTask', description: 'x' });
});

Deno.test('purchase check needs sign-in and only accepts POST', async () => {
  assertEquals((await verify(new Request('http://x/'))).status, 405);
  Deno.env.delete('SUPABASE_URL');
  assertEquals((await verify(post({ productId: 'zahi_life_lifetime', purchaseToken: 'abcdefghijkl' }))).status, 401);
});
