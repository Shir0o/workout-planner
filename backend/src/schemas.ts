import { z } from 'zod';

export const GetTodayWorkoutSchema = z.object({
  preferredWorkoutKey: z.enum(['A', 'B', 'C']).optional().describe(
    'Optional specific workout key (A, B, or C). Defaults to the next scheduled workout.'
  ),
});
export type GetTodayWorkoutInput = z.infer<typeof GetTodayWorkoutSchema>;

export const GetWorkoutHistorySchema = z.object({
  limit: z.number().int().min(1).max(50).default(10).describe(
    'Number of past sessions to return (default: 10).'
  ),
  exerciseId: z.string().optional().describe(
    'Optional exercise identifier to filter history and calculate specific e1RM PRs.'
  ),
});
export type GetWorkoutHistoryInput = z.infer<typeof GetWorkoutHistorySchema>;

export const UpdatePlanSchema = z.object({
  workoutKey: z.enum(['A', 'B', 'C']).describe('Workout to mutate (A, B, or C).'),
  exerciseId: z.string().describe('ID of the exercise to update or swap.'),
  updates: z.object({
    name: z.string().optional(),
    meta: z.string().optional().describe('Display meta string, e.g. "4×4 · 50 kg"'),
    restTargetSeconds: z.number().int().positive().optional(),
    sets: z.array(
      z.object({
        setNumber: z.number().int().positive(),
        targetWeight: z.number().nonnegative(),
        targetReps: z.number().int().positive(),
      })
    ).optional(),
  }),
  citationOrRationale: z.string().describe(
    'Source citation or clinical/biomechanical rationale for the change (e.g. Andy Galpin guest series, shoulder comfort, conjugate micro-variation).'
  ),
});
export type UpdatePlanInput = z.infer<typeof UpdatePlanSchema>;

export const SuggestSwapSchema = z.object({
  currentExercise: z.string().describe('Name of the current exercise, e.g. "Overhead press"'),
  proposedExercise: z.string().describe('Proposed replacement exercise, e.g. "Close-grip press"'),
  weekOfBlock: z.number().int().positive().describe('Current week of the training block (1-12)'),
  reason: z.string().optional().describe('Reason for requesting a swap (joint pain, equipment unavailable, variety).'),
});
export type SuggestSwapInput = z.infer<typeof SuggestSwapSchema>;

export interface SuggestSwapResponse {
  allowed: boolean;
  isMicroVariation: boolean;
  guardrailTriggered?: string;
  recommendation: string;
  suggestedMeta?: string;
  restTargetSeconds?: number;
}
