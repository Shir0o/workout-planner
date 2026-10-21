export interface Env {
  DB: D1Database;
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
