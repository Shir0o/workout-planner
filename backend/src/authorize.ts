// OAuth consent page (`/oauth/authorize`). The account is anonymous (D2), so the
// user proves it is theirs by pasting the connection URL (or its wp_ token) that
// the app showed when they connected this AI in Settings → Connect AI. The secret
// travels only in this same-origin POST body, never in a URL, and is checked
// against its SHA-256 like any MCP request. The grant then acts as that
// connection: its name and read/write setting in the app, and revoking it there
// ends OAuth access too. See docs/spec/MVP.md D1.

import {
  AuthorizationError,
  CimdFetchError,
  authorizationErrorRedirect,
  type AuthRequest,
  type ConsentDescription,
  type OAuthHelpers,
} from '@cloudflare/workers-oauth-provider';
import { AI_TOKEN_PREFIX, grantedScopes, sha256Hex, type OAuthGrantProps } from './auth.js';
import { findAiToken, type AiTokenRecord } from './db.js';
import { HttpError, readBodyText } from './http.js';
import type { Env } from './models.js';

/** Headers for every page this endpoint renders: no framing, no caching, no referrer off-site. */
function pageHeaders(extra?: Headers): Headers {
  const headers = new Headers(extra);
  headers.set('Content-Type', 'text/html; charset=utf-8');
  headers.set('Cache-Control', 'no-store');
  headers.set('X-Frame-Options', 'DENY');
  // No scripts at all; inline styles only. frame-ancestors repeats X-Frame-Options.
  headers.set(
    'Content-Security-Policy',
    "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
  );
  // same-origin (not no-referrer) so the form POST still carries a real Origin header.
  headers.set('Referrer-Policy', 'same-origin');
  headers.set('X-Content-Type-Options', 'nosniff');
  return headers;
}

export async function handleAuthorize(request: Request, env: Env, oauth: OAuthHelpers): Promise<Response> {
  if (request.method !== 'GET' && request.method !== 'POST') {
    return new Response(null, { status: 405, headers: { Allow: 'GET, POST' } });
  }
  try {
    return await authorize(request, env, oauth);
  } catch (err) {
    // Only parseAuthRequest() attaches a redirect, and only after it validated the
    // client and its exact redirect URI; anything else is shown here.
    if (err instanceof AuthorizationError && err.redirectTo) return redirect(err.redirectTo);
    if (err instanceof AuthorizationError) return messagePage(400, 'This sign-in link is not valid', err.description);
    if (err instanceof CimdFetchError) return messagePage(400, 'This app could not be verified', 'Try again from your AI app.');
    if (err instanceof HttpError) return messagePage(err.status, 'Something went wrong', err.message);
    throw err;
  }
}

async function authorize(request: Request, env: Env, oauth: OAuthHelpers): Promise<Response> {
  if (request.method === 'GET') {
    const authRequest = await oauth.parseAuthRequest(request);
    // MCP requires PKCE; the library insists only for public clients, we insist for all.
    if (!hasPkce(authRequest)) {
      return redirect(authorizationErrorRedirect(authRequest, 'invalid_request', 'PKCE with S256 is required'));
    }
    const details = await oauth.describeConsent(authRequest);
    const consent = await oauth.beginConsent(authRequest);
    return htmlPage(200, consentPage(details, consent.handle), consent.headers);
  }

  // POST: the handle and its __Host- cookie already make this form unforgeable;
  // refusing cross-site posts outright is defence in depth.
  if (!isSameOriginPost(request)) return messagePage(403, 'Request blocked', 'Start again from your AI app.');
  const form = await readForm(request);
  const handle = form.get('handle') ?? '';

  if (form.get('decision') !== 'approve') {
    const denied = await oauth.denyConsent(request, handle);
    return new Response(null, { status: 302, headers: denied.headers });
  }

  // Check the handle and its cookie (and use them up) before the pasted secret is
  // looked up in D1, so only a browser that opened this page can try a connection.
  // The stored request is the one parseAuthRequest() validated on GET.
  const approved = await oauth.approveConsent(request, handle);
  if (!hasPkce(approved.request)) throw new HttpError(400, 'PKCE with S256 is required');

  const connection = await findConnection(form.get('connection') ?? '', env.DB);
  if ('error' in connection) {
    // Let the user correct it: a new single-use handle for the same request. The
    // headers clear the used cookie and set the new one.
    const retry = await oauth.beginConsent(approved.request);
    for (const cookie of approved.headers.getSetCookie()) retry.headers.append('Set-Cookie', cookie);
    const details = await oauth.describeConsent(approved.request);
    return htmlPage(400, consentPage(details, retry.handle, connection.error), retry.headers);
  }

  const props: OAuthGrantProps = { userId: connection.userId, tokenId: connection.id };
  const { redirectTo } = await oauth.completeAuthorization({
    request: approved.request,
    userId: connection.userId,
    // Stored unencrypted by the library; holds ids only, used to revoke grants per connection.
    metadata: { tokenId: connection.id },
    scope: grantedScopes(approved.request.scope),
    props,
  });
  approved.headers.set('Location', redirectTo);
  return new Response(null, { status: 302, headers: approved.headers });
}

function hasPkce(request: AuthRequest): boolean {
  return !!request.codeChallenge && request.codeChallengeMethod === 'S256';
}

function isSameOriginPost(request: Request): boolean {
  const origin = request.headers.get('Origin');
  if (origin !== null && origin !== new URL(request.url).origin) return false;
  const site = request.headers.get('Sec-Fetch-Site');
  return site === null || site === 'same-origin';
}

async function readForm(request: Request): Promise<URLSearchParams> {
  const type = request.headers.get('Content-Type') ?? '';
  if (!type.toLowerCase().startsWith('application/x-www-form-urlencoded')) {
    throw new HttpError(415, 'Expected a form submission');
  }
  return new URLSearchParams(await readBodyText(request));
}

/**
 * Accepts the connection URL the app shows (`https://<host>/mcp/wp_…`) or the bare
 * token. Returns null for anything else, including a device secret (wpd_…).
 */
export function parsePastedConnection(pasted: string): string | null {
  const value = pasted.trim();
  if (value.length === 0 || value.length > 2048) return null;
  let candidate = value;
  if (/^https?:\/\//i.test(value)) {
    try {
      const segments = new URL(value).pathname.split('/').filter(Boolean);
      candidate = decodeURIComponent(segments[segments.length - 1] ?? '');
    } catch {
      return null;
    }
  }
  return candidate.startsWith(AI_TOKEN_PREFIX) && /^[A-Za-z0-9_-]+$/.test(candidate) ? candidate : null;
}

async function findConnection(pasted: string, db: D1Database): Promise<AiTokenRecord | { error: string }> {
  const token = parsePastedConnection(pasted);
  if (!token) {
    return { error: 'Paste the connection URL from Forma (Settings → Connect AI). It starts with https:// and ends in /mcp/wp_…' };
  }
  const row = await findAiToken(db, await sha256Hex(token));
  // One message for unknown and revoked, so the page does not reveal which it was.
  if (!row || row.revokedAt) {
    return { error: 'That connection is not active. Check you copied the whole URL, or create a new connection in the app and paste its URL here.' };
  }
  return row;
}

// ---- HTML ----

const escapeHtml = (value: string) =>
  value.replace(/[&<>"']/g, (char) => `&#${char.charCodeAt(0)};`);

function redirect(location: string): Response {
  return new Response(null, { status: 302, headers: { Location: location, 'Cache-Control': 'no-store' } });
}

function htmlPage(status: number, body: string, extra?: Headers): Response {
  return new Response(body, { status, headers: pageHeaders(extra) });
}

function messagePage(status: number, title: string, message: string, extra?: Headers): Response {
  return htmlPage(status, layout(title, `<h1>${escapeHtml(title)}</h1><p>${escapeHtml(message)}</p>`), extra);
}

/** Errors raised before the consent page runs (rate limit, missing KV), shown as a page. */
export function authorizeErrorPage(err: HttpError): Response {
  const title = err.status === 429 ? 'Too many attempts' : 'Something went wrong';
  return messagePage(err.status, title, err.message, new Headers(err.headers));
}

const MAX_CLIENT_NAME = 60;

/**
 * A client-chosen name, made safe to show as plain text: no control or format
 * characters (which include the bidi overrides and isolates that can make text
 * read backwards, and zero-width characters), whitespace collapsed, and at most
 * MAX_CLIENT_NAME characters so it cannot push the rest of the page out of view.
 */
export function displayClientName(name: string): string {
  const cleaned = name.replace(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu, '').replace(/\s+/gu, ' ').trim();
  const chars = Array.from(cleaned);
  if (chars.length === 0) return 'An unnamed app';
  return chars.length > MAX_CLIENT_NAME ? `${chars.slice(0, MAX_CLIENT_NAME - 1).join('').trimEnd()}…` : cleaned;
}

const STYLE = `
:root { color-scheme: dark; }
body { margin: 0; background: #0b0d0c; color: #eef0ea; font: 16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
main { max-width: 30rem; margin: 0 auto; padding: 2.5rem 1.25rem; }
h1 { font-size: 1.6rem; line-height: 1.2; margin: 0 0 1rem; }
.brand { color: #c8f25a; font: 600 .8rem/1 ui-monospace, monospace; letter-spacing: .08em; text-transform: uppercase; margin-bottom: 1.5rem; }
.card { background: #151816; border: 1px solid #2a2f2b; border-radius: 14px; padding: 1rem 1.1rem; margin: 1rem 0; }
.warn { border-color: #f2b84b; color: #f2d9a4; }
.error { border-color: #f26b5b; color: #ffc9c2; }
.dest { border-color: #c8f25a; }
.dest .label { color: #9ba39c; font-size: .875rem; }
.dest .host { color: #fff; font: 700 1.25rem/1.3 ui-monospace, monospace; overflow-wrap: anywhere; margin-top: .25rem; }
ul { margin: .5rem 0 0; padding-left: 1.2rem; }
label { display: block; font-weight: 600; margin: 1.25rem 0 .4rem; }
input[type=password] { box-sizing: border-box; width: 100%; padding: .8rem; border-radius: 10px; border: 1px solid #3a403b; background: #0b0d0c; color: inherit; font: 14px ui-monospace, monospace; }
.hint { color: #9ba39c; font-size: .875rem; margin: .4rem 0 0; }
.actions { display: flex; flex-direction: row-reverse; gap: .75rem; margin-top: 1.5rem; }
button { flex: 1; padding: .85rem; border-radius: 999px; border: 1px solid #3a403b; background: transparent; color: inherit; font: 700 1rem system-ui, sans-serif; cursor: pointer; }
button.primary { background: #c8f25a; border-color: #c8f25a; color: #0b0d0c; }
strong { color: #fff; }
`;

function layout(title: string, content: string): string {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${escapeHtml(title)} · Forma</title>
<style>${STYLE}</style>
</head>
<body><main><div class="brand">Forma · Connect AI</div>${content}</main></body>
</html>`;
}

export function consentPage(details: ConsentDescription, handle: string, error?: string): string {
  const shownName = displayClientName(details.clientName);
  const name = escapeHtml(shownName);
  const origin = details.clientDomain
    ? `Published by <strong>${escapeHtml(details.clientDomain)}</strong>.`
    : 'This app registered itself, so its name is not verified.';
  const loopback = details.redirectIsLoopback
    ? '<div class="card warn"><strong>This sends access to an app on this computer.</strong> Continue only if you just started connecting from it.</div>'
    : '';
  const canEdit = grantedScopes(details.scope).includes('write');
  return layout(
    `Allow ${shownName}`,
    `<h1>Allow ${name} to use your Forma plan?</h1>
<p>${origin}</p>
<div class="card dest"><div class="label">If you allow, access is sent to</div><div class="host">${escapeHtml(details.redirectHost)}</div></div>
${loopback}
<div class="card">It will be able to:<ul>
<li>Read your training plan and logged workouts</li>
${canEdit ? '<li>Edit your plan, if this connection allows edits in the app. Every edit shows up in Forma with Undo.</li>' : ''}
</ul></div>
${error ? `<div class="card error" role="alert">${escapeHtml(error)}</div>` : ''}
<form method="post">
<input type="hidden" name="handle" value="${escapeHtml(handle)}">
<label for="connection">Your connection URL</label>
<input type="password" id="connection" name="connection" autocomplete="off" spellcheck="false" placeholder="https://…/mcp/wp_…">
<p class="hint">In Forma, open Settings → Connect AI, connect this AI and copy the URL it shows. It proves this account is yours and is sent only to this server. Revoke the connection in the app at any time to end access.</p>
<div class="actions">
<button type="submit" name="decision" value="approve" class="primary">Allow</button>
<button type="submit" name="decision" value="deny">Deny</button>
</div>
</form>`,
  );
}
