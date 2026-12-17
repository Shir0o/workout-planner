// OAuth 2.1 for MCP (docs/spec/MVP.md D1, issue #33): discovery, dynamic client
// registration, PKCE, the consent page that links an existing AI connection,
// tokens, and the deprecated /mcp/<token> URLs behind MCP_LEGACY_TOKEN_URLS.

import { UnauthorizedError, type OAuthClientProvider } from '@modelcontextprotocol/sdk/client/auth.js';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import type {
  OAuthClientInformationMixed,
  OAuthClientMetadata,
  OAuthTokens,
} from '@modelcontextprotocol/sdk/shared/auth.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { createExecutionContext } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { displayClientName } from '../src/authorize';
import worker from '../src/index';
import type { Limiter } from '../src/ratelimit';
import { BASE, api, createToken, fakeLimiter, pushPlan, register, testBindings, toolJson, toolText } from './helpers';

const REDIRECT_URI = 'https://client.example/callback';
const IP = { 'CF-Connecting-IP': '1.1.1.1' };
/** The consent page's message for a pasted connection that is unknown or revoked (one message for both). */
const NOT_ACTIVE = 'That connection is not active';

/** Every URL the worker was asked for in a test; checked for leaked secrets. */
let requestedUrls: string[] = [];
/** Env overrides for every request in the current test. */
let testEnv: Partial<Cloudflare.Env> = {};

afterEach(() => {
  requestedUrls = [];
  testEnv = {};
  vi.restoreAllMocks();
});

function send(request: Request, envOverride: Partial<Cloudflare.Env> = {}): Promise<Response> {
  requestedUrls.push(request.url);
  return worker.fetch(request, { ...testBindings(), ...testEnv, ...envOverride } as typeof env, createExecutionContext());
}

const workerFetch = (input: string | URL | Request, init?: RequestInit) => send(new Request(input, init));

async function connection(scopes: string[] = ['read', 'write'], clientName = 'Claude') {
  const { userId, deviceSecret } = await register();
  await pushPlan(deviceSecret);
  const created = await createToken(deviceSecret, scopes, clientName);
  return { userId, deviceSecret, ...created };
}

// ---- a minimal OAuth client and browser, without the SDK ----

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function pkce(): Promise<{ verifier: string; challenge: string }> {
  const verifier = base64url(crypto.getRandomValues(new Uint8Array(32)));
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier));
  return { verifier, challenge: base64url(new Uint8Array(digest)) };
}

async function registerClient(metadata: Record<string, unknown> = {}): Promise<string> {
  const res = await workerFetch(`${BASE}/oauth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      client_name: 'Test AI',
      redirect_uris: [REDIRECT_URI],
      token_endpoint_auth_method: 'none',
      grant_types: ['authorization_code', 'refresh_token'],
      response_types: ['code'],
      ...metadata,
    }),
  });
  expect(res.status).toBe(201);
  return ((await res.json()) as { client_id: string }).client_id;
}

function authorizeUrl(params: Record<string, string>): string {
  const url = new URL(`${BASE}/oauth/authorize`);
  for (const [k, v] of Object.entries({ response_type: 'code', redirect_uri: REDIRECT_URI, state: 'st-1', ...params })) {
    url.searchParams.set(k, v);
  }
  return url.toString();
}

interface ConsentPage {
  response: Response;
  html: string;
  handle: string;
  cookie: string;
}

async function openConsent(url: string, headers: Record<string, string> = {}): Promise<ConsentPage> {
  const response = await workerFetch(url, { headers });
  const html = await response.text();
  expect(response.status, html).toBe(200);
  const handle = /name="handle" value="([^"]+)"/.exec(html)?.[1] ?? '';
  const cookie = (response.headers.get('Set-Cookie') ?? '').split(';')[0];
  expect(handle).not.toBe('');
  expect(cookie).toMatch(/^__Host-oauth-consent/);
  return { response, html, handle, cookie };
}

/** The page shown after a failed attempt: a fresh handle and its cookie, the used one cleared. */
function retryPage(response: Response, html: string): Pick<ConsentPage, 'handle' | 'cookie'> {
  const handle = /name="handle" value="([^"]+)"/.exec(html)?.[1] ?? '';
  const cookies = response.headers.getSetCookie().map((c) => c.split(';')[0]);
  const cookie = cookies.find((c) => !c.endsWith('=')) ?? '';
  expect(handle).not.toBe('');
  expect(cookie).toMatch(/^__Host-oauth-consent/);
  expect(cookies.some((c) => c.endsWith('='))).toBe(true);
  return { handle, cookie };
}

function submitConsent(
  url: string,
  page: Pick<ConsentPage, 'handle' | 'cookie'>,
  fields: Record<string, string>,
  headers: Record<string, string> = {},
): Promise<Response> {
  return workerFetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      Cookie: page.cookie,
      Origin: BASE,
      'Sec-Fetch-Site': 'same-origin',
      ...headers,
    },
    body: new URLSearchParams({ handle: page.handle, ...fields }).toString(),
  });
}

/** The browser part of the flow: open the consent page, paste, Allow. Returns the redirect. */
async function consent(url: string, pasted: string): Promise<URL> {
  const page = await openConsent(url);
  const res = await submitConsent(url, page, { decision: 'approve', connection: pasted });
  expect(res.status, await res.clone().text()).toBe(302);
  return new URL(res.headers.get('Location')!);
}

async function tokenRequest(fields: Record<string, string>): Promise<Response> {
  return workerFetch(`${BASE}/oauth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(fields).toString(),
  });
}

/** Registers a client and runs the browser part of the flow; returns the code, not yet exchanged. */
async function authorizeCode(pasted: string, options: { scope?: string; metadata?: Record<string, unknown> } = {}) {
  const clientId = await registerClient(options.metadata);
  const { verifier, challenge } = await pkce();
  const url = authorizeUrl({
    client_id: clientId,
    code_challenge: challenge,
    code_challenge_method: 'S256',
    resource: `${BASE}/mcp`,
    ...(options.scope ? { scope: options.scope } : {}),
  });
  const redirect = await consent(url, pasted);
  return { clientId, verifier, code: redirect.searchParams.get('code')! };
}

function exchangeCode(clientId: string, code: string, verifier: string, extra: Record<string, string> = {}) {
  return tokenRequest({
    grant_type: 'authorization_code',
    code,
    redirect_uri: REDIRECT_URI,
    client_id: clientId,
    code_verifier: verifier,
    resource: `${BASE}/mcp`,
    ...extra,
  });
}

interface Tokens {
  access_token: string;
  refresh_token: string;
  scope: string;
}

async function oauthLogin(pasted: string, scope?: string) {
  const { clientId, verifier, code } = await authorizeCode(pasted, { scope });
  const res = await exchangeCode(clientId, code, verifier);
  expect(res.status).toBe(200);
  const tokens = (await res.json()) as Tokens;
  return { clientId, ...tokens };
}

/** A view of a binding that records the first argument of each call to `methods`. */
function spyBinding<T extends object>(binding: T, methods: string[], calls: string[]): T {
  return new Proxy(binding, {
    get(target, prop) {
      const value = Reflect.get(target, prop, target);
      if (typeof value !== 'function') return value;
      return (...args: unknown[]) => {
        if (methods.includes(String(prop))) calls.push(String(args[0]));
        return value.apply(target, args);
      };
    },
  });
}

/** Seconds until a KV key expires, as KV itself will enforce it. */
async function kvSecondsLeft(prefix: string): Promise<number> {
  const { keys } = await env.OAUTH_KV.list({ prefix });
  expect(keys.length).toBe(1);
  expect(keys[0].expiration).toBeTypeOf('number');
  return keys[0].expiration! - Math.floor(Date.now() / 1000);
}

let rpcId = 0;

function mcpPost(
  accessToken: string | null,
  method: string,
  params: Record<string, unknown> = {},
  extraHeaders: Record<string, string> = {},
) {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'application/json, text/event-stream',
    ...extraHeaders,
  };
  if (accessToken) headers.Authorization = `Bearer ${accessToken}`;
  return workerFetch(`${BASE}/mcp`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ jsonrpc: '2.0', id: ++rpcId, method, params }),
  });
}

async function oauthTool(accessToken: string, name: string, args: Record<string, unknown> = {}): Promise<CallToolResult> {
  const res = await mcpPost(accessToken, 'tools/call', { name, arguments: args });
  expect(res.status).toBe(200);
  return ((await res.json()) as { result: CallToolResult }).result;
}

/** Makes every stored access token look expired, as the clock would after its TTL. */
async function expireAccessTokens(userId: string): Promise<void> {
  const { keys } = await env.OAUTH_KV.list({ prefix: `token:${userId}:` });
  expect(keys.length).toBeGreaterThan(0);
  for (const { name } of keys) {
    const record = (await env.OAUTH_KV.get(name, 'json')) as { expiresAt: number };
    await env.OAUTH_KV.put(name, JSON.stringify({ ...record, expiresAt: Math.floor(Date.now() / 1000) - 60 }));
  }
}

const UPDATE_SQUAT = { workoutKey: 'A', exerciseId: 'a-sq', changes: { reps: 3 }, rationale: 'Lower squat reps' };

// ---- SDK client, end to end ----

class TestOAuthClient implements OAuthClientProvider {
  info?: OAuthClientInformationMixed;
  saved?: OAuthTokens;
  verifier = '';
  authorizationUrl?: URL;

  get redirectUrl() {
    return REDIRECT_URI;
  }

  get clientMetadata(): OAuthClientMetadata {
    return {
      client_name: 'SDK test client',
      redirect_uris: [REDIRECT_URI],
      grant_types: ['authorization_code', 'refresh_token'],
      response_types: ['code'],
      token_endpoint_auth_method: 'none',
    };
  }

  clientInformation() {
    return this.info;
  }
  saveClientInformation(info: OAuthClientInformationMixed) {
    this.info = info;
  }
  tokens() {
    return this.saved;
  }
  saveTokens(tokens: OAuthTokens) {
    this.saved = tokens;
  }
  redirectToAuthorization(url: URL) {
    this.authorizationUrl = url;
  }
  saveCodeVerifier(verifier: string) {
    this.verifier = verifier;
  }
  codeVerifier() {
    return this.verifier;
  }
}

describe('OAuth with the MCP SDK client', () => {
  it('discovery → dynamic registration → PKCE authorize → token → tools/list, with no secret in any URL', async () => {
    const { deviceSecret, token, mcpUrl, connectorUrl } = await connection(['read', 'write'], 'Claude');
    expect(connectorUrl).toBe(`${BASE}/mcp`);

    const oauthClient = new TestOAuthClient();
    const transport = new StreamableHTTPClientTransport(new URL(connectorUrl), {
      authProvider: oauthClient,
      fetch: workerFetch,
    });
    // Unauthenticated: 401 → protected resource metadata → AS metadata → register → redirect.
    await expect(new Client({ name: 'sdk', version: '1.0.0' }).connect(transport)).rejects.toBeInstanceOf(
      UnauthorizedError,
    );
    expect(requestedUrls).toEqual(
      expect.arrayContaining([
        `${BASE}/.well-known/oauth-protected-resource/mcp`,
        `${BASE}/.well-known/oauth-authorization-server`,
        `${BASE}/oauth/register`,
      ]),
    );
    expect(oauthClient.info?.client_id).toBeTruthy();
    const authUrl = oauthClient.authorizationUrl!;
    expect(authUrl.origin + authUrl.pathname).toBe(`${BASE}/oauth/authorize`);
    expect(authUrl.searchParams.get('code_challenge_method')).toBe('S256');
    expect(authUrl.searchParams.get('code_challenge')).toBeTruthy();
    expect(authUrl.searchParams.get('resource')).toBe(`${BASE}/mcp`);

    // The user pastes the URL the app showed on the consent page (POST body only).
    const page = await openConsent(authUrl.toString());
    expect(page.html).toContain('SDK test client');
    expect(page.html).toContain('<form method="post">');
    const redirect = await (async () => {
      const res = await submitConsent(authUrl.toString(), page, { decision: 'approve', connection: mcpUrl });
      expect(res.status).toBe(302);
      return new URL(res.headers.get('Location')!);
    })();
    expect(redirect.origin + redirect.pathname).toBe(REDIRECT_URI);
    expect(redirect.searchParams.get('state')).toBe(authUrl.searchParams.get('state'));
    expect(redirect.searchParams.get('iss')).toBe(BASE);

    await transport.finishAuth(redirect.searchParams.get('code')!);
    expect(oauthClient.saved?.access_token).toBeTruthy();
    expect(oauthClient.saved?.refresh_token).toBeTruthy();

    const client = new Client({ name: 'sdk', version: '1.0.0' });
    await client.connect(
      new StreamableHTTPClientTransport(new URL(connectorUrl), { authProvider: oauthClient, fetch: workerFetch }),
    );
    try {
      const { tools } = await client.listTools();
      expect(tools.map((t) => t.name)).toContain('get_plan');
      expect(tools).toHaveLength(7);
      const plan = (await client.callTool({ name: 'get_plan', arguments: {} })) as CallToolResult;
      expect(JSON.parse(toolText(plan)).version).toBe(1);
      const edit = (await client.callTool({ name: 'update_exercise', arguments: UPDATE_SQUAT })) as CallToolResult;
      expect(toolJson(edit)).toMatchObject({ version: 2 });
    } finally {
      await client.close();
    }

    // The edit is attributed to the connection the user linked, and it was used.
    const changes = (await (await api('/v1/changes?sinceVersion=1', deviceSecret)).json()) as any;
    expect(changes.changes[0]).toMatchObject({ source: 'ai', clientName: 'Claude' });
    const [listed] = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(listed.lastUsedAt).not.toBeNull();

    // No secret in any URL the client or the browser requested.
    const secrets = [token, oauthClient.saved!.access_token, oauthClient.saved!.refresh_token!];
    expect(requestedUrls.length).toBeGreaterThan(5);
    for (const url of requestedUrls) {
      for (const secret of secrets) expect(url).not.toContain(secret);
      expect(url).not.toContain('wp_');
    }
  });
});

// ---- discovery & registration ----

describe('OAuth discovery and registration', () => {
  it('challenges unauthenticated /mcp with the protected resource metadata URL', async () => {
    const res = await mcpPost(null, 'ping');
    expect(res.status).toBe(401);
    expect(res.headers.get('WWW-Authenticate')).toContain(
      `resource_metadata="${BASE}/.well-known/oauth-protected-resource/mcp"`,
    );
  });

  it('publishes RFC 9728 and RFC 8414 metadata with S256 PKCE and registration', async () => {
    const resource = (await (await workerFetch(`${BASE}/.well-known/oauth-protected-resource/mcp`)).json()) as any;
    expect(resource).toMatchObject({ resource: `${BASE}/mcp`, authorization_servers: [BASE] });

    const server = (await (await workerFetch(`${BASE}/.well-known/oauth-authorization-server`)).json()) as any;
    expect(server).toMatchObject({
      issuer: BASE,
      authorization_endpoint: `${BASE}/oauth/authorize`,
      token_endpoint: `${BASE}/oauth/token`,
      registration_endpoint: `${BASE}/oauth/register`,
      code_challenge_methods_supported: ['S256'],
      scopes_supported: ['read', 'write'],
    });
    expect(server.grant_types_supported).toEqual(expect.arrayContaining(['authorization_code', 'refresh_token']));
  });

  it('refuses javascript:, data: and remote http: redirect URIs, and never redirects to one', async () => {
    for (const uri of ['javascript:alert(1)', 'data:text/html,<script>alert(1)</script>', 'http://client.example/callback']) {
      const res = await workerFetch(`${BASE}/oauth/register`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ client_name: 'Test AI', redirect_uris: [uri], token_endpoint_auth_method: 'none' }),
      });
      expect(res.status, uri).toBe(400);
      expect(((await res.json()) as { error: string }).error).toMatch(/^invalid_(redirect_uri|client_metadata)$/);
    }
    // Listed next to an https callback, a remote http one registers but never receives a code.
    const clientId = await registerClient({ redirect_uris: [REDIRECT_URI, 'http://client.example/callback'] });
    const { challenge } = await pkce();
    const res = await workerFetch(
      authorizeUrl({
        client_id: clientId,
        redirect_uri: 'http://client.example/callback',
        code_challenge: challenge,
        code_challenge_method: 'S256',
      }),
    );
    expect(res.status).toBe(400);
    expect(res.headers.get('Location')).toBeNull();
  });

  it('fails closed without the OAuth KV binding, leaving token URLs working', async () => {
    const { token } = await connection();
    const res = await send(new Request(`${BASE}/.well-known/oauth-authorization-server`), { OAUTH_KV: undefined });
    expect(res.status).toBe(500);
    const legacy = await send(
      new Request(`${BASE}/mcp/${token}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
      }),
      { OAUTH_KV: undefined },
    );
    expect(legacy.status).toBe(200);
  });
});

// ---- consent page ----

describe('OAuth consent page', () => {
  async function pendingRequest(extra: Record<string, string> = {}, metadata: Record<string, unknown> = {}) {
    const clientId = await registerClient(metadata);
    const { challenge } = await pkce();
    return authorizeUrl({ client_id: clientId, code_challenge: challenge, code_challenge_method: 'S256', ...extra });
  }

  it('cannot be framed or cached, takes the secret by POST only and escapes client metadata', async () => {
    const url = await pendingRequest({}, { client_name: '<script>alert(1)</script>' });
    const page = await openConsent(url);
    expect(page.response.headers.get('X-Frame-Options')).toBe('DENY');
    expect(page.response.headers.get('Content-Security-Policy')).toContain("frame-ancestors 'none'");
    expect(page.response.headers.get('Content-Security-Policy')).toContain("default-src 'none'");
    expect(page.response.headers.get('Cache-Control')).toContain('no-store');
    expect(page.response.headers.get('Access-Control-Allow-Origin')).toBeNull();
    expect(page.html).toContain('<form method="post">');
    expect(page.html).toContain('type="password" id="connection" name="connection"');
    expect(page.html).not.toContain('<script>');
    expect(page.html).toContain('&#60;script&#62;');
    expect(page.html).toContain('client.example'); // where access goes
  });

  it('shows where access goes in its own card above the form, and a short client name with no control or bidi characters', async () => {
    const sneaky = `Claude\u202E\u2066 Official\u200B\u0007${'x'.repeat(300)}`;
    const url = await pendingRequest({}, { client_name: sneaky });
    const { html } = await openConsent(url);
    for (const char of ['\u202E', '\u2066', '\u200B', '\u0007']) expect(html).not.toContain(char);
    const shown = /<h1>Allow (.*) to use your Forma plan\?<\/h1>/.exec(html)?.[1] ?? '';
    expect(shown.startsWith('Claude Officialxxx')).toBe(true);
    expect(shown.endsWith('…')).toBe(true);
    expect(Array.from(shown).length).toBeLessThanOrEqual(60);
    expect(html).not.toContain('x'.repeat(100)); // not in the <title> either

    const card = html.indexOf('class="card dest"');
    expect(card).toBeGreaterThan(html.indexOf('<h1>'));
    expect(card).toBeLessThan(html.indexOf('<form'));
    expect(html.slice(card, html.indexOf('</div></div>', card) + 6)).toContain('<div class="host">client.example</div>');
  });

  it('cleans and shortens client names for display', () => {
    expect(displayClientName('  Claude \n\t Code  ')).toBe('Claude Code');
    expect(displayClientName('\u202E\u2069\u200F')).toBe('An unnamed app');
    expect(displayClientName('a'.repeat(60))).toBe('a'.repeat(60));
    expect(displayClientName('a'.repeat(61))).toBe(`${'a'.repeat(59)}…`);
    // Counts characters, not UTF-16 units, so a surrogate pair is never cut in half.
    expect(displayClientName('💪'.repeat(80))).toBe(`${'💪'.repeat(59)}…`);
  });

  for (const auth of ['none', 'client_secret_basic']) {
    it(`requires S256 PKCE from every client (${auth}): otherwise invalid_request goes back to it`, async () => {
      const clientId = await registerClient({ token_endpoint_auth_method: auth });
      const { challenge } = await pkce();
      const variants: Array<Record<string, string>> = [{}, { code_challenge: challenge, code_challenge_method: 'plain' }];
      for (const params of variants) {
        const res = await workerFetch(authorizeUrl({ client_id: clientId, ...params }));
        expect(res.status).toBe(302);
        const location = new URL(res.headers.get('Location')!);
        expect(location.origin + location.pathname).toBe(REDIRECT_URI);
        expect(location.searchParams.get('error')).toBe('invalid_request');
        expect(location.searchParams.get('code')).toBeNull();
      }
    });
  }

  it('never redirects to an unknown client or an unregistered redirect URI', async () => {
    const { challenge } = await pkce();
    const unknown = await workerFetch(authorizeUrl({ client_id: 'nope', code_challenge: challenge, code_challenge_method: 'S256' }));
    expect(unknown.status).toBe(400);
    expect(unknown.headers.get('Location')).toBeNull();

    const clientId = await registerClient();
    const url = new URL(authorizeUrl({ client_id: clientId, code_challenge: challenge, code_challenge_method: 'S256' }));
    url.searchParams.set('redirect_uri', 'https://evil.example/callback');
    const wrongRedirect = await workerFetch(url.toString());
    expect(wrongRedirect.status).toBe(400);
    expect(wrongRedirect.headers.get('Location')).toBeNull();
  });

  it('rejects anything but a live connection of this server, and lets the user retry on a fresh handle', async () => {
    const { deviceSecret, token } = await connection();
    const revoked = await createToken(deviceSecret, ['read'], 'Old');
    await api(`/v1/tokens/${revoked.id}`, deviceSecret, 'DELETE');

    const url = await pendingRequest();
    const first = await openConsent(url);
    let page: Pick<ConsentPage, 'handle' | 'cookie'> = first;
    const alerts = new Map<string, string>();
    const attempts: Array<[string, string]> = [
      ['', 'Paste the connection URL'],
      [deviceSecret, 'Paste the connection URL'],
      ['wp_doesnotexist', NOT_ACTIVE],
      [`${BASE}/mcp/wp_doesnotexist`, NOT_ACTIVE],
      [revoked.token, NOT_ACTIVE],
    ];
    for (const [pasted, message] of attempts) {
      const res = await submitConsent(url, page, { decision: 'approve', connection: pasted });
      expect(res.status).toBe(400);
      expect(res.headers.get('Location')).toBeNull();
      const html = await res.text();
      expect(html).toContain(message);
      expect(html).not.toContain(pasted || '\u0000'); // the secret is not echoed back
      alerts.set(pasted, /role="alert">([^<]*)</.exec(html)?.[1] ?? '');
      // Each attempt used up its handle; the page comes back with a new one.
      const next = retryPage(res, html);
      expect(next.handle).not.toBe(page.handle);
      page = next;
    }
    // Unknown and revoked connections read the same, so the page does not tell them apart.
    expect(alerts.get(revoked.token)).toBe(alerts.get('wp_doesnotexist'));
    // A used handle cannot be replayed, even with the right connection.
    expect((await submitConsent(url, first, { decision: 'approve', connection: token })).status).toBe(400);

    // The latest handle works with the right connection; the bare token is accepted too.
    const ok = await submitConsent(url, page, { decision: 'approve', connection: ` ${token} ` });
    expect(ok.status).toBe(302);
    expect(new URL(ok.headers.get('Location')!).searchParams.get('code')).toBeTruthy();
    // And it is single use.
    expect((await submitConsent(url, page, { decision: 'approve', connection: token })).status).toBe(400);
  });

  it('checks the handle and its cookie before it looks up the pasted connection', async () => {
    const { deviceSecret, mcpUrl } = await connection();
    const revoked = await createToken(deviceSecret, ['read'], 'Old');
    await api(`/v1/tokens/${revoked.id}`, deviceSecret, 'DELETE');
    const url = await pendingRequest();
    const page = await openConsent(url);

    const queries: string[] = [];
    testEnv = { DB: spyBinding(env.DB, ['prepare'], queries) };
    for (const forged of [{ handle: page.handle, cookie: '' }, { handle: 'forged', cookie: page.cookie }]) {
      const res = await submitConsent(url, forged, { decision: 'approve', connection: revoked.token });
      expect(res.status).toBe(400);
      const html = await res.text();
      expect(html).toContain('This sign-in link is not valid');
      expect(html).not.toContain(NOT_ACTIVE);
    }
    expect(queries).toEqual([]);

    // The forged posts did not use up the real page.
    const ok = await submitConsent(url, page, { decision: 'approve', connection: mcpUrl });
    expect(ok.status).toBe(302);
    expect(queries.some((sql) => sql.includes('api_tokens'))).toBe(true);
  });

  it('Deny sends access_denied back to the client with its state', async () => {
    const url = await pendingRequest();
    const page = await openConsent(url);
    const res = await submitConsent(url, page, { decision: 'deny' });
    expect(res.status).toBe(302);
    const location = new URL(res.headers.get('Location')!);
    expect(location.searchParams.get('error')).toBe('access_denied');
    expect(location.searchParams.get('state')).toBe('st-1');
    expect(location.searchParams.get('code')).toBeNull();
  });

  it('refuses cross-site posts and posts from another browser (no consent cookie)', async () => {
    const { mcpUrl } = await connection();
    const url = await pendingRequest();
    const page = await openConsent(url);
    const crossSite = await submitConsent(url, page, { decision: 'approve', connection: mcpUrl }, {
      Origin: 'https://evil.example',
      'Sec-Fetch-Site': 'cross-site',
    });
    expect(crossSite.status).toBe(403);
    const otherBrowser = await submitConsent(url, { handle: page.handle, cookie: '' }, { decision: 'approve', connection: mcpUrl });
    expect(otherBrowser.status).toBe(400);
    expect(otherBrowser.headers.get('Location')).toBeNull();
  });
});

// ---- tokens: scopes, expiry, refresh, revocation ----

describe('OAuth tokens', () => {
  it('rejects unknown and expired access tokens with a 401 challenge; refresh issues a working one', async () => {
    const { userId, mcpUrl } = await connection();
    const { access_token, refresh_token, clientId } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);

    for (const bad of ['not-a-token', `${userId}:grant:secret`, `${access_token}x`]) {
      const res = await mcpPost(bad, 'ping');
      expect(res.status).toBe(401);
      expect(res.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');
    }

    await expireAccessTokens(userId);
    const expired = await mcpPost(access_token, 'ping');
    expect(expired.status).toBe(401);
    expect(expired.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');

    const refreshed = await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId });
    expect(refreshed.status).toBe(200);
    const next = (await refreshed.json()) as { access_token: string };
    expect(next.access_token).not.toBe(access_token);
    expect((await mcpPost(next.access_token, 'ping')).status).toBe(200);
  });

  it('the token endpoint checks the PKCE verifier and the redirect URI', async () => {
    const { mcpUrl } = await connection();
    const { clientId, verifier, code } = await authorizeCode(mcpUrl, {
      metadata: { redirect_uris: [REDIRECT_URI, 'https://client.example/other'] },
    });
    const refused: Array<[Record<string, string>, string]> = [
      [{ code_verifier: (await pkce()).verifier }, 'invalid_grant'],
      [{ code_verifier: '' }, 'invalid_request'],
      [{ redirect_uri: 'https://client.example/other' }, 'invalid_grant'], // registered, but not the one authorized
      [{ redirect_uri: 'https://evil.example/callback' }, 'invalid_grant'],
    ];
    for (const [extra, error] of refused) {
      const res = await exchangeCode(clientId, code, verifier, extra);
      expect(res.status, JSON.stringify(extra)).toBe(400);
      const body = (await res.json()) as { error: string; access_token?: string };
      expect(body.error).toBe(error);
      expect(body.access_token).toBeUndefined();
    }
    expect((await exchangeCode(clientId, code, verifier)).status).toBe(200);
  });

  it('an authorization code is single use: replaying it fails and revokes what it issued', async () => {
    const { mcpUrl } = await connection();
    const { clientId, verifier, code } = await authorizeCode(mcpUrl);
    const first = await exchangeCode(clientId, code, verifier);
    expect(first.status).toBe(200);
    const { access_token, refresh_token } = (await first.json()) as Tokens;
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);

    const replay = await exchangeCode(clientId, code, verifier);
    expect(replay.status).toBe(400);
    expect(((await replay.json()) as { error: string }).error).toBe('invalid_grant');
    expect((await mcpPost(access_token, 'ping')).status).toBe(401);
    expect((await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId })).status).toBe(400);
  });

  it('an authorization code expires after 10 minutes; a grant after 14 days without a refresh', async () => {
    const { userId, mcpUrl } = await connection();
    const { clientId, verifier, code } = await authorizeCode(mcpUrl);
    const codeLeft = await kvSecondsLeft(`grant:${userId}:`);
    expect(codeLeft).toBeGreaterThan(9 * 60);
    expect(codeLeft).toBeLessThanOrEqual(10 * 60);

    const res = await exchangeCode(clientId, code, verifier);
    expect(res.status).toBe(200);
    const { refresh_token } = (await res.json()) as Tokens;
    const fourteenDays = 14 * 24 * 60 * 60;
    expect(Math.abs((await kvSecondsLeft(`grant:${userId}:`)) - fourteenDays)).toBeLessThan(60);
    // Each refresh moves the expiry to 14 days after it.
    expect((await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId })).status).toBe(200);
    expect(Math.abs((await kvSecondsLeft(`grant:${userId}:`)) - fourteenDays)).toBeLessThan(60);

    // An expired code is one KV no longer holds.
    const late = await authorizeCode(mcpUrl);
    const { keys } = await env.OAUTH_KV.list({ prefix: `grant:${userId}:` });
    for (const { name } of keys) {
      const grant = (await env.OAUTH_KV.get(name, 'json')) as { authCodeId?: string };
      if (grant.authCodeId) await env.OAUTH_KV.delete(name);
    }
    const expired = await exchangeCode(late.clientId, late.code, late.verifier);
    expect(expired.status).toBe(400);
    expect(((await expired.json()) as { error: string }).error).toBe('invalid_grant');
  });

  it('rotates refresh tokens; the previous one is still accepted (library limitation), and Revoke ends them all', async () => {
    const { deviceSecret, id: tokenId, mcpUrl } = await connection();
    const { clientId, refresh_token: r1 } = await oauthLogin(mcpUrl);
    const refresh = (refresh_token: string) => tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId });
    const rotate = async (refresh_token: string) => {
      const res = await refresh(refresh_token);
      expect(res.status).toBe(200);
      const next = (await res.json()) as Tokens;
      expect(next.refresh_token).not.toBe(refresh_token);
      return next;
    };
    const t2 = await rotate(r1);
    const t3 = await rotate(t2.refresh_token);
    // Two generations back is refused.
    const stale = await refresh(r1);
    expect(stale.status).toBe(400);
    expect(((await stale.json()) as { error: string }).error).toBe('invalid_grant');

    // Known limitation of @cloudflare/workers-oauth-provider 1.4.x: the previous refresh
    // token is accepted again, and the reuse neither fails nor revokes the grant. That is
    // why grants idle out after 14 days (oauth.ts). If this starts failing after an
    // upgrade, replay detection landed: update docs/spec/MVP.md §4.4.1.
    const replayed = await rotate(t2.refresh_token);

    // Revoke in the app is the kill switch: every refresh and access token stops.
    expect((await api(`/v1/tokens/${tokenId}`, deviceSecret, 'DELETE')).status).toBe(204);
    for (const refresh_token of [t3.refresh_token, replayed.refresh_token]) {
      expect((await refresh(refresh_token)).status).toBe(400);
    }
    for (const access_token of [t3.access_token, replayed.access_token]) {
      expect((await mcpPost(access_token, 'ping')).status).toBe(401);
    }
  });

  it('a revoked connection ends OAuth access at once and refresh is refused', async () => {
    const { userId, id: tokenId, mcpUrl } = await connection();
    const { access_token, refresh_token, clientId } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);

    // Revoke in D1 only, to prove the per-request check alone ends access.
    await env.DB.prepare('UPDATE api_tokens SET revoked_at = ? WHERE id = ?').bind(new Date().toISOString(), tokenId).run();
    const res = await mcpPost(access_token, 'ping');
    expect(res.status).toBe(401);
    expect(res.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');
    expect(res.headers.get('WWW-Authenticate')).toContain('resource_metadata=');

    const refreshed = await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId });
    expect(refreshed.status).toBe(400);
    expect(((await refreshed.json()) as any).error).toBe('invalid_grant');
    expect(userId).toBeTruthy();
  });

  it('revoking in the app or deleting the account also removes the grants from KV', async () => {
    const { userId, deviceSecret, id: tokenId, mcpUrl } = await connection();
    const other = await createToken(deviceSecret, ['read'], 'ChatGPT');
    await oauthLogin(mcpUrl);
    const kept = await oauthLogin(other.mcpUrl);
    const grants = async () => (await env.OAUTH_KV.list({ prefix: `grant:${userId}:` })).keys.length;
    expect(await grants()).toBe(2);

    expect((await api(`/v1/tokens/${tokenId}`, deviceSecret, 'DELETE')).status).toBe(204);
    expect(await grants()).toBe(1);
    expect((await mcpPost(kept.access_token, 'ping')).status).toBe(200);

    expect((await api('/v1/account', deviceSecret, 'DELETE')).status).toBe(204);
    expect(await grants()).toBe(0);
    expect((await mcpPost(kept.access_token, 'ping')).status).toBe(401);
  });

  it('revoking all connections in the app removes every grant and ends access', async () => {
    const { userId, deviceSecret, mcpUrl } = await connection();
    const other = await createToken(deviceSecret, ['read'], 'ChatGPT');
    const logins = [await oauthLogin(mcpUrl), await oauthLogin(other.mcpUrl)];
    const grants = async () => (await env.OAUTH_KV.list({ prefix: `grant:${userId}:` })).keys.length;
    expect(await grants()).toBe(2);

    expect((await api('/v1/tokens', deviceSecret, 'DELETE')).status).toBe(204);
    expect(await grants()).toBe(0);
    for (const { access_token, refresh_token, clientId } of logins) {
      expect((await mcpPost(access_token, 'ping')).status).toBe(401);
      expect((await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId })).status).toBe(400);
    }
  });

  it("is limited by the connection's read/write setting in the app, live", async () => {
    const { deviceSecret, id: tokenId, mcpUrl } = await connection(['read', 'write']);
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT)).isError).toBeFalsy();

    await api(`/v1/tokens/${tokenId}`, deviceSecret, 'PATCH', { scopes: ['read'] });
    const blocked = await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT);
    expect(blocked.isError).toBe(true);
    expect(toolText(blocked)).toContain('read-only');
    expect((await oauthTool(access_token, 'get_plan')).isError).toBeFalsy();

    await api(`/v1/tokens/${tokenId}`, deviceSecret, 'PATCH', { scopes: ['read', 'write'] });
    const again = await oauthTool(access_token, 'update_exercise', { ...UPDATE_SQUAT, changes: { reps: 2 } });
    expect(toolJson(again)).toMatchObject({ version: 3 });
  });

  it('a client that asked only for read cannot write, even on a read-write connection', async () => {
    const { mcpUrl } = await connection(['read', 'write']);
    const { access_token, scope } = await oauthLogin(mcpUrl, 'read');
    expect(scope).toBe('read');
    expect((await oauthTool(access_token, 'get_plan')).isError).toBeFalsy();
    expect((await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT)).isError).toBe(true);
  });

  it('counts OAuth calls against the per-connection rate limit, keyed by connection id', async () => {
    const { id: tokenId, mcpUrl } = await connection();
    const { access_token } = await oauthLogin(mcpUrl);
    const keys: string[] = [];
    let calls = 0;
    const limiter: Limiter = {
      async limit({ key }) {
        keys.push(key);
        return { success: ++calls <= 1 };
      },
    };
    testEnv = { MCP_TOKEN_LIMITER: limiter } as Partial<Cloudflare.Env>;
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);
    const limited = await mcpPost(access_token, 'ping');
    expect(limited.status).toBe(429);
    expect(limited.headers.get('Retry-After')).toBe('60');
    expect(keys).toEqual([`mcp-token:${tokenId}`, `mcp-token:${tokenId}`]);
  });

  it('does not accept an OAuth access token on /v1 or a device secret on /mcp', async () => {
    const { deviceSecret, mcpUrl } = await connection();
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await api('/v1/plan', access_token)).status).toBe(401);
    expect((await mcpPost(deviceSecret, 'ping')).status).toBe(401);
  });
});

// ---- per-IP rate limits on the OAuth endpoints ----

describe('OAuth rate limits (per IP, before any KV or D1 work)', () => {
  const asLimiters = (limiters: Record<string, Limiter>) => limiters as Partial<Cloudflare.Env>;

  it('limits dynamic client registration and stores nothing when limited', async () => {
    const limiter = fakeLimiter(1);
    testEnv = asLimiters({ REGISTER_LIMITER: limiter });
    const registerFrom = (ip: string) =>
      workerFetch(`${BASE}/oauth/register`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'CF-Connecting-IP': ip },
        body: JSON.stringify({ client_name: 'Test AI', redirect_uris: [REDIRECT_URI], token_endpoint_auth_method: 'none' }),
      });
    expect((await registerFrom('1.1.1.1')).status).toBe(201);
    const clients = async () => (await env.OAUTH_KV.list({ prefix: 'client:' })).keys.length;
    const before = await clients();
    const limited = await registerFrom('1.1.1.1');
    expect(limited.status).toBe(429);
    expect(limited.headers.get('Retry-After')).toBe('60');
    expect(await clients()).toBe(before);
    expect((await registerFrom('2.2.2.2')).status).toBe(201);
    expect(limiter.keys).toEqual(['oauth-register:1.1.1.1', 'oauth-register:1.1.1.1', 'oauth-register:2.2.2.2']);
  });

  it('holds consent posts to the tight budget, before the handle is used up', async () => {
    const { mcpUrl } = await connection();
    const clientId = await registerClient();
    const { challenge } = await pkce();
    const url = authorizeUrl({ client_id: clientId, code_challenge: challenge, code_challenge_method: 'S256' });
    const tight = fakeLimiter(0);
    const general = fakeLimiter(100);
    testEnv = asLimiters({ REGISTER_LIMITER: tight, MCP_IP_LIMITER: general });

    const page = await openConsent(url, IP); // opening the page uses the general OAuth budget
    expect(general.keys).toEqual(['oauth-ip:1.1.1.1']);
    const limited = await submitConsent(url, page, { decision: 'approve', connection: mcpUrl }, IP);
    expect(limited.status).toBe(429);
    expect(limited.headers.get('Retry-After')).toBe('60');
    expect(limited.headers.get('Content-Type')).toContain('text/html');
    expect(limited.headers.get('X-Frame-Options')).toBe('DENY');
    expect(await limited.text()).toContain('Too many attempts');
    expect(tight.keys).toEqual(['oauth-consent:1.1.1.1']);

    testEnv = {};
    expect((await submitConsent(url, page, { decision: 'approve', connection: mcpUrl }, IP)).status).toBe(302);
  });

  it('limits the token endpoint', async () => {
    const limiter = fakeLimiter(0);
    testEnv = asLimiters({ MCP_IP_LIMITER: limiter });
    const res = await workerFetch(`${BASE}/oauth/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...IP },
      body: new URLSearchParams({ grant_type: 'refresh_token', refresh_token: 'a:b:c', client_id: 'x' }).toString(),
    });
    expect(res.status).toBe(429);
    expect(res.headers.get('Retry-After')).toBe('60');
    expect(limiter.keys).toEqual(['oauth-ip:1.1.1.1']);
  });

  it('limits /mcp before an OAuth token is looked up in KV, counting each request once', async () => {
    const { mcpUrl } = await connection();
    const { access_token } = await oauthLogin(mcpUrl);
    const kvReads: string[] = [];
    const OAUTH_KV = spyBinding(env.OAUTH_KV, ['get', 'getWithMetadata', 'list'], kvReads);

    testEnv = { OAUTH_KV, ...asLimiters({ MCP_IP_LIMITER: fakeLimiter(0) }) };
    for (const token of ['not-a-token', 'user:grant:secret', access_token]) {
      expect((await mcpPost(token, 'ping', {}, IP)).status).toBe(429);
    }
    expect(kvReads).toEqual([]);

    const limiter = fakeLimiter(1);
    testEnv = { OAUTH_KV, ...asLimiters({ MCP_IP_LIMITER: limiter }) };
    expect((await mcpPost(access_token, 'ping', {}, IP)).status).toBe(200);
    expect(limiter.keys).toEqual(['mcp-ip:1.1.1.1']);
    expect(kvReads.length).toBeGreaterThan(0);
  });
});

// ---- deprecated token URLs ----

describe('deprecated /mcp/<token> URLs (MCP_LEGACY_TOKEN_URLS)', () => {
  const ping = (url: string, envOverride: Partial<Cloudflare.Env> = {}, headers: Record<string, string> = {}) =>
    send(
      new Request(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream', ...headers },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
      }),
      envOverride,
    );

  function captureLogs() {
    const lines: string[] = [];
    for (const level of ['log', 'info', 'warn', 'error', 'debug'] as const) {
      vi.spyOn(console, level).mockImplementation((...args: unknown[]) => {
        lines.push(args.map(String).join(' '));
      });
    }
    return lines;
  }

  it('work by default and log a deprecation notice that names the connection, never the token', async () => {
    const { token, id, mcpUrl } = await connection();
    expect(mcpUrl).toBe(`${BASE}/mcp/${token}`);
    const logs = captureLogs();
    expect((await ping(mcpUrl)).status).toBe(200);
    expect(logs.some((l) => l.includes('Deprecated MCP token URL') && l.includes(id))).toBe(true);
    for (const line of logs) expect(line).not.toContain(token);
  });

  it('do not log the token when it is unknown or revoked either', async () => {
    const { token, id, deviceSecret } = await connection();
    await api(`/v1/tokens/${id}`, deviceSecret, 'DELETE');
    const logs = captureLogs();
    expect((await ping(`${BASE}/mcp/${token}`)).status).toBe(403);
    expect((await ping(`${BASE}/mcp/wp_unknown_secret`)).status).toBe(401);
    for (const line of logs) {
      expect(line).not.toContain(token);
      expect(line).not.toContain('wp_unknown_secret');
    }
  });

  for (const off of ['false', '0', 'off']) {
    it(`return 410 without authenticating when the flag is "${off}"`, async () => {
      const { token, deviceSecret } = await connection();
      const logs = captureLogs();
      const res = await ping(`${BASE}/mcp/${token}`, { MCP_LEGACY_TOKEN_URLS: off });
      expect(res.status).toBe(410);
      const body = (await res.json()) as { error: string };
      expect(body.error).toContain(`${BASE}/mcp`);
      expect(body.error).not.toContain(token);
      for (const line of logs) expect(line).not.toContain(token);
      const [listed] = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
      expect(listed.lastUsedAt).toBeNull();

      // A token in the Authorization header is not in a URL, so it keeps working.
      expect((await ping(`${BASE}/mcp`, { MCP_LEGACY_TOKEN_URLS: off }, { Authorization: `Bearer ${token}` })).status).toBe(200);
    });
  }

  it('still hand out the connection URL with the flag off, so a new connection can be linked by OAuth', async () => {
    testEnv = { MCP_LEGACY_TOKEN_URLS: 'false' };
    const { deviceSecret } = await register();
    const res = await workerFetch(`${BASE}/v1/tokens`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${deviceSecret}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ clientName: 'Claude', scopes: ['read'] }),
    });
    expect(res.status).toBe(201);
    const created = (await res.json()) as { token: string; mcpUrl: string; connectorUrl: string };
    expect(created.connectorUrl).toBe(`${BASE}/mcp`);
    expect(created.mcpUrl).toBe(`${BASE}/mcp/${created.token}`);

    // The server no longer serves MCP on it, but the consent page takes it.
    expect((await mcpPost(null, 'ping')).status).toBe(401);
    const asConnector = await workerFetch(created.mcpUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
    });
    expect(asConnector.status).toBe(410);
    const { access_token } = await oauthLogin(created.mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);
  });

  it('can still be pasted on the consent page once the flag is off, to link an existing connection', async () => {
    const { mcpUrl } = await connection(); // handed out while the flag was on
    expect(mcpUrl).toContain('/mcp/wp_');
    testEnv = { MCP_LEGACY_TOKEN_URLS: 'false' };
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);
  });
});
