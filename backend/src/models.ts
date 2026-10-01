/**
 * TypeScript domain model contracts matching the Flutter client domain models:
 * See: lib/domain/models/models.dart
 */

export type ExerciseRole = 'str' | 'hyp' | 'rot' | 'wu';

export type WeightUnit = 'kg' | 'lb';

export interface WorkoutSet {
  id: string;
  setNumber: number;
  targetWeight: number;
  targetReps: number;
  unit: WeightUnit;
  isCompleted: boolean;
  actualWeight?: number;
  actualReps?: number;
}

export interface Exercise {
  id: string;
  name: string;
  role: ExerciseRole;
  meta: string; // e.g. "4×4 · 120"
  restTargetSeconds: number; // e.g. 180 (3 min) or 120
  sets: WorkoutSet[];
  changedByAi?: boolean;
  aiChangeDescription?: string;
  lastSessionMeta?: string;
}

export interface Workout {
  id: string;
  key: 'A' | 'B' | 'C' | string;
  title: string;
  subtitle: string;
  estimatedMinutes: number;
  exercises: Exercise[];
}

export interface Plan {
  id: string;
  name: string;
  sourceCitation: string;
  whyFullBody: string;
  currentWeek: number;
  totalWeeks: number;
  workouts: Workout[];
}

export interface WorkoutSession {
  id: string;
  workoutKey: string;
  completedAt: string; // ISO 8601 string
  durationMinutes: number;
  volumeKg: number;
  completedSets: number;
  totalSets: number;
  sessionJson: string;
}

export interface AiChangeLogEntry {
  id: string;
  userId: string;
  tokenClient: string;
  exerciseId: string;
  beforeJson: string;
  afterJson: string;
  citationOrRationale: string;
  createdAt: string;
  isUndone: boolean;
}

export interface TokenAuthContext {
  userId: string;
  clientName: string;
  scopes: ('read' | 'write')[];
}
