import { TokenAuthContext } from './models.js';

/**
 * Verifies the incoming Bearer token from the Authorization header against Cloudflare D1.
 * Matches Screen 5c (Settings → Connect AI) requirements.
 */
export async function authenticateMcpRequest(
  request: Request,
  db: D1Database,
  expectedUserId: string
): Promise<TokenAuthContext> {
  const authHeader = request.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw new Response(
      JSON.stringify({ error: 'Missing or malformed Authorization header. Expected Bearer token.' }),
      { status: 401, headers: { 'Content-Type': 'application/json' } }
    );
  }

  const token = authHeader.substring(7).trim();
  const tokenHash = await hashToken(token);

  if (!db) {
    // Development fallback mock
    return {
      userId: expectedUserId,
      clientName: 'DevClient',
      scopes: ['read', 'write'],
    };
  }

  const row = await db
    .prepare(
      `SELECT user_id, client_name, scopes, is_revoked 
       FROM api_tokens 
       WHERE token_hash = ? AND user_id = ?`
    )
    .bind(tokenHash, expectedUserId)
    .first<{
      user_id: string;
      client_name: string;
      scopes: string;
      is_revoked: number;
    }>();

  if (!row || row.is_revoked === 1) {
    throw new Response(
      JSON.stringify({ error: 'Unauthorized: Invalid, expired, or revoked token' }),
      { status: 403, headers: { 'Content-Type': 'application/json' } }
    );
  }

  // Asynchronously record last usage timestamp
  db.prepare('UPDATE api_tokens SET last_used_at = CURRENT_TIMESTAMP WHERE token_hash = ?')
    .bind(tokenHash)
    .run();

  const scopes = JSON.parse(row.scopes) as ('read' | 'write')[];

  return {
    userId: row.user_id,
    clientName: row.client_name,
    scopes,
  };
}

async function hashToken(token: string): Promise<string> {
  const encoder = new TextEncoder();
  const data = encoder.encode(token);
  const hashBuffer = await crypto.subtle.digest('SHA-256', data);
  const hashArray = Array.from(new Uint8Array(hashBuffer));
  return hashArray.map((b) => b.toString(16).padStart(2, '0')).join('');
}
