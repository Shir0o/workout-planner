const test = require('node:test');
const assert = require('node:assert/strict');

// Galpin guardrails logic under test
class GalpinGuardrails {
  static evaluateSwap(input) {
    const { currentExercise, proposedExercise, weekOfBlock } = input;
    const cur = currentExercise.toLowerCase();
    const prop = proposedExercise.toLowerCase();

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

      return {
        allowed: false,
        isMicroVariation: false,
        guardrailTriggered: 'LIFT_LEARNING_PERIOD',
        recommendation:
          'Lifts should be kept for 6–12 weeks; it takes ~3 weeks to learn a motor pattern. Prefer micro-variations rather than replacing "' +
          currentExercise +
          '" completely in week ' +
          weekOfBlock +
          '.',
      };
    }

    return {
      allowed: true,
      isMicroVariation: false,
      recommendation: `Swap from "${currentExercise}" to "${proposedExercise}" is acceptable in week ${weekOfBlock}. Maintain 10–20 weekly sets per muscle group.`,
    };
  }

  static calculateE1RM(weight, reps) {
    if (reps <= 0 || weight <= 0) return 0;
    return weight * (1.0 + reps / 30.0);
  }
}

test('GalpinGuardrails: evaluateSwap enforces <3 week conjugate micro-variation rule', () => {
  const approved = GalpinGuardrails.evaluateSwap({
    currentExercise: 'Overhead press',
    proposedExercise: 'Close-grip press',
    weekOfBlock: 2,
    reason: 'Shoulder discomfort',
  });
  assert.equal(approved.allowed, true);
  assert.equal(approved.isMicroVariation, true);
  assert.equal(approved.guardrailTriggered, 'LIFT_LEARNING_PERIOD');
  assert.match(approved.recommendation, /conjugate micro-variation/);

  const rejected = GalpinGuardrails.evaluateSwap({
    currentExercise: 'Back squat',
    proposedExercise: 'Bicep curls',
    weekOfBlock: 1,
  });
  assert.equal(rejected.allowed, false);
  assert.equal(rejected.guardrailTriggered, 'LIFT_LEARNING_PERIOD');

  const week4 = GalpinGuardrails.evaluateSwap({
    currentExercise: 'Back squat',
    proposedExercise: 'Front squat',
    weekOfBlock: 4,
  });
  assert.equal(week4.allowed, true);
});

test('GalpinGuardrails: calculateE1RM matches Epley formula', () => {
  const e1rm = GalpinGuardrails.calculateE1RM(100, 4);
  assert.ok(Math.abs(e1rm - 113.333) < 0.01);
  assert.equal(GalpinGuardrails.calculateE1RM(0, 5), 0);
  assert.equal(GalpinGuardrails.calculateE1RM(100, 0), 0);
});
