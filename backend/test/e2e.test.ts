import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import { env } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import worker from '../src/index';
import { api, callTool, createToken, pushPlan, register, toolJson } from './helpers';

describe('end to end', () => {
  it('register → push plan → MCP update_exercise → GET /v1/changes → undo', async () => {
    const { deviceSecret } = await register();
    expect(await pushPlan(deviceSecret)).toBe(1);
    const { token } = await createToken(deviceSecret, ['read', 'write'], 'Claude');

    const edit = toolJson(
      await callTool(token, 'update_exercise', {
        workoutKey: 'A',
        exerciseId: 'a-sq',
        changes: { sets: 4, reps: 3 },
        rationale: 'Lower my squat to 4×3 this week',
      }),
    );
    expect(edit).toMatchObject({ version: 2, summary: 'Back squat 4×4 → 4×3' });

    const pulled = (await (await api('/v1/changes?sinceVersion=1', deviceSecret)).json()) as any;
    expect(pulled.version).toBe(2);
    expect(pulled.changes).toHaveLength(1);
    const change = pulled.changes[0];
    expect(change).toMatchObject({ source: 'ai', clientName: 'Claude', summary: 'Back squat 4×4 → 4×3', version: 2 });
    expect(pulled.plan.workouts[0].exercises[0].meta).toBe('4×3 · 100 kg');

    const undone = (await (await api(`/v1/changes/${change.id}/undo`, deviceSecret, 'POST')).json()) as any;
    expect(undone.version).toBe(3);
    expect(undone.plan.workouts[0].exercises[0].meta).toBe('4×4 · 100 kg');
    expect(undone.plan.workouts[0].exercises[0].changedByAi).toBe(false);

    const after = (await (await api('/v1/plan', deviceSecret)).json()) as any;
    expect(after).toEqual({ version: 3, plan: undone.plan });
  });

  it('works with the official MCP SDK client over Streamable HTTP', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const { mcpUrl } = await createToken(deviceSecret);

    const transport = new StreamableHTTPClientTransport(new URL(mcpUrl), {
      fetch: (input, init) => worker.fetch(new Request(input, init), env),
    });
    const client = new Client({ name: 'sdk-test', version: '1.0.0' });
    await client.connect(transport);
    try {
      expect(client.getServerVersion()?.name).toBe('workout-planner');
      const { tools } = await client.listTools();
      expect(tools).toHaveLength(7);
      const result = await client.callTool({ name: 'get_plan', arguments: {} });
      expect(result.isError).toBeFalsy();
      const content = result.content as Array<{ type: string; text: string }>;
      expect(JSON.parse(content[0].text).version).toBe(1);
    } finally {
      await client.close();
    }
  });
});
