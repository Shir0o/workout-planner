// Store receipt checks. The Worker never trusts a client-reported tier: a
// purchase only becomes Pro after Apple or Google confirms an expiry date.

import type { Env } from './models.js';

export interface ReceiptCheck {
  platform: 'ios' | 'android';
  productId: string;
  /** iOS: the base64 app receipt. Android: the subscription purchase token. */
  receipt: string;
}

export interface ReceiptResult {
  valid: boolean;
  expiresAt: string | null;
  reason?: string;
}

export const APPLE_VERIFY_URL = 'https://buy.itunes.apple.com/verifyReceipt';
export const APPLE_SANDBOX_VERIFY_URL = 'https://sandbox.itunes.apple.com/verifyReceipt';
const APPLE_SANDBOX_STATUS = 21007;

export interface AppleReceiptInfo {
  product_id?: string;
  expires_date_ms?: string;
}

export interface AppleVerifyResponse {
  status: number;
  latest_receipt_info?: AppleReceiptInfo[];
  receipt?: { in_app?: AppleReceiptInfo[] };
  'is-retryable'?: boolean;
}

/** Latest expiry in the receipt, in milliseconds, preferring the purchased product. */
export function latestAppleExpiry(body: AppleVerifyResponse, productId: string): number | null {
  if (body.status !== 0) return null;
  const all = [...(body.latest_receipt_info ?? []), ...(body.receipt?.in_app ?? [])];
  const matching = all.filter((r) => r.product_id === undefined || r.product_id === productId);
  const times = (matching.length ? matching : all)
    .map((r) => Number(r.expires_date_ms))
    .filter((n) => Number.isFinite(n));
  return times.length ? Math.max(...times) : null;
}

export interface GoogleSubscription {
  subscriptionState?: string;
  lineItems?: Array<{ productId?: string; expiryTime?: string }>;
}

const GOOGLE_VALID_STATES = new Set([
  'SUBSCRIPTION_STATE_ACTIVE',
  'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
  'SUBSCRIPTION_STATE_CANCELED',
]);

/** Latest line-item expiry for the purchased product, in milliseconds. */
export function latestGoogleExpiry(body: GoogleSubscription, productId: string): number | null {
  if (body.subscriptionState && !GOOGLE_VALID_STATES.has(body.subscriptionState)) return null;
  const items = body.lineItems ?? [];
  const matching = items.filter((i) => i.productId === undefined || i.productId === productId);
  const times = (matching.length ? matching : items)
    .map((i) => (i.expiryTime ? Date.parse(i.expiryTime) : Number.NaN))
    .filter((n) => Number.isFinite(n));
  return times.length ? Math.max(...times) : null;
}

function bytesToBase64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToPkcs8(pem: string): Uint8Array {
  const base64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, '')
    .replace(/-----END PRIVATE KEY-----/, '')
    .replace(/\s+/g, '');
  const binary = atob(base64);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

async function googleAccessToken(serviceAccountJson: string): Promise<string> {
  const account = JSON.parse(serviceAccountJson) as { client_email?: string; private_key?: string };
  if (!account.client_email || !account.private_key) throw new Error('Invalid GOOGLE_SERVICE_ACCOUNT_JSON');
  const now = Math.floor(Date.now() / 1000);
  const header = bytesToBase64Url(new TextEncoder().encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  const claims = bytesToBase64Url(
    new TextEncoder().encode(
      JSON.stringify({
        iss: account.client_email,
        scope: 'https://www.googleapis.com/auth/androidpublisher',
        aud: 'https://oauth2.googleapis.com/token',
        iat: now,
        exp: now + 3600,
      }),
    ),
  );
  const unsigned = `${header}.${claims}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToPkcs8(account.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned));
  const assertion = `${unsigned}.${bytesToBase64Url(new Uint8Array(signature))}`;

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`Google token exchange failed: ${res.status}`);
  const body = (await res.json()) as { access_token?: string };
  if (!body.access_token) throw new Error('Google token exchange returned no access_token');
  return body.access_token;
}

async function verifyApple(receipt: string, productId: string, sharedSecret: string): Promise<ReceiptResult> {
  const post = (url: string) =>
    fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ 'receipt-data': receipt, password: sharedSecret, 'exclude-old-transactions': true }),
      signal: AbortSignal.timeout(10_000),
    });

  let res = await post(APPLE_VERIFY_URL);
  if (!res.ok) return { valid: false, expiresAt: null, reason: `Apple returned ${res.status}` };
  let body = (await res.json()) as AppleVerifyResponse;
  if (body.status === APPLE_SANDBOX_STATUS) {
    res = await post(APPLE_SANDBOX_VERIFY_URL);
    if (!res.ok) return { valid: false, expiresAt: null, reason: `Apple sandbox returned ${res.status}` };
    body = (await res.json()) as AppleVerifyResponse;
  }
  const expiry = latestAppleExpiry(body, productId);
  if (body.status !== 0) return { valid: false, expiresAt: null, reason: `Apple status ${body.status}` };
  if (expiry === null) return { valid: false, expiresAt: null, reason: 'Receipt has no expiry for this product' };
  return { valid: expiry > Date.now(), expiresAt: new Date(expiry).toISOString() };
}

async function verifyGoogle(
  token: string,
  productId: string,
  serviceAccountJson: string,
  packageName: string,
): Promise<ReceiptResult> {
  const accessToken = await googleAccessToken(serviceAccountJson);
  const url =
    `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(packageName)}` +
    `/purchases/subscriptionsv2/tokens/${encodeURIComponent(token)}`;
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) return { valid: false, expiresAt: null, reason: `Google returned ${res.status}` };
  const body = (await res.json()) as GoogleSubscription;
  const expiry = latestGoogleExpiry(body, productId);
  if (expiry === null) return { valid: false, expiresAt: null, reason: 'Subscription has no active expiry' };
  return { valid: expiry > Date.now(), expiresAt: new Date(expiry).toISOString() };
}

/** True when this deployment can check receipts at all. */
export function billingConfigured(env: Env): boolean {
  return Boolean(env.APPLE_SHARED_SECRET || env.GOOGLE_SERVICE_ACCOUNT_JSON);
}

export async function verifyReceipt(env: Env, check: ReceiptCheck): Promise<ReceiptResult> {
  if (check.platform === 'ios') {
    if (!env.APPLE_SHARED_SECRET) return { valid: false, expiresAt: null, reason: 'Apple billing is not configured' };
    return verifyApple(check.receipt, check.productId, env.APPLE_SHARED_SECRET);
  }
  if (!env.GOOGLE_SERVICE_ACCOUNT_JSON) return { valid: false, expiresAt: null, reason: 'Google billing is not configured' };
  return verifyGoogle(
    check.receipt,
    check.productId,
    env.GOOGLE_SERVICE_ACCOUNT_JSON,
    env.ANDROID_PACKAGE_NAME ?? 'com.shir0o.forma',
  );
}
