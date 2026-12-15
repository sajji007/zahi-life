// Verifies a Google Play purchase on the server and records the result.
// Needs these secrets (set with `supabase secrets set`, never in the app):
//   PLAY_PACKAGE_NAME            e.g. com.zahitech.zahilife
//   PLAY_SERVICE_ACCOUNT_JSON    a Google Cloud service account with Play Console access
// Only a SHA-256 hash of the purchase token is stored.
import { env, json, serviceRest, sha256Hex, userIdFrom } from '../_shared/http.ts';

const PRODUCTS: Record<string, 'subscription' | 'onetime'> = {
  zahi_life_premium_monthly: 'subscription',
  zahi_life_family_monthly: 'subscription',
  zahi_life_lifetime: 'onetime',
};

function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function googleAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/androidpublisher',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${header}.${claims}.${b64url(sig)}` }),
  });
  if (!res.ok) throw new Error('google auth failed');
  return (await res.json()).access_token;
}

type State = 'active' | 'grace' | 'expired' | 'refunded' | 'pending';

export async function handler(req: Request): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const userId = await userIdFrom(req);
  if (!userId) return json({ error: 'sign_in_required' }, 401);
  const pkg = env('PLAY_PACKAGE_NAME');
  const saRaw = env('PLAY_SERVICE_ACCOUNT_JSON');
  if (!pkg || !saRaw) return json({ error: 'not_configured' }, 503);

  let body: { productId?: unknown; purchaseToken?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const productId = typeof body.productId === 'string' ? body.productId : '';
  const token = typeof body.purchaseToken === 'string' ? body.purchaseToken : '';
  const kind = PRODUCTS[productId];
  if (!kind || token.length < 10 || token.length > 4096) return json({ error: 'bad_request' }, 400);

  const access = await googleAccessToken(JSON.parse(saRaw));
  const base = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(pkg)}/purchases`;
  let state: State = 'pending';
  let expiresAt: string | null = null;

  if (kind === 'subscription') {
    const r = await fetch(`${base}/subscriptionsv2/tokens/${encodeURIComponent(token)}`, { headers: { authorization: `Bearer ${access}` } });
    if (!r.ok) return json({ error: 'not_found' }, 404);
    const sub = await r.json();
    const line = (sub.lineItems ?? []).find((l: { productId?: string }) => l.productId === productId);
    if (!line) return json({ error: 'product_mismatch' }, 400);
    expiresAt = line.expiryTime ?? null;
    state = ({
      SUBSCRIPTION_STATE_ACTIVE: 'active',
      SUBSCRIPTION_STATE_IN_GRACE_PERIOD: 'grace',
      SUBSCRIPTION_STATE_PENDING: 'pending',
    } as Record<string, State>)[sub.subscriptionState] ?? 'expired';
  } else {
    const r = await fetch(`${base}/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`, { headers: { authorization: `Bearer ${access}` } });
    if (!r.ok) return json({ error: 'not_found' }, 404);
    const p = await r.json();
    state = p.purchaseState === 0 ? 'active' : p.purchaseState === 2 ? 'pending' : 'refunded';
  }

  const tokenHash = await sha256Hex(token);
  const up = await serviceRest('purchases?on_conflict=token_hash', {
    method: 'POST',
    headers: { prefer: 'resolution=merge-duplicates' },
    body: JSON.stringify({ user_id: userId, product_id: productId, token_hash: tokenHash, state, expires_at: expiresAt, verified_at: new Date().toISOString() }),
  });
  if (!up.ok) return json({ error: 'store_failed' }, 500);
  // Acknowledging the purchase is done by the app through Play Billing.
  return json({ productId, state, expiresAt, verified: true });
}

if (import.meta.main) Deno.serve(handler);
