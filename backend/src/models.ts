import type { Limiter } from './ratelimit.js';

export interface Env {
  DB: D1Database;
  /** Apple app-specific shared secret for verifyReceipt. Unset disables iOS purchases. */
  APPLE_SHARED_SECRET?: string;
  /** Play Developer service account JSON. Unset disables Android purchases. */
  GOOGLE_SERVICE_ACCOUNT_JSON?: string;
  ANDROID_PACKAGE_NAME?: string;
  /** Rate-limit bindings (wrangler `ratelimits`). Unset disables the limit. */
  REGISTER_LIMITER?: Limiter;
  MCP_IP_LIMITER?: Limiter;
  MCP_TOKEN_LIMITER?: Limiter;
  /**
   * KV namespace for OAuth clients, grants and tokens (`@cloudflare/workers-oauth-provider`).
   * Unset disables OAuth sign-in (fail closed); legacy token URLs keep working.
   */
  OAUTH_KV?: KVNamespace;
  /**
   * Transition flag for the deprecated `/mcp/<token>` URLs (docs/spec/MVP.md D1).
   * On unless set to "false", "0" or "off".
   */
  MCP_LEGACY_TOKEN_URLS?: string;
}

export type Scope = 'read' | 'write';

/** Caller of the `/v1/*` app API, identified by a device secret. */
export interface DeviceContext {
  userId: string;
}

/** Caller of `/mcp`, identified by a per-AI token. */
export interface AiTokenContext {
  userId: string;
  tokenId: string;
  clientName: string;
  scopes: Scope[];
}

export interface SuggestSwapInput {
  currentExercise: string;
  proposedExercise: string;
  weekOfBlock: number;
  reason?: string;
}

export interface SuggestSwapResponse {
  allowed: boolean;
  isMicroVariation: boolean;
  guardrailTriggered?: string;
  recommendation: string;
  suggestedMeta?: string;
  restTargetSeconds?: number;
}
