import { describe, expect, it } from 'vitest';
import { GalpinGuardrails } from '../src/guardrails';

describe('GalpinGuardrails', () => {
  it('evaluateSwap enforces the <3 week conjugate micro-variation rule', () => {
    const approved = GalpinGuardrails.evaluateSwap({
      currentExercise: 'Overhead press',
      proposedExercise: 'Close-grip press',
      weekOfBlock: 2,
      reason: 'Shoulder discomfort',
    });
    expect(approved.allowed).toBe(true);
    expect(approved.isMicroVariation).toBe(true);
    expect(approved.guardrailTriggered).toBe('LIFT_LEARNING_PERIOD');
    expect(approved.recommendation).toMatch(/conjugate micro-variation/);

    const rejected = GalpinGuardrails.evaluateSwap({
      currentExercise: 'Back squat',
      proposedExercise: 'Bicep curls',
      weekOfBlock: 1,
    });
    expect(rejected.allowed).toBe(false);
    expect(rejected.guardrailTriggered).toBe('LIFT_LEARNING_PERIOD');

    const week4 = GalpinGuardrails.evaluateSwap({
      currentExercise: 'Back squat',
      proposedExercise: 'Front squat',
      weekOfBlock: 4,
    });
    expect(week4.allowed).toBe(true);
  });

  it('calculateE1RM matches the Epley formula', () => {
    expect(GalpinGuardrails.calculateE1RM(100, 4)).toBeCloseTo(113.333, 2);
    expect(GalpinGuardrails.calculateE1RM(0, 5)).toBe(0);
    expect(GalpinGuardrails.calculateE1RM(100, 0)).toBe(0);
  });
});
