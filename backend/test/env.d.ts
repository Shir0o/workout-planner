declare namespace Cloudflare {
  interface Env {
    DB: D1Database;
    OAUTH_KV: KVNamespace;
    MCP_LEGACY_TOKEN_URLS?: string;
    TEST_MIGRATIONS: import('cloudflare:test').D1Migration[];
  }
}
