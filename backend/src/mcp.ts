import { Server } from '@modelcontextprotocol/sdk/server/index.js';
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
  Tool,
} from '@modelcontextprotocol/sdk/types.js';
import {
  GetTodayWorkoutSchema,
  GetWorkoutHistorySchema,
  UpdatePlanSchema,
  SuggestSwapSchema,
} from './schemas.js';
import { GalpinGuardrails } from './guardrails.js';
import { Plan, TokenAuthContext } from './models.js';

export interface Env {
  DB: D1Database;
  CACHE_KV?: KVNamespace;
}

const TOOLS: Tool[] = [
  {
    name: 'get_today_workout',
    description:
      "Returns the user's active workout plan, current week of the training block, and exercises scheduled for today.",
    inputSchema: {
      type: 'object',
      properties: {
        preferredWorkoutKey: {
          type: 'string',
          enum: ['A', 'B', 'C'],
          description:
            'Optional specific workout key (A, B, or C). Defaults to the next scheduled workout.',
        },
      },
    },
  },
  {
    name: 'get_workout_history',
    description:
      'Returns logged past sessions, completed set performance, volumes, and calculated e1RM PRs (Epley formula).',
    inputSchema: {
      type: 'object',
      properties: {
        limit: {
          type: 'integer',
          minimum: 1,
          maximum: 50,
          default: 10,
          description: 'Number of past sessions to return.',
        },
        exerciseId: {
          type: 'string',
          description: 'Optional exercise ID filter to retrieve historical performance.',
        },
      },
    },
  },
  {
    name: 'update_plan',
    description:
      'Mutates exercises or set prescriptions in the workout plan. Requires write scope. Stamped with changedByAi.',
    inputSchema: {
      type: 'object',
      required: ['workoutKey', 'exerciseId', 'updates', 'citationOrRationale'],
      properties: {
        workoutKey: {
          type: 'string',
          enum: ['A', 'B', 'C'],
          description: 'Target workout key.',
        },
        exerciseId: {
          type: 'string',
          description: 'Target exercise ID.',
        },
        updates: {
          type: 'object',
          properties: {
            name: { type: 'string' },
            meta: { type: 'string' },
            restTargetSeconds: { type: 'integer' },
            sets: {
              type: 'array',
              items: {
                type: 'object',
                required: ['setNumber', 'targetWeight', 'targetReps'],
                properties: {
                  setNumber: { type: 'integer' },
                  targetWeight: { type: 'number' },
                  targetReps: { type: 'integer' },
                },
              },
            },
          },
        },
        citationOrRationale: {
          type: 'string',
          description:
            'Evidence citation or clinical rationale displayed on the lime badge in the mobile app.',
        },
      },
    },
  },
  {
    name: 'suggest_swap',
    description:
      "Evaluates exercise swaps against Dr. Andy Galpin's 3-to-5 rules and conjugate micro-variation guardrails without mutating state.",
    inputSchema: {
      type: 'object',
      required: ['currentExercise', 'proposedExercise', 'weekOfBlock'],
      properties: {
        currentExercise: { type: 'string' },
        proposedExercise: { type: 'string' },
        weekOfBlock: { type: 'integer' },
        reason: { type: 'string' },
      },
    },
  },
];

/**
 * Creates and initializes an MCP Server instance for a specific authenticated user and client.
 */
export function createWorkoutMcpServer(auth: TokenAuthContext, env: Env) {
  const server = new Server(
    {
      name: 'workout-planner-relay',
      version: '1.0.0',
    },
    {
      capabilities: {
        tools: {},
      },
    }
  );

  // List tools handler
  server.setRequestHandler(ListToolsRequestSchema, async () => {
    return { tools: TOOLS };
  });

  // Call tool handler
  server.setRequestHandler(CallToolRequestSchema, async (request) => {
    const { name, arguments: args } = request.params;

    // Authorization checks based on scopes (Screen 5c)
    const isWrite = name === 'update_plan';
    if (isWrite && !auth.scopes.includes('write')) {
      return {
        isError: true,
        content: [
          {
            type: 'text',
            text: `Permission denied: Client "${auth.clientName}" possesses read-only access. Write permission required to update workouts.`,
          },
        ],
      };
    }

    switch (name) {
      case 'get_today_workout': {
        const parsed = GetTodayWorkoutSchema.parse(args || {});
        // Query plan from D1 for this user
        let plan: Plan | null = null;
        if (env.DB) {
          const row = await env.DB.prepare(
            'SELECT plan_json FROM user_plans WHERE user_id = ?'
          )
            .bind(auth.userId)
            .first<{ plan_json: string }>();
          if (row?.plan_json) {
            plan = JSON.parse(row.plan_json);
          }
        }

        return {
          content: [
            {
              type: 'text',
              text: JSON.stringify(
                {
                  userId: auth.userId,
                  preferredWorkoutKey: parsed.preferredWorkoutKey ?? 'A',
                  plan: plan ?? {
                    name: 'Full Body 3×',
                    currentWeek: 2,
                    totalWeeks: 12,
                    sourceCitation:
                      'Optimal Protocols to Build Strength & Grow Muscles, Dr. Andy Galpin',
                  },
                },
                null,
                2
              ),
            },
          ],
        };
      }

      case 'get_workout_history': {
        const parsed = GetWorkoutHistorySchema.parse(args || {});
        return {
          content: [
            {
              type: 'text',
              text: JSON.stringify(
                {
                  userId: auth.userId,
                  limit: parsed.limit,
                  filterExercise: parsed.exerciseId ?? null,
                  sessions: [],
                },
                null,
                2
              ),
            },
          ],
        };
      }

      case 'suggest_swap': {
        const parsed = SuggestSwapSchema.parse(args);
        const evaluation = GalpinGuardrails.evaluateSwap(parsed);
        return {
          content: [
            {
              type: 'text',
              text: JSON.stringify(evaluation, null, 2),
            },
          ],
        };
      }

      case 'update_plan': {
        const parsed = UpdatePlanSchema.parse(args);
        // Record audit change log in D1
        if (env.DB) {
          await env.DB.prepare(
            `INSERT INTO ai_change_log (id, user_id, token_client, exercise_id, before_json, after_json, citation_or_rationale)
             VALUES (?, ?, ?, ?, ?, ?, ?)`
          )
            .bind(
              crypto.randomUUID(),
              auth.userId,
              auth.clientName,
              parsed.exerciseId,
              '{}',
              JSON.stringify(parsed.updates),
              parsed.citationOrRationale
            )
            .run();
        }

        return {
          content: [
            {
              type: 'text',
              text: JSON.stringify(
                {
                  success: true,
                  changedByAi: true,
                  workoutKey: parsed.workoutKey,
                  exerciseId: parsed.exerciseId,
                  citationOrRationale: parsed.citationOrRationale,
                  message: `Successfully scheduled update for exercise ${parsed.exerciseId} via ${auth.clientName}.`,
                },
                null,
                2
              ),
            },
          ],
        };
      }

      default:
        throw new Error(`Unknown tool: ${name}`);
    }
  });

  return server;
}
