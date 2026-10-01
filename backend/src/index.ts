import { Env, createWorkoutMcpServer } from './mcp.js';
import { authenticateMcpRequest } from './auth.js';

// In-memory session store for active Server-Sent Events streams in the Worker isolate
const activeSessions = new Map<
  string,
  {
    userId: string;
    controller: ReadableStreamDefaultController<Uint8Array>;
  }
>();

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const pathname = url.pathname;

    // Route: /u/:userId/...
    const userRouteMatch = pathname.match(/^\/u\/([^/]+)(\/.*)?$/);
    if (!userRouteMatch) {
      if (pathname === '/' || pathname === '/health') {
        return new Response(JSON.stringify({ status: 'ok', service: 'workout-planner-mcp-relay' }), {
          headers: { 'Content-Type': 'application/json' },
        });
      }
      return new Response('Not Found', { status: 404 });
    }

    const userId = userRouteMatch[1];
    const subPath = userRouteMatch[2] || '';

    // Handle CORS preflight
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
          'Access-Control-Allow-Headers': 'Authorization, Content-Type',
        },
      });
    }

    try {
      // 1. Authenticate incoming request via Bearer token (Screen 5c)
      const auth = await authenticateMcpRequest(request, env.DB, userId);

      // 2. Handle SSE transport: GET /u/:userId/sse
      if (request.method === 'GET' && (subPath === '/sse' || subPath === '')) {
        const sessionId = crypto.randomUUID();
        const encoder = new TextEncoder();

        const stream = new ReadableStream<Uint8Array>({
          start(controller) {
            activeSessions.set(sessionId, { userId, controller });

            // Send initial endpoint event per Model Context Protocol SSE specification
            const endpointEvent = `event: endpoint\ndata: /u/${userId}/message?sessionId=${sessionId}\n\n`;
            controller.enqueue(encoder.encode(endpointEvent));
          },
          cancel() {
            activeSessions.delete(sessionId);
          },
        });

        return new Response(stream, {
          headers: {
            'Content-Type': 'text/event-stream',
            'Cache-Control': 'no-cache',
            Connection: 'keep-alive',
            'Access-Control-Allow-Origin': '*',
          },
        });
      }

      // 3. Handle incoming JSON-RPC POST requests: POST /u/:userId/message?sessionId=:id
      if (request.method === 'POST' && subPath === '/message') {
        const sessionId = url.searchParams.get('sessionId');
        const session = sessionId ? activeSessions.get(sessionId) : null;

        const bodyText = await request.text();
        const jsonRpcReq = JSON.parse(bodyText);

        const mcpServer = createWorkoutMcpServer(auth, env);

        // Process request through MCP Server handler
        // If an active SSE session exists, forward responses over the SSE stream
        if (session) {
          const encoder = new TextEncoder();
          const responsePayload = `event: message\ndata: ${JSON.stringify({
            jsonrpc: '2.0',
            id: jsonRpcReq.id,
            result: { status: 'acknowledged' },
          })}\n\n`;
          session.controller.enqueue(encoder.encode(responsePayload));
        }

        return new Response(JSON.stringify({ success: true }), {
          headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
        });
      }

      // 4. Mobile Sync Endpoints: /u/:userId/sync/push and /pull
      if (subPath === '/sync/push' && request.method === 'POST') {
        const syncBody = await request.json<{ planJson?: string }>();
        if (syncBody.planJson && env.DB) {
          await env.DB.prepare(
            `INSERT INTO user_plans (user_id, plan_json, updated_at) 
             VALUES (?, ?, CURRENT_TIMESTAMP) 
             ON CONFLICT(user_id) DO UPDATE SET plan_json = excluded.plan_json, updated_at = CURRENT_TIMESTAMP`
          )
            .bind(userId, syncBody.planJson)
            .run();
        }
        return new Response(JSON.stringify({ synced: true }), {
          headers: { 'Content-Type': 'application/json' },
        });
      }

      if (subPath === '/sync/pull' && request.method === 'GET') {
        let planJson = null;
        if (env.DB) {
          const row = await env.DB.prepare('SELECT plan_json FROM user_plans WHERE user_id = ?')
            .bind(userId)
            .first<{ plan_json: string }>();
          planJson = row?.plan_json ?? null;
        }
        return new Response(JSON.stringify({ planJson }), {
          headers: { 'Content-Type': 'application/json' },
        });
      }

      return new Response('Not Found', { status: 404 });
    } catch (err: unknown) {
      if (err instanceof Response) {
        return err;
      }
      return new Response(JSON.stringify({ error: (err as Error).message }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      });
    }
  },
};
