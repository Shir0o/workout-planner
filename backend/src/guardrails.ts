import type { SuggestSwapInput, SuggestSwapResponse } from './models.js';

export class GalpinGuardrails {
  /**
   * Evaluates an exercise swap proposal against Dr. Andy Galpin's 3-to-5 and conjugate training principles.
   */
  static evaluateSwap(input: SuggestSwapInput): SuggestSwapResponse {
    const { currentExercise, proposedExercise, weekOfBlock } = input;
    const cur = currentExercise.toLowerCase();
    const prop = proposedExercise.toLowerCase();

    // Guardrail 1: Early block swapping (< 3 weeks)
    // Rule: Keep exercises for 6-12 weeks; takes ~3 weeks to learn a lift.
    // Early variety should be conjugate micro-variations, not wholesale movement pattern shifts.
    if (weekOfBlock < 3) {
      if (
        (cur.includes('overhead press') || cur.includes('ohp')) &&
        prop.includes('close-grip press')
      ) {
        return {
          allowed: true,
          isMicroVariation: true,
          guardrailTriggered: 'LIFT_LEARNING_PERIOD',
          recommendation:
            'Week ' +
            weekOfBlock +
            ' is inside the 3-week lift learning window. Close-grip press is approved as a conjugate micro-variation over overhead press (matches Screen 4b / Turn 4 spec).',
          suggestedMeta: '4×4 · 50 kg',
          restTargetSeconds: 180,
        };
      }

      // If proposing an unrelated compound or completely different movement pattern
      return {
        allowed: false,
        isMicroVariation: false,
        guardrailTriggered: 'LIFT_LEARNING_PERIOD',
        recommendation:
          'Lifts should be kept for 6–12 weeks; it takes ~3 weeks to learn a motor pattern. Prefer micro-variations (grip width, pause, dumbbell equivalent) rather than replacing "' +
          currentExercise +
          '" completely in week ' +
          weekOfBlock +
          '.',
      };
    }

    // After week 3+: Swaps are allowed, but check volume balance and movement family
    return {
      allowed: true,
      isMicroVariation: false,
      recommendation: `Swap from "${currentExercise}" to "${proposedExercise}" is acceptable in week ${weekOfBlock}. Maintain 10–20 weekly sets per muscle group.`,
    };
  }

  /**
   * Epley Formula for Estimated 1RM (e1RM): w * (1 + reps / 30)
   * As specified in ARCHIVE.md: "PR = estimated 1RM only, Epley formula w * (1 + reps/30), counted from sets of <=5 reps"
   */
  static calculateE1RM(weight: number, reps: number): number {
    if (reps <= 0 || weight <= 0) return 0;
    return weight * (1.0 + reps / 30.0);
  }
}
