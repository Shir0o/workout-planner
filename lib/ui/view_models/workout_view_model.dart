import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/services/billing_gateway.dart';
import '../../data/services/data_import_service.dart';
import '../../data/services/local_storage_service.dart';
import '../../config/pricing.dart';
import '../../domain/data/seed_data.dart';
import '../../domain/models/models.dart';
import '../../domain/plan_week.dart';
import 'sync_delegate.dart';

enum LoggerViewMode { list, chips, focus }

/// What happened when the user tapped the paywall button.
enum PurchaseOutcome { purchased, trialStarted, cancelled, unavailable }

/// Undoes [change] on the server and returns the resulting plan (null = use
/// `change.before`). `SyncService` wires this to `POST /v1/changes/:id/undo`.
typedef RemoteUndo = Future<Plan?> Function(PlanChange change);

class WorkoutViewModel extends ChangeNotifier {
  final LocalStorageService? storageService;

  /// Server-side undo hook; when null, [undoChange] only restores locally.
  RemoteUndo? remoteUndo;

  /// Backend sync and account calls; null when running without a server.
  SyncDelegate? syncDelegate;

  /// Store purchases; null in tests and when the build has no store.
  final BillingGateway? billing;

  Plan? _currentPlan;
  DateTime? _planStartedAt;
  int _selectedWorkoutIndex = 0;
  LoggerViewMode _loggerViewMode = LoggerViewMode.list;
  WeightUnit _preferredUnit = WeightUnit.kg;
  bool _isOnboardingComplete = false;
  List<Plan> _otherPlans = [];
  int _planSequence = 0;

  // Preferences (Turn 6a)
  String _progressionReminder = 'every 2 wks';
  bool _coachingTipsEnabled = true;
  int _progressionReminderWeeks = 2;
  List<WorkoutSessionLog> _sessionLogs = [];

  // Connected AIs (Turn 5c)
  List<ConnectedAi> _connectedAis = [];
  String _mcpServerUrl = ''; // empty until connected
  String _mcpTokenMasked = ''; // empty until connected

  // Calendar & Past Sessions (Turn 6b, 6c)
  late DateTime _calendarMonth;
  DateTime? _selectedCalendarDate;

  // History read through the indexed storage queries. The view model keeps
  // these caches so views stay synchronous; on SQLite the queries return the
  // rows without scanning the full in-memory session list.
  List<PastSession> _calendarMonthSessions = const [];
  List<PastSession> _selectedDaySessions = const [];
  String _calendarHistoryKey = '';
  Map<MuscleGroup, int> _weeklySetsByMuscle = {
    for (final m in MuscleGroup.values) m: 0,
  };
  List<E1rmEntry> _e1rmEntries = const [];
  int _historyRevision = 0;
  bool _disposed = false;
  Future<void>? _calendarLoad;
  Future<void>? _progressLoad;

  // Active workout session state
  bool _isWorkoutActive = false;
  DateTime? _workoutStartTime;
  Timer? _sessionTimer;
  ActiveSession? _activeSession;

  // Rest timer
  Timer? _restTimer;
  DateTime? _restStartedAt;
  int _restElapsedSeconds = 0;
  bool _isRestRunning = false;
  int _restTargetSeconds = 180;

  final DateTime Function() _now;

  // Focus view tracker
  int _focusExerciseIndex = 0;
  int _focusSetIndex = 0;

  // Plan changes for the AI change card + Undo (docs/spec/MVP.md §3.5)
  List<PlanChange> _planChanges = [];
  PlanChange? _pendingRemoteChange; // held until the workout finishes (§5.5)
  Plan? _heldServerPlan; // server plan (not an AI change) held the same way
  bool _editedWhileHolding = false; // local edits the held plan will replace
  final Map<String, Set<String>> _touchedByChange = {};

  // One-shot note for a SnackBar, e.g. "Plan updated from server"
  String? _pendingMessage;

  // Short on time mode (Turn 4e)
  bool _isShortOnTimeMode = false;
  Workout? _activeShortWorkout;

  // Turn 7: Business & Subscription Tier (Free, Trial, Pro, Coach)
  SubscriptionInfo _subscriptionInfo = const SubscriptionInfo(
    tier: SubscriptionTier.free,
    billingCycle: BillingCycle.yearly,
    trialDaysTotal: Pricing.trialDays,
  );
  Entitlement _entitlement = Entitlement.free;
  List<HeldAiEdit> _heldAiEdits = const [];
  HeldAiEdit? _heldAiEdit;
  bool _dismissedTrialEndingTodayCard = false;

  // Turn 8: Coach Clients & Client-Coach Relationship
  List<CoachClient> _coachClients = [];
  ClientCoachRelationship _clientCoachRelationship =
      const ClientCoachRelationship();

  // Account & Remote Access (Turn 12)
  bool _hasAccount = false;
  String _userEmail = '';
  bool _serverDeleteQueued = false;

  // Turn 11: Notification Preferences
  NotificationPreferences _notificationPreferences =
      const NotificationPreferences();
  bool _notificationPermissionGranted = false;

  // Turn 10: Dismissed Tips & Guardrails
  final Set<String> _dismissedTipKeys = {};
  bool _showEarlyRestTip = false;
  String? _earlyRestTipMessage;

  StreamSubscription<Object>? _storageErrors;

  /// A storage write failed and storage reloaded what is on disk: show the
  /// history that was actually kept, and say so.
  void _onStorageWriteFailed() {
    final svc = storageService;
    if (svc == null) return;
    _sessionLogs = svc.getWorkoutSessionLogs();
    _refreshProgressFlags();
    _refreshHistoryViews();
    showMessage("Couldn't save your last change");
  }

  WorkoutViewModel({
    this.storageService,
    this.remoteUndo,
    this.syncDelegate,
    this.billing,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final svc = storageService;
    if (svc != null) {
      _loadFromStorage();
      _storageErrors = svc.writeErrors.listen((_) => _onStorageWriteFailed());
      if (svc.restoredFromLegacyCopy) {
        _pendingMessage =
            'Saved data was missing, so an older copy on this device was '
            'restored';
      }
    } else {
      _loadSeedPlan();
    }
    final today = _now();
    _calendarMonth = DateTime(today.year, today.month, 1);
    _selectedCalendarDate = DateTime(today.year, today.month, today.day);
    if (!hasActiveSession) _selectedWorkoutIndex = _nextWorkoutIndex();
    _refreshHistoryViews();
  }

  /// Index of the workout after the most recently logged one, else 0.
  int _nextWorkoutIndex() {
    final plan = _currentPlan;
    if (plan == null || plan.workouts.isEmpty || _sessionLogs.isEmpty) return 0;
    final last = _sessionLogs.reduce(
      (a, b) => b.endTime.isAfter(a.endTime) ? b : a,
    );
    final lastIndex = plan.workouts.indexWhere((w) => w.key == last.workoutKey);
    if (lastIndex == -1) return 0;
    return (lastIndex + 1) % plan.workouts.length;
  }

  /// Test hook: sets state that only exists once the backend / business
  /// features are wired up (all of it starts empty in the app).
  @visibleForTesting
  void setStateForTest({
    List<ConnectedAi>? connectedAis,
    bool? hasAccount,
    String? userEmail,
    String? mcpServerUrl,
    String? mcpTokenMasked,
    List<WorkoutSessionLog>? sessionLogs,
    List<Plan>? otherPlans,
    List<CoachClient>? coachClients,
    HeldAiEdit? heldAiEdit,
    SubscriptionInfo? subscriptionInfo,
    bool? serverDeleteQueued,
  }) {
    _connectedAis = connectedAis ?? _connectedAis;
    _hasAccount = hasAccount ?? _hasAccount;
    _userEmail = userEmail ?? _userEmail;
    _mcpServerUrl = mcpServerUrl ?? _mcpServerUrl;
    _mcpTokenMasked = mcpTokenMasked ?? _mcpTokenMasked;
    _sessionLogs = sessionLogs ?? _sessionLogs;
    _otherPlans = otherPlans ?? _otherPlans;
    _coachClients = coachClients ?? _coachClients;
    _heldAiEdit = heldAiEdit ?? _heldAiEdit;
    _subscriptionInfo = subscriptionInfo ?? _subscriptionInfo;
    _serverDeleteQueued = serverDeleteQueued ?? _serverDeleteQueued;
    if (sessionLogs != null) _refreshHistoryViewsFromMemory();
    notifyListeners();
  }

  bool get isOnboardingComplete => _isOnboardingComplete;
  bool get hasAccount => _hasAccount;
  bool get serverDeleteQueued => _serverDeleteQueued;
  String get userEmail => _userEmail;
  bool get hasActiveSubscription => _subscriptionInfo.tier.hasProAccess;
  SubscriptionInfo get subscriptionInfo => _subscriptionInfo;
  SubscriptionTier get subscriptionTier => _subscriptionInfo.tier;
  Entitlement get entitlement => _entitlement;

  /// Writes need a live server entitlement; the app never grants this locally.
  bool get canEditPlans => _entitlement.canWrite;
  List<HeldAiEdit> get heldAiEdits => _heldAiEdits;
  HeldAiEdit? get heldAiEdit => _heldAiEdit;
  bool get dismissedTrialEndingTodayCard => _dismissedTrialEndingTodayCard;
  List<CoachClient> get coachClients => _coachClients;
  int get activeClientSeatCount =>
      _coachClients.where((c) => c.status != ClientStatus.left).length;
  ClientCoachRelationship get clientCoachRelationship =>
      _clientCoachRelationship;
  List<Plan> get otherPlans => _otherPlans;
  Plan? get currentPlan => _currentPlan;

  /// Week of the active plan, based on when that plan became active.
  int get currentPlanWeek {
    final plan = _currentPlan;
    final startedAt = _planStartedAt;
    if (plan == null || startedAt == null) return 1;
    return planWeekFor(
      startedAt: startedAt,
      now: _now(),
      totalWeeks: plan.totalWeeks,
    );
  }

  /// The plan has run past its last week. Today shows a block-complete state
  /// instead of "week 12 of 12" forever.
  bool get isPlanBlockComplete {
    final plan = _currentPlan;
    final startedAt = _planStartedAt;
    if (plan == null || startedAt == null) return false;
    final days = _now().difference(startedAt).inDays;
    return days >= 0 && days ~/ 7 + 1 > plan.totalWeeks;
  }

  /// Restarts the block clock on the same plan, keeping the exercises.
  void startNextBlock() {
    if (_isWorkoutActive) return;
    _planStartedAt = _now();
    storageService?.setPlanStartedAt(_planStartedAt!);
    _selectedWorkoutIndex = 0;
    _planEdited();
    notifyListeners();
  }

  int get selectedWorkoutIndex => _selectedWorkoutIndex;
  LoggerViewMode get loggerViewMode => _loggerViewMode;
  WeightUnit get preferredUnit => _preferredUnit;
  String get progressionReminder => _progressionReminder;
  int get progressionReminderWeeks => _progressionReminderWeeks;
  bool get coachingTipsEnabled => _coachingTipsEnabled;
  List<WorkoutSessionLog> get sessionLogs => _sessionLogs;
  List<ConnectedAi> get connectedAis => _connectedAis;
  String get mcpServerUrl => _mcpServerUrl;
  String get mcpTokenMasked => _mcpTokenMasked;

  /// Calendar / day-log view of [sessionLogs], oldest first.
  List<PastSession> get calendarMonthSessions => _calendarMonthSessions;
  DateTime get calendarMonth => _calendarMonth;
  DateTime? get selectedCalendarDate => _selectedCalendarDate;

  /// Today's date from the injected clock, for date-dependent views.
  DateTime get today => _now();
  bool get isWorkoutActive => _isWorkoutActive;
  bool get hasActiveSession => _activeSession != null;
  ActiveSession? get activeSession => _activeSession;

  /// The workout the saved session belongs to, even if another workout is
  /// selected on Today.
  Workout? get activeSessionWorkout {
    final session = _activeSession;
    if (session == null) return null;
    if (session.shortOnTime && session.shortWorkout != null) {
      return session.shortWorkout;
    }
    final plan = _currentPlan;
    if (plan == null) return null;
    final index = plan.workouts.indexWhere((w) => w.id == session.workoutId);
    return index == -1 ? null : plan.workouts[index];
  }

  DateTime? get workoutStartTime => _workoutStartTime;
  DateTime? get planStartedAt => _planStartedAt;
  int get sessionDurationSeconds {
    final startedAt = _workoutStartTime;
    if (startedAt == null) return 0;
    return _now().difference(startedAt).inSeconds.clamp(0, 86400);
  }

  int get restElapsedSeconds {
    final startedAt = _restStartedAt;
    if (startedAt == null) return _restElapsedSeconds;
    return _now().difference(startedAt).inSeconds.clamp(0, _restTargetSeconds);
  }

  bool get isRestRunning => _isRestRunning;
  bool get isRestComplete =>
      _restElapsedSeconds >= _restTargetSeconds && !_isRestRunning;
  int get restTargetSeconds => _restTargetSeconds;
  int get focusExerciseIndex => _focusExerciseIndex;
  int get focusSetIndex => _focusSetIndex;
  List<PlanChange> get planChanges => List.unmodifiable(_planChanges);
  PlanChange? get pendingRemoteChange => _pendingRemoteChange;

  /// True while a server plan waits for the active workout to finish.
  bool get isHoldingRemotePlan =>
      _pendingRemoteChange != null || _heldServerPlan != null;

  /// The plan this device will show once nothing is held: what sync compares
  /// against the server copy.
  Plan? get planForSync {
    final plan = _heldServerPlan ?? _pendingRemoteChange?.after ?? _currentPlan;
    if (plan == null) return null;
    // The server and the AI read currentWeek from the document; keep it true.
    return plan.copyWith(currentWeek: currentPlanWeek);
  }

  bool get isServerConfigured => syncDelegate?.isConfigured ?? false;

  void showMessage(String message) {
    _pendingMessage = message;
    notifyListeners();
  }

  /// Returns and clears the pending message (without notifying).
  String? takeMessage() {
    final message = _pendingMessage;
    _pendingMessage = null;
    return message;
  }

  /// Latest AI change that is neither undone nor dismissed; drives the card.
  PlanChange? get latestAiChange {
    for (final c in _planChanges.reversed) {
      if (c.source == PlanChangeSource.ai && !c.undone && !c.dismissed) {
        return c;
      }
    }
    return null;
  }

  bool get isShortOnTimeMode => _isShortOnTimeMode;

  // Turn 11 getters
  NotificationPreferences get notificationPreferences =>
      _notificationPreferences;
  bool get notificationPermissionGranted => _notificationPermissionGranted;

  // Turn 10 getters
  bool get showEarlyRestTip => _showEarlyRestTip;
  String? get earlyRestTipMessage => _earlyRestTipMessage;
  Set<String> get dismissedTipKeys => Set.unmodifiable(_dismissedTipKeys);

  bool isTipDismissed(String tipKey) => _dismissedTipKeys.contains(tipKey);

  void dismissTip(String tipKey) {
    _dismissedTipKeys.add(tipKey);
    storageService?.setTipDismissed(tipKey);
    if (tipKey == 'early_rest_tip') {
      _showEarlyRestTip = false;
      _earlyRestTipMessage = null;
    }
    notifyListeners();
  }

  void dismissEarlyRestTip() {
    dismissTip('early_rest_tip');
  }

  /// Turn 10f: Check if user has had >=14 days break since last session
  bool get isBackAfterBreak {
    if (!coachingTipsEnabled || isTipDismissed('back_after_break')) {
      return false;
    }
    DateTime? lastDate;
    if (_sessionLogs.isNotEmpty) {
      lastDate = _sessionLogs.last.endTime;
    }
    if (lastDate == null) return false;
    return DomainCalculations.isReturningAfterBreak(
      lastWorkoutDate: lastDate,
      now: DateTime.now(),
    );
  }

  /// Turn 10c: Rapid plan change alert / churn warning: 3+ exercises edited
  /// by AI changes this week (a whole new plan does not count).
  bool get hasRapidPlanChanges {
    if (!coachingTipsEnabled || isTipDismissed('rapid_plan_changes')) {
      return false;
    }
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day - now.weekday + 1);
    int changedCount = 0;
    for (final c in _planChanges) {
      if (c.source != PlanChangeSource.ai || c.undone) continue;
      if (c.createdAt.isBefore(weekStart)) continue;
      changedCount += touchedExerciseIds(c).length;
    }
    return DomainCalculations.isRapidPlanChange(changesCount: changedCount);
  }

  /// Turn 10d: Skipped deload warning
  bool get hasSkippedDeload {
    if (!coachingTipsEnabled || isTipDismissed('skipped_deload')) {
      return false;
    }
    if (_currentPlan == null) return false;
    return DomainCalculations.isSkippedDeload(currentWeek: currentPlanWeek);
  }

  void dismissDeloadTip() {
    dismissTip('skipped_deload');
  }

  // Turn 11: Notification settings methods
  void updateNotificationPreferences(NotificationPreferences prefs) {
    _notificationPreferences = prefs;
    storageService?.setNotificationPreferences(prefs);
    notifyListeners();
  }

  void toggleNotificationPref({
    bool? newAiPlan,
    bool? planEditedSummary,
    bool? timeToProgress,
    bool? restTimerCompletion,
    bool? quietHoursEnabled,
  }) {
    _notificationPreferences = _notificationPreferences.copyWith(
      newAiPlan: newAiPlan,
      planEditedSummary: planEditedSummary,
      timeToProgress: timeToProgress,
      restTimerCompletion: restTimerCompletion,
      quietHoursEnabled: quietHoursEnabled,
    );
    storageService?.setNotificationPreferences(_notificationPreferences);
    notifyListeners();
  }

  void setQuietHoursSchedule({
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) {
    _notificationPreferences = _notificationPreferences.copyWith(
      quietHoursStartHour: startHour,
      quietHoursStartMinute: startMinute,
      quietHoursEndHour: endHour,
      quietHoursEndMinute: endMinute,
    );
    storageService?.setNotificationPreferences(_notificationPreferences);
    notifyListeners();
  }

  void requestNotificationPermission({required bool granted}) {
    _notificationPermissionGranted = granted;
    notifyListeners();
  }

  Workout? get selectedWorkout {
    if (_isShortOnTimeMode && _activeShortWorkout != null) {
      return _activeShortWorkout;
    }
    if (_currentPlan == null ||
        _selectedWorkoutIndex < 0 ||
        _selectedWorkoutIndex >= _currentPlan!.workouts.length) {
      return null;
    }
    return _currentPlan!.workouts[_selectedWorkoutIndex];
  }

  void startShortOnTimeWorkout() {
    final base = selectedWorkout;
    if (base == null) return;
    if (!_isWorkoutActive) _resetSetProgress(base.id);
    _isShortOnTimeMode = true;
    _activeShortWorkout = createShortOnTimeWorkout(selectedWorkout!);
    startWorkout();
    notifyListeners();
  }

  void exitShortOnTimeMode() {
    _isShortOnTimeMode = false;
    _activeShortWorkout = null;
    notifyListeners();
  }

  Workout createShortOnTimeWorkout(Workout base) {
    final adaptedExercises = <Exercise>[];

    for (final ex in base.exercises) {
      if (ex.role == ExerciseRole.str) {
        // Strength lifts: same weight, half the sets (e.g. 4x4 -> 2x4)
        final halfCount = (ex.sets.length / 2).ceil().clamp(1, ex.sets.length);
        final newSets = ex.sets
            .take(halfCount)
            .map((s) => s.copyWith())
            .toList();
        adaptedExercises.add(
          ex.copyWith(
            sets: newSets,
            meta: _exerciseMeta(
              sets: newSets.length,
              reps: newSets.first.targetReps,
              weightKg: newSets.first.targetWeight,
              restSeconds: ex.restTargetSeconds,
            ),
          ),
        );
      } else if (ex.role == ExerciseRole.hyp) {
        // Hypertrophy lifts: lighter weight (-10% or nearest plate), 60s rest (shorter rest)
        final shorterRest = 60;
        final lighterWeight = DomainCalculations.roundToNearestPlate(
          ex.sets.first.targetWeight * 0.9,
          unit: WeightUnit.kg,
        );
        final newSets = ex.sets
            .map((s) => s.copyWith(targetWeight: lighterWeight))
            .toList();
        adaptedExercises.add(
          ex.copyWith(
            sets: newSets,
            restTargetSeconds: shorterRest,
            meta: _exerciseMeta(
              sets: ex.sets.length,
              reps: ex.sets.first.targetReps,
              weightKg: lighterWeight,
              restSeconds: shorterRest,
            ),
          ),
        );
      } else if (ex.role == ExerciseRole.rot) {
        // Skips isolation / rotation exercises for today
        continue;
      } else {
        adaptedExercises.add(ex);
      }
    }

    return base.copyWith(
      title: '${base.title} (Short)',
      estimatedMinutes: 30,
      exercises: adaptedExercises,
    );
  }

  void swapExercise({
    required String oldExerciseId,
    required String newExerciseName,
  }) {
    if (_isWorkoutActive) return;
    final workout = selectedWorkout;
    if (workout == null) return;

    final updatedExercises = workout.exercises.map((ex) {
      if (ex.id == oldExerciseId) {
        return ex.copyWith(
          name: newExerciseName,
          // Reset starting numbers/weeks as coaching tip noted
          weeksInPlan: 1,
        );
      }
      return ex;
    }).toList();

    if (_isShortOnTimeMode && _activeShortWorkout != null) {
      _activeShortWorkout = _activeShortWorkout!.copyWith(
        exercises: updatedExercises,
      );
    } else {
      _updateCurrentWorkout(workout.copyWith(exercises: updatedExercises));
      _planEdited();
    }
    notifyListeners();
  }

  void progressExerciseWeight({
    required String exerciseId,
    required double newWeight,
  }) {
    progressExercise(exerciseId: exerciseId, newWeight: newWeight);
  }

  /// Applies a progression in any dimension. Omitted fields keep their value.
  /// Adding sets keeps the existing set ids and prescription.
  void progressExercise({
    required String exerciseId,
    double? newWeight,
    int? newReps,
    int? newSets,
  }) {
    if (_isWorkoutActive) return;
    final workout = selectedWorkout;
    if (workout == null) return;

    final updatedExercises = workout.exercises.map((ex) {
      if (ex.id != exerciseId) return ex;
      final weight = newWeight ?? ex.sets.firstOrNull?.targetWeight ?? 0;
      final reps = newReps ?? ex.sets.firstOrNull?.targetReps ?? 0;
      final count = newSets ?? ex.sets.length;
      final unit = ex.sets.firstOrNull?.unit ?? WeightUnit.kg;
      final sets = <WorkoutSet>[
        for (var i = 0; i < count; i++)
          ex.sets
                  .elementAtOrNull(i)
                  ?.copyWith(targetWeight: weight, targetReps: reps) ??
              WorkoutSet(
                id: '${ex.id}-set-${_now().microsecondsSinceEpoch}-$i',
                setNumber: i + 1,
                targetWeight: weight,
                targetReps: reps,
                unit: unit,
              ),
      ];
      for (var i = 0; i < sets.length; i++) {
        sets[i] = sets[i].copyWith(setNumber: i + 1);
      }
      return ex.copyWith(
        sets: sets,
        canProgress: false,
        meta: _exerciseMeta(
          sets: sets.length,
          reps: reps,
          weightKg: weight,
          restSeconds: ex.restTargetSeconds,
        ),
      );
    }).toList();

    if (_isShortOnTimeMode && _activeShortWorkout != null) {
      _activeShortWorkout = _activeShortWorkout!.copyWith(
        exercises: updatedExercises,
      );
    } else {
      _updateCurrentWorkout(workout.copyWith(exercises: updatedExercises));
      _planEdited();
    }
    notifyListeners();
  }

  /// Adds one set to every hypertrophy lift, matching the upper-body volume tip.
  /// Returns the number of exercises changed.
  int addSetToHypertrophyLifts() {
    if (_isWorkoutActive) return 0;
    final workout = selectedWorkout;
    if (workout == null) return 0;
    var changed = 0;
    final exercises = workout.exercises.map((ex) {
      if (ex.role != ExerciseRole.hyp) return ex;
      changed++;
      final last = ex.sets.lastOrNull;
      final unit = last?.unit ?? WeightUnit.kg;
      final sets = [
        ...ex.sets,
        WorkoutSet(
          id: '${ex.id}-set-${_now().microsecondsSinceEpoch}-${ex.sets.length}',
          setNumber: ex.sets.length + 1,
          targetWeight: last?.targetWeight ?? 0,
          targetReps: last?.targetReps ?? 8,
          unit: unit,
        ),
      ];
      return ex.copyWith(
        sets: sets,
        meta: _exerciseMeta(
          sets: sets.length,
          reps: sets.first.targetReps,
          weightKg: sets.first.targetWeight,
          restSeconds: ex.restTargetSeconds,
        ),
      );
    }).toList();
    if (changed == 0) return 0;
    _updateCurrentWorkout(workout.copyWith(exercises: exercises));
    _planEdited();
    notifyListeners();
    return changed;
  }

  void _loadSeedPlan() {
    _currentPlan = SeedData.createGalpinFullBodyPlan();
    _planStartedAt = _now();
    _isOnboardingComplete =
        true; // default true for tests/fallback without storage
    notifyListeners();
  }

  void _loadFromStorage() {
    final svc = storageService;
    if (svc == null) return;

    _isOnboardingComplete = svc.isOnboardingComplete();
    _preferredUnit = svc.getUnit();
    _coachingTipsEnabled = svc.getCoachingTipsEnabled();
    _progressionReminderWeeks = svc.getProgressionReminderWeeks();
    _progressionReminder = 'every $_progressionReminderWeeks wks';

    final savedView = svc.getLoggerView();
    if (savedView == 'chips') {
      _loggerViewMode = LoggerViewMode.chips;
    } else if (savedView == 'focus') {
      _loggerViewMode = LoggerViewMode.focus;
    } else {
      _loggerViewMode = LoggerViewMode.list;
    }

    final savedPlan = svc.getActivePlan();
    if (savedPlan != null) {
      _currentPlan = savedPlan;
    } else {
      _currentPlan = SeedData.createGalpinFullBodyPlan();
      svc.setActivePlan(_currentPlan!);
      svc.setPlanStartedAt(_now());
    }

    _otherPlans = svc.getOtherPlans();
    _refreshPlanMeta();

    _sessionLogs = svc.getWorkoutSessionLogs();
    _planStartedAt = svc.getPlanStartedAt();
    if (_planStartedAt == null) {
      _planStartedAt = _now();
      svc.setPlanStartedAt(_planStartedAt!);
    }

    // A change held for a workout that never finished applies on next launch.
    _planChanges = svc.getPlanChanges();
    _pendingRemoteChange = null;
    final pendingId = svc.getPendingPlanChangeId();
    if (pendingId != null) {
      final pending = _findPlanChange(pendingId);
      if (pending != null && !pending.undone) {
        _setActivePlan(_withSetProgress(_adoptedPlan(pending), _currentPlan));
      }
      svc.setPendingPlanChangeId(null);
    }

    _connectedAis = svc.getConnectedAis() ?? [];

    final savedSession = svc.getActiveSession();
    if (savedSession != null) {
      if (_restoreActiveSession(savedSession)) {
        _startSessionTimer();
      } else {
        svc.clearActiveSession();
      }
    }

    _notificationPreferences = svc.getNotificationPreferences();
    _dismissedTipKeys.clear();
    _dismissedTipKeys.addAll(svc.getDismissedTips());
    _showEarlyRestTip = false;
    _earlyRestTipMessage = null;

    _userEmail = svc.getUserEmail() ?? '';
    _hasAccount = svc.hasAccount();

    _subscriptionInfo = svc.getSubscriptionInfo();
    _heldAiEdit = svc.getHeldAiEdit();
    _heldAiEdits = _heldAiEdit == null ? const [] : [_heldAiEdit!];
    _coachClients = svc.getCoachClients() ?? [];

    _clientCoachRelationship = svc.getClientCoachRelationship();

    _refreshProgressFlags();
    notifyListeners();
  }

  Future<void> reloadFromStorage() async {
    if (storageService != null) {
      _loadFromStorage();
      _refreshHistoryViews();
    }
  }

  void selectWorkout(int index) {
    if (_currentPlan != null &&
        index >= 0 &&
        index < _currentPlan!.workouts.length) {
      _selectedWorkoutIndex = index;
      _focusExerciseIndex = 0;
      _focusSetIndex = 0;
      notifyListeners();
    }
  }

  void setLoggerViewMode(LoggerViewMode mode) {
    _loggerViewMode = mode;
    storageService?.setLoggerView(mode.name);
    notifyListeners();
  }

  void cycleLoggerViewMode() {
    switch (_loggerViewMode) {
      case LoggerViewMode.list:
        _loggerViewMode = LoggerViewMode.chips;
        break;
      case LoggerViewMode.chips:
        _loggerViewMode = LoggerViewMode.focus;
        break;
      case LoggerViewMode.focus:
        _loggerViewMode = LoggerViewMode.list;
        break;
    }
    storageService?.setLoggerView(_loggerViewMode.name);
    notifyListeners();
  }

  void toggleWeightUnit() {
    setWeightUnit(
      _preferredUnit == WeightUnit.kg ? WeightUnit.lb : WeightUnit.kg,
    );
  }

  void setWeightUnit(WeightUnit unit) {
    if (_preferredUnit == unit) return;
    _preferredUnit = unit;
    _refreshPlanMeta();
    storageService?.setUnit(_preferredUnit);
    notifyListeners();
  }

  /// Rebuilds stored row labels so Today and Plans use the current unit.
  void _refreshPlanMeta() {
    final plan = _currentPlan;
    if (plan == null) return;
    _currentPlan = plan.copyWith(
      workouts: plan.workouts.map((workout) {
        return workout.copyWith(
          exercises: workout.exercises.map((exercise) {
            if (exercise.sets.isEmpty) return exercise;
            return exercise.copyWith(
              meta: _exerciseMeta(
                sets: exercise.sets.length,
                reps: exercise.sets.first.targetReps,
                weightKg: exercise.sets.first.targetWeight,
                restSeconds: exercise.restTargetSeconds,
              ),
            );
          }).toList(),
        );
      }).toList(),
    );
    storageService?.setActivePlan(_currentPlan!);
  }

  /// A lift is due for progression when it has history older than the
  /// reminder interval. Day one has no history, so nothing is due.
  void _refreshProgressFlags() {
    final plan = _currentPlan;
    if (plan == null) return;
    final interval = Duration(days: _progressionReminderWeeks * 7);
    final now = _now();
    final lastByName = <String, DateTime>{};
    for (final log in _sessionLogs) {
      for (final set in log.completedSets) {
        final key = set.exerciseName.trim().toLowerCase();
        final previous = lastByName[key];
        if (previous == null || set.completedAt.isAfter(previous)) {
          lastByName[key] = set.completedAt;
        }
      }
    }
    var changed = false;
    final workouts = plan.workouts.map((workout) {
      final exercises = workout.exercises.map((exercise) {
        final last = lastByName[exercise.name.trim().toLowerCase()];
        final due = last != null && now.difference(last) >= interval;
        if (exercise.canProgress == due) return exercise;
        changed = true;
        return exercise.copyWith(canProgress: due);
      }).toList();
      return workout.copyWith(exercises: exercises);
    }).toList();
    if (!changed) return;
    _currentPlan = plan.copyWith(workouts: workouts);
    storageService?.setActivePlan(_currentPlan!);
  }

  /// Last time this lift was logged, if ever.
  Future<DateTime?> lastLoggedAtForExercise(Exercise exercise) async {
    final sets = await _setsForExercise(exercise);
    DateTime? latest;
    for (final set in sets) {
      if (latest == null || set.completedAt.isAfter(latest)) {
        latest = set.completedAt;
      }
    }
    return latest;
  }

  /// Did every set for this lift in the most recent session reach its planned
  /// rep target? Older sessions do not count.
  Future<bool> allRepsHitLastTime(Exercise exercise) async {
    final target = exercise.sets.isEmpty ? 0 : exercise.sets.first.targetReps;
    if (target <= 0) return false;
    final sets = await _setsForExercise(exercise);
    if (sets.isEmpty) return false;
    final latestAt = sets.last.completedAt;
    final latest = sets.where((s) => s.completedAt == latestAt);
    return latest.every((s) => s.reps >= target);
  }

  void cycleProgressionReminder() {
    if (_progressionReminderWeeks == 2) {
      setProgressionReminderWeeks(1);
    } else if (_progressionReminderWeeks == 1) {
      setProgressionReminderWeeks(4);
    } else {
      setProgressionReminderWeeks(2);
    }
  }

  void setProgressionReminderWeeks(int weeks) {
    _progressionReminderWeeks = weeks;
    _progressionReminder = 'every $weeks ${weeks == 1 ? 'wk' : 'wks'}';
    storageService?.setProgressionReminderWeeks(weeks);
    notifyListeners();
  }

  void toggleCoachingTips() {
    _coachingTipsEnabled = !_coachingTipsEnabled;
    storageService?.setCoachingTipsEnabled(_coachingTipsEnabled);
    notifyListeners();
  }

  void setCoachingTips(bool enabled) {
    _coachingTipsEnabled = enabled;
    storageService?.setCoachingTipsEnabled(enabled);
    notifyListeners();
  }

  void setCoachingTipsEnabled(bool enabled) => setCoachingTips(enabled);

  // Connect AI methods (docs/spec/MVP.md §5.3)

  /// Registers the device if needed and creates an MCP URL for [clientName].
  /// The URL is kept in memory only, so it is shown once. Throws on failure.
  Future<void> connectAi({
    required String clientName,
    required bool canWrite,
  }) async {
    final delegate = syncDelegate;
    if (delegate == null || !delegate.isConfigured) {
      throw StateError('Server not configured');
    }
    try {
      final connection = await delegate.connectAi(
        clientName: clientName,
        canWrite: canWrite,
      );
      _mcpServerUrl = connection.mcpUrl;
      _mcpTokenMasked = _maskMcpUrl(connection.mcpUrl);
      _connectedAis = [
        ..._connectedAis.where((ai) => ai.id != connection.ai.id),
        connection.ai,
      ];
      await storageService?.setConnectedAis(_connectedAis);
      _serverDeleteQueued = false;
    } finally {
      if (delegate.isRegistered && !_hasAccount) {
        _hasAccount = true;
        await storageService?.setHasAccount(true);
      }
      notifyListeners();
    }
  }

  /// ".../mcp/wp_••••••••3a9c": safe to show after the one-time reveal.
  static String _maskMcpUrl(String url) {
    final slash = url.lastIndexOf('/');
    final token = url.substring(slash + 1);
    final prefix = url.substring(0, slash + 1);
    if (token.length <= 7) return '$prefix••••••••';
    return '$prefix${token.substring(0, 3)}••••••••${token.substring(token.length - 4)}';
  }

  /// Hides the one-time MCP URL (the masked form stays visible).
  void clearNewMcpUrl({bool notify = true}) {
    if (_mcpServerUrl.isEmpty) return;
    _mcpServerUrl = '';
    if (notify) notifyListeners();
  }

  /// Reloads the AI list from the server; keeps the cached list on failure.
  Future<void> refreshConnectedAis() async {
    final delegate = syncDelegate;
    if (delegate == null || !_hasAccount || !delegate.isRegistered) return;
    try {
      _connectedAis = await delegate.listAis();
      await storageService?.setConnectedAis(_connectedAis);
      notifyListeners();
    } catch (e) {
      debugPrint('refreshConnectedAis: $e');
    }
  }

  /// Read access is part of every token, so only write toggles. Throws if
  /// the server rejects the change.
  Future<void> toggleAiPermission({
    required String aiId,
    required bool isRead,
  }) async {
    if (isRead) return;
    final index = _connectedAis.indexWhere((ai) => ai.id == aiId);
    if (index == -1) return;
    final ai = _connectedAis[index];
    var updated = ai.copyWith(canWrite: !ai.canWrite);
    final delegate = syncDelegate;
    if (delegate != null && delegate.isRegistered) {
      final remote = await delegate.setAiWriteAccess(aiId, updated.canWrite);
      updated = remote.copyWith(lastUsed: ai.lastUsed);
    }
    _connectedAis = _connectedAis
        .map((a) => a.id == aiId ? updated : a)
        .toList();
    await storageService?.setConnectedAis(_connectedAis);
    notifyListeners();
  }

  Future<void> revokeAi(String aiId) async {
    final delegate = syncDelegate;
    if (delegate != null && delegate.isRegistered) {
      await delegate.revokeAi(aiId);
    }
    _connectedAis = _connectedAis.where((ai) => ai.id != aiId).toList();
    await storageService?.setConnectedAis(_connectedAis);
    notifyListeners();
  }

  Future<void> revokeAllAis() async {
    final delegate = syncDelegate;
    if (delegate != null && delegate.isRegistered) {
      await delegate.revokeAllAis();
    }
    _connectedAis = [];
    _mcpServerUrl = '';
    _mcpTokenMasked = '';
    await storageService?.setConnectedAis(_connectedAis);
    notifyListeners();
  }

  /// The server account is gone (deleted, or the server no longer knows this
  /// device): back to no account, local plan and logs untouched.
  Future<void> accountRemoved() async {
    _connectedAis = [];
    _hasAccount = false;
    _userEmail = '';
    _entitlement = Entitlement.free;
    _subscriptionInfo = _subscriptionInfo.copyWith(tier: SubscriptionTier.free);
    _heldAiEdits = const [];
    _heldAiEdit = null;
    _mcpServerUrl = '';
    _mcpTokenMasked = '';
    await storageService?.setConnectedAis([]);
    await storageService?.setHasAccount(false);
    await storageService?.setUserEmail(null);
    notifyListeners();
  }

  /// True when the server delete completed now or there was no delegate;
  /// false when the backend queued it for the next connection.
  Future<bool> _deleteRemoteAccount() async {
    final delegate = syncDelegate;
    return delegate == null ? true : delegate.deleteAccount();
  }

  /// Turn 12c option 1 (default): "Keep data on phone"
  /// Erases remote account, server records, and unlinks MCP tokens/connected AIs,
  /// but keeps all local offline history, plans, and preferences intact.
  /// Offline, the server delete is queued (§5.6).
  Future<void> deleteRemoteAccountOnly() async {
    final completed = await _deleteRemoteAccount();
    _serverDeleteQueued = !completed;
    await accountRemoved();
  }

  /// Turn 12c option 2: "Erase everything"
  /// Erases remote server data and wipes all local storage, resetting app to fresh state.
  Future<void> wipeAllData() async {
    await storageService?.wipeData();
    // After the wipe, so a delete queued while offline is kept.
    final completed = await _deleteRemoteAccount();
    _serverDeleteQueued = !completed;
    _connectedAis = [];
    _hasAccount = false;
    _userEmail = '';
    _sessionLogs = [];
    _otherPlans = [];
    _isOnboardingComplete = false;
    _currentPlan = SeedData.createGalpinFullBodyPlan();
    _planStartedAt = _now();
    storageService?.setPlanStartedAt(_planStartedAt!);
    _selectedWorkoutIndex = 0;
    _loggerViewMode = LoggerViewMode.list;
    _preferredUnit = WeightUnit.kg;
    _coachingTipsEnabled = true;
    _progressionReminderWeeks = 2;
    _progressionReminder = 'every 2 wks';
    _notificationPreferences = const NotificationPreferences();
    _notificationPermissionGranted = false;
    _dismissedTipKeys.clear();
    _showEarlyRestTip = false;
    _earlyRestTipMessage = null;
    _isWorkoutActive = false;
    _isShortOnTimeMode = false;
    _activeShortWorkout = null;
    _subscriptionInfo = const SubscriptionInfo(tier: SubscriptionTier.free);
    _entitlement = Entitlement.free;
    _heldAiEdits = const [];
    _heldAiEdit = null;
    _coachClients = [];
    _clientCoachRelationship = const ClientCoachRelationship();
    _dismissedTrialEndingTodayCard = false;
    _sessionTimer?.cancel();
    _restTimer?.cancel();
    _activeSession = null;
    _workoutStartTime = null;
    _restStartedAt = null;
    _restElapsedSeconds = 0;
    _isRestRunning = false;
    _mcpServerUrl = '';
    _mcpTokenMasked = '';
    _planChanges = [];
    _pendingRemoteChange = null;
    _heldServerPlan = null;
    _editedWhileHolding = false;
    _touchedByChange.clear();
    _refreshHistoryViews();
    notifyListeners();
  }

  // ==========================================
  // Turn 7: Business & Subscription Tier Logic
  // ==========================================

  /// Applies the server's answer to every subscription surface. The tier is
  /// never derived from local state when an account exists.
  void setEntitlement(Entitlement entitlement) {
    _entitlement = entitlement;
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: entitlement.tier,
      trialEndsAt: entitlement.trialEndsAt,
      renewalDate: entitlement.periodEndsAt,
      trialStartDate: entitlement.trialEndsAt != null
          ? entitlement.trialEndsAt!.subtract(
              const Duration(days: Pricing.trialDays),
            )
          : _subscriptionInfo.trialStartDate,
    );
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void setHeldEdits(List<HeldAiEdit> edits) {
    _heldAiEdits = edits;
    _heldAiEdit = edits.isEmpty ? null : edits.first;
    storageService?.setHeldAiEdit(_heldAiEdit);
    notifyListeners();
  }

  /// Pulls the entitlement and any edits the AI tried to make while on Free.
  Future<void> refreshEntitlement() async {
    final delegate = syncDelegate;
    if (delegate == null) return;
    try {
      final entitlement = await delegate.fetchEntitlement();
      if (entitlement != null) setEntitlement(entitlement);
      setHeldEdits(await delegate.listHeldEdits());
    } catch (e) {
      debugPrint('entitlement refresh failed: $e');
    }
  }

  /// Local-only transition, used when there is no server (and by tests).
  void startFreeTrial({
    BillingCycle cycle = BillingCycle.yearly,
    DateTime? trialStartDate,
  }) {
    final start = trialStartDate ?? DateTime.now();
    final ends = start.add(const Duration(days: Pricing.trialDays));
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: SubscriptionTier.trial,
      billingCycle: cycle,
      trialStartDate: start,
      trialEndsAt: ends,
      renewalDate: ends,
    );
    _entitlement = Entitlement(
      tier: SubscriptionTier.trial,
      trialEndsAt: ends,
      canWrite: true,
      trialAvailable: false,
    );
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  /// Starts the trial on the server when there is one, so it cannot be
  /// restarted by clearing the app.
  Future<bool> beginTrial({BillingCycle cycle = BillingCycle.yearly}) async {
    final delegate = syncDelegate;
    if (delegate == null || !delegate.isConfigured) {
      startFreeTrial(cycle: cycle);
      return true;
    }
    final entitlement = await delegate.startTrial();
    setEntitlement(entitlement);
    _subscriptionInfo = _subscriptionInfo.copyWith(billingCycle: cycle);
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
    return true;
  }

  /// Buys Pro through the store, or starts the server trial in a build with no
  /// store products configured.
  Future<PurchaseOutcome> purchasePro(BillingCycle cycle) async {
    final gateway = billing;
    if (gateway == null || !gateway.isSupported) {
      await beginTrial(cycle: cycle);
      return PurchaseOutcome.trialStarted;
    }
    final purchase = await gateway.purchase(cycle);
    if (purchase == null) return PurchaseOutcome.cancelled;
    final delegate = syncDelegate;
    if (delegate == null) return PurchaseOutcome.unavailable;
    final entitlement = await delegate.verifyPurchase(
      platform: purchase.platform,
      productId: purchase.productId,
      receipt: purchase.receipt,
    );
    setEntitlement(entitlement);
    return PurchaseOutcome.purchased;
  }

  /// Restores an existing subscription. Falls back to the server's record, so
  /// a reinstall on the same account still recovers Pro.
  Future<bool> restoreFromStore() async {
    final gateway = billing;
    if (gateway != null && gateway.isSupported) {
      final purchase = await gateway.restore();
      if (purchase != null) {
        final delegate = syncDelegate;
        if (delegate != null) {
          final entitlement = await delegate.verifyPurchase(
            platform: purchase.platform,
            productId: purchase.productId,
            receipt: purchase.receipt,
          );
          setEntitlement(entitlement);
          return entitlement.hasProAccess;
        }
      }
    }
    await refreshEntitlement();
    return _entitlement.hasProAccess;
  }

  @visibleForTesting
  void activateProSubscription({BillingCycle cycle = BillingCycle.yearly}) {
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: SubscriptionTier.pro,
      billingCycle: cycle,
      renewalDate: cycle == BillingCycle.yearly
          ? DateTime.now().add(const Duration(days: 365))
          : DateTime.now().add(const Duration(days: 30)),
    );
    _entitlement = const Entitlement(
      tier: SubscriptionTier.pro,
      canWrite: true,
    );
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void activateCoachSubscription() {
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: SubscriptionTier.coach,
      billingCycle: BillingCycle.monthly,
      renewalDate: DateTime.now().add(const Duration(days: 30)),
    );
    _entitlement = const Entitlement(
      tier: SubscriptionTier.coach,
      canWrite: true,
    );
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void cancelSubscriptionToFree() {
    _subscriptionInfo = _subscriptionInfo.copyWith(tier: SubscriptionTier.free);
    _entitlement = Entitlement.free;
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void switchBillingCycle(BillingCycle cycle) {
    _subscriptionInfo = _subscriptionInfo.copyWith(billingCycle: cycle);
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void dismissTrialEndingTodayCard() {
    _dismissedTrialEndingTodayCard = true;
    notifyListeners();
  }

  /// Applies a held edit on the server, then shows the new plan. The server
  /// re-checks Pro, so this cannot be used to bypass the gate.
  Future<bool> applyHeldEdit(HeldAiEdit edit) async {
    final delegate = syncDelegate;
    if (delegate == null) {
      applyHeldAiEditWithPro();
      return hasActiveSubscription;
    }
    final plan = await delegate.applyHeldEdit(edit.id);
    if (plan != null) adoptServerPlan(plan);
    setHeldEdits(_heldAiEdits.where((e) => e.id != edit.id).toList());
    return true;
  }

  @visibleForTesting
  void applyHeldAiEditWithPro() {
    if (!hasActiveSubscription) return;
    final edit = _heldAiEdit;
    if (edit == null) return;
    setHeldEdits(_heldAiEdits.where((e) => e.id != edit.id).toList());
  }

  void dismissHeldAiEdit() {
    final edit = _heldAiEdit;
    if (edit == null) return;
    setHeldEdits(_heldAiEdits.where((e) => e.id != edit.id).toList());
    final delegate = syncDelegate;
    if (delegate != null) unawaited(delegate.dismissHeldEdit(edit.id));
  }

  /// Rotates the account recovery code, shown once. Null without an account.
  Future<String?> createRecoveryCode() async =>
      syncDelegate?.createRecoveryCode();

  /// Attaches this device to the account behind [code].
  Future<bool> recoverAccount(String code) async {
    final delegate = syncDelegate;
    if (delegate == null) return false;
    final recovered = await delegate.recoverAccount(code);
    if (recovered) await refreshEntitlement();
    return recovered;
  }

  /// Called by the sync layer after a recovery code attached this device.
  Future<void> accountRestored() async {
    _hasAccount = true;
    _serverDeleteQueued = false;
    await storageService?.setHasAccount(true);
    notifyListeners();
  }

  // ==========================================
  // Turn 8: Coach Client Management Logic
  // ==========================================

  void reviewClientChange({
    required String clientId,
    required String changeId,
    required bool keep,
  }) {
    final clientIndex = _coachClients.indexWhere((c) => c.id == clientId);
    if (clientIndex == -1) return;

    final client = _coachClients[clientIndex];
    final updatedChanges = client.changesToReview.map((c) {
      if (c.id == changeId) {
        return c.copyWith(
          reviewStatus: keep
              ? ChangeReviewStatus.kept
              : ChangeReviewStatus.reverted,
        );
      }
      return c;
    }).toList();

    _coachClients[clientIndex] = client.copyWith(
      changesToReview: updatedChanges,
    );
    storageService?.setCoachClients(_coachClients);
    notifyListeners();
  }

  void keepAllClientChanges(String clientId) {
    final clientIndex = _coachClients.indexWhere((c) => c.id == clientId);
    if (clientIndex == -1) return;

    final client = _coachClients[clientIndex];
    final updatedChanges = client.changesToReview.map((c) {
      return c.copyWith(reviewStatus: ChangeReviewStatus.kept);
    }).toList();

    _coachClients[clientIndex] = client.copyWith(
      changesToReview: updatedChanges,
    );
    storageService?.setCoachClients(_coachClients);
    notifyListeners();
  }

  void inviteClient({
    required String clientName,
    required String initialPlanName,
  }) {
    final initials = clientName
        .split(' ')
        .map((part) => part.isNotEmpty ? part[0].toUpperCase() : '')
        .take(2)
        .join();

    final newClient = CoachClient(
      id: 'client-${DateTime.now().millisecondsSinceEpoch}',
      name: clientName,
      initials: initials.isEmpty ? 'CL' : initials,
      activePlanName: initialPlanName,
      lastTrainedDate: 'Invite sent · not joined yet',
      status: ClientStatus.pendingInvite,
      blockCurrentWeek: 1,
      blockTotalWeeks: 12,
      blockSessionsDone: 0,
      blockSessionsTotal: 0,
      prsThisWeek: 0,
    );

    _coachClients = List.from(_coachClients)..add(newClient);
    storageService?.setCoachClients(_coachClients);
    notifyListeners();
  }

  void removeClient(String clientId) {
    _coachClients = _coachClients.where((c) => c.id != clientId).toList();
    storageService?.setCoachClients(_coachClients);
    notifyListeners();
  }

  void assignPlanToClients({
    required String planName,
    required List<String> clientIds,
    required bool startAfterCurrentBlock,
  }) {
    _coachClients = _coachClients.map((client) {
      if (clientIds.contains(client.id)) {
        if (!startAfterCurrentBlock) {
          return client.copyWith(activePlanName: planName, blockCurrentWeek: 1);
        } else {
          // Queued for next block: keeps current plan until block completes
          return client;
        }
      }
      return client;
    }).toList();
    storageService?.setCoachClients(_coachClients);
    notifyListeners();
  }

  // Turn 8f/8j: Client leaves coach
  void leaveCoach() {
    _clientCoachRelationship = _clientCoachRelationship.copyWith(
      hasCoach: false,
    );
    // Client keeps everything + 7 days Pro trial
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: SubscriptionTier.trial,
      trialStartDate: DateTime.now(),
      renewalDate: DateTime.now().add(const Duration(days: 7)),
    );
    storageService?.setClientCoachRelationship(_clientCoachRelationship);
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  void joinCoach({required String coachName, String coachInitials = 'AK'}) {
    _clientCoachRelationship = ClientCoachRelationship(
      hasCoach: true,
      coachName: coachName,
      coachInitials: coachInitials,
      coachingSinceDate: 'today',
      recentCoachActions: const ['Started you on Full Body 3×'],
      appliedCoachChanges: const [],
    );
    // Clients get Pro free while coached
    _subscriptionInfo = _subscriptionInfo.copyWith(
      tier: SubscriptionTier.pro,
      monthlyPrice: 0.0,
      yearlyPrice: 0.0,
    );
    storageService?.setClientCoachRelationship(_clientCoachRelationship);
    storageService?.setSubscriptionInfo(_subscriptionInfo);
    notifyListeners();
  }

  // Calendar methods
  void selectCalendarDate(DateTime date) {
    _selectedCalendarDate = date;
    _syncCalendarHistory();
    notifyListeners();
  }

  void previousCalendarMonth() {
    _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month - 1, 1);
    _syncCalendarHistory();
    notifyListeners();
  }

  void nextCalendarMonth() {
    _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month + 1, 1);
    _syncCalendarHistory();
    notifyListeners();
  }

  /// A session logged on [date], for the calendar grid cell.
  PastSession? getSessionForDate(DateTime date) {
    PastSession? match;
    for (final session in _calendarMonthSessions) {
      if (session.date.year == date.year &&
          session.date.month == date.month &&
          session.date.day == date.day) {
        match = session;
      }
    }
    return match;
  }

  /// Every session logged on the selected date, oldest first. Two-a-days are
  /// real.
  List<PastSession> get selectedDaySessions => _selectedDaySessions;

  PastSession? get selectedDaySession =>
      _selectedDaySessions.isEmpty ? null : _selectedDaySessions.last;

  /// Persists an edited past day back into its [WorkoutSessionLog].
  void updatePastSession(PastSession updatedSession) {
    final index = _sessionLogs.indexWhere((l) => l.id == updatedSession.id);
    if (index == -1) return;
    final updatedLog = updatedSession.applyTo(_sessionLogs[index]);
    _sessionLogs = List.from(_sessionLogs)..[index] = updatedLog;
    storageService?.updateWorkoutSessionLog(updatedLog);
    syncDelegate?.sessionSaved(updatedLog);
    _refreshHistoryViews();
    notifyListeners();
  }

  /// Removes one logged session here and on the server. The tombstone keeps a
  /// pull from bringing it back before the delete lands.
  void deleteSession(String sessionId) {
    final before = _sessionLogs.length;
    _sessionLogs = _sessionLogs.where((l) => l.id != sessionId).toList();
    if (_sessionLogs.length == before) return;
    storageService?.deleteWorkoutSessionLog(sessionId);
    storageService?.addSessionTombstone(sessionId);
    syncDelegate?.sessionDeleted(sessionId);
    _refreshHistoryViews();
    notifyListeners();
  }

  /// Adds server sessions this device does not have, e.g. after a reinstall or
  /// a recovery-code restore. Local edits and tombstones win.
  void mergeServerSessions(List<WorkoutSessionLog> sessions) {
    if (sessions.isEmpty) return;
    final tombstones =
        storageService?.getSessionTombstones() ?? const <String>[];
    final byId = <String, WorkoutSessionLog>{
      for (final log in _sessionLogs) log.id: log,
    };
    var added = false;
    for (final session in sessions) {
      if (tombstones.contains(session.id) || byId.containsKey(session.id)) {
        continue;
      }
      byId[session.id] = session;
      added = true;
    }
    if (!added) return;
    _sessionLogs = byId.values.toList()
      ..sort((a, b) => a.endTime.compareTo(b.endTime));
    storageService?.setWorkoutSessionLogs(_sessionLogs);
    _refreshProgressFlags();
    _refreshHistoryViews();
    notifyListeners();
  }

  /// Applies a parsed backup. Sessions merge by id, the backup's active plan
  /// becomes active, and the plan it replaces is kept in Other plans. Returns
  /// false during an active workout.
  bool importBundle(ImportBundle bundle) {
    if (_isWorkoutActive) return false;

    final byId = <String, WorkoutSessionLog>{
      for (final log in _sessionLogs) log.id: log,
    };
    for (final log in bundle.sessionLogs) {
      byId[log.id] = log;
    }
    final logs = byId.values.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    final mergedPlans = <String, Plan>{
      for (final plan in _otherPlans) plan.id: plan,
      for (final plan in bundle.otherPlans) plan.id: plan,
    };
    final replaced = _currentPlan;
    if (replaced != null && replaced.id != bundle.activePlan.id) {
      mergedPlans[replaced.id] = replaced;
    }
    mergedPlans.remove(bundle.activePlan.id);

    final previousIds = {for (final log in _sessionLogs) log.id};
    _currentPlan = bundle.activePlan;
    _otherPlans = mergedPlans.values.toList();
    _sessionLogs = logs;
    _planStartedAt = bundle.planStartedAt ?? _now();
    _selectedWorkoutIndex = 0;
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;

    storageService?.setActivePlan(bundle.activePlan);
    storageService?.setOtherPlans(_otherPlans);
    storageService?.setWorkoutSessionLogs(logs);
    storageService?.setPlanStartedAt(_planStartedAt!);
    final unit = bundle.preferredUnit;
    if (unit != null) {
      _preferredUnit = unit;
      storageService?.setUnit(unit);
    }
    _refreshPlanMeta();
    _refreshProgressFlags();
    _refreshHistoryViews();
    for (final log in logs) {
      if (!previousIds.contains(log.id)) syncDelegate?.sessionSaved(log);
    }
    _planEdited();
    notifyListeners();
    return true;
  }

  // ==========================================
  // Plan changes & Undo (docs/spec/MVP.md §3.5, §5.4)
  // ==========================================

  /// Entry point for sync: adopts `change.after` as the active plan and
  /// records [change]. During a workout the plan swap is held until
  /// [finishWorkout]. Re-delivering a known change id is a no-op.
  void applyRemoteChange(PlanChange change) {
    if (_planChanges.any((c) => c.id == change.id)) return;
    _recordPlanChange(change);
    if (_isWorkoutActive) {
      _pendingRemoteChange = change;
      _heldServerPlan = null;
      storageService?.setPendingPlanChangeId(change.id);
    } else {
      _setActivePlan(_adoptedPlan(change));
    }
    notifyListeners();
  }

  /// Ids of the exercises [change] added or edited (set progress ignored).
  /// Empty when it brought a whole new plan (create_plan), which only gets
  /// the card-level Undo.
  Set<String> touchedExerciseIds(PlanChange change) {
    return _touchedByChange[change.id] ??= _diffExercises(change);
  }

  /// [touchedExerciseIds] of [latestAiChange] once it is applied.
  Set<String> get latestAiChangeExerciseIds {
    final change = latestAiChange;
    if (change == null || _pendingRemoteChange?.id == change.id) return {};
    return touchedExerciseIds(change);
  }

  static Set<String> _diffExercises(PlanChange change) {
    final before = change.before;
    if (before == null || before.id != change.after.id) return {};
    final workoutIds = {for (final w in before.workouts) w.id};
    if (!change.after.workouts.any((w) => workoutIds.contains(w.id))) {
      return {};
    }
    final previous = {
      for (final w in before.workouts)
        for (final e in w.exercises) e.id: _exerciseKey(e),
    };
    return {
      for (final w in change.after.workouts)
        for (final e in w.exercises)
          if (previous[e.id] != _exerciseKey(e)) e.id,
    };
  }

  /// The exercise template as JSON, without set progress or AI flags.
  static String _exerciseKey(Exercise e) {
    final json = e.toJson()
      ..remove('changedByAi')
      ..remove('aiChangeDescription');
    json['sets'] = [for (final s in e.sets) _clearedSet(s).toJson()];
    return jsonEncode(json);
  }

  /// `change.after` with AI flags cleared on exercises [change] did not touch,
  /// so flags from older changes do not pile up.
  Plan _adoptedPlan(PlanChange change) {
    final touched = touchedExerciseIds(change);
    if (touched.isEmpty) return change.after;
    return change.after.copyWith(
      workouts: change.after.workouts.map((w) {
        return w.copyWith(
          exercises: w.exercises.map((e) {
            if (touched.contains(e.id) || !e.changedByAi) return e;
            return e.withoutAiFlag();
          }).toList(),
        );
      }).toList(),
    );
  }

  /// Replaces the plan with the server copy (sync conflict, or a server-side
  /// change that is not an AI edit). Held until the workout finishes.
  void adoptServerPlan(Plan plan) {
    if (_isWorkoutActive) {
      _heldServerPlan = plan;
    } else {
      _setActivePlan(plan);
    }
    notifyListeners();
  }

  /// Restores `before` and marks the change undone. If [remoteUndo] is set it
  /// runs first and a plan it returns wins; if it throws nothing changes and
  /// this returns false (the hook reports the error to the user).
  Future<bool> undoChange(String changeId) async {
    final change = _findPlanChange(changeId);
    // A change that created the first plan has nothing to restore.
    if (change == null || change.undone || change.before == null) return false;
    final Plan? remotePlan;
    try {
      remotePlan = await remoteUndo?.call(change);
    } catch (e) {
      debugPrint('undoChange: $e');
      return false;
    }
    if (_pendingRemoteChange?.id == changeId) {
      // Never applied locally, so the active plan already matches `before`.
      _clearPendingRemoteChange();
      if (!isHoldingRemotePlan) _editedWhileHolding = false;
    } else {
      final restored = remotePlan ?? change.before!;
      _setActivePlan(
        _isWorkoutActive ? _withSetProgress(restored, _currentPlan) : restored,
      );
    }
    _replacePlanChange(change.copyWith(undone: true));
    notifyListeners();
    return true;
  }

  void dismissChange(String changeId) {
    final change = _findPlanChange(changeId);
    if (change == null) return;
    _replacePlanChange(change.copyWith(dismissed: true));
    notifyListeners();
  }

  PlanChange? _findPlanChange(String id) {
    for (final c in _planChanges) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _recordPlanChange(PlanChange change) {
    _planChanges = [..._planChanges, change];
    const max = LocalStorageService.maxPlanChanges;
    if (_planChanges.length > max) {
      _planChanges = _planChanges.sublist(_planChanges.length - max);
    }
    storageService?.setPlanChanges(_planChanges);
  }

  void _replacePlanChange(PlanChange change) {
    _planChanges = _planChanges
        .map((c) => c.id == change.id ? change : c)
        .toList();
    storageService?.setPlanChanges(_planChanges);
  }

  void _clearPendingRemoteChange() {
    _pendingRemoteChange = null;
    storageService?.setPendingPlanChangeId(null);
  }

  /// Replaces the whole active plan (remote change or undo) and persists it.
  void _setActivePlan(Plan plan) {
    final isNewPlan = _currentPlan?.id != plan.id;
    _currentPlan = plan;
    if (isNewPlan) {
      _planStartedAt = _now();
      storageService?.setPlanStartedAt(_planStartedAt!);
    }
    if (_selectedWorkoutIndex >= plan.workouts.length) {
      _selectedWorkoutIndex = 0;
    }
    storageService?.setActivePlan(plan);
    _refreshPlanMeta();
    _refreshProgressFlags();
  }

  /// [plan] with set progress copied from [from] by set id, so replacing the
  /// plan mid-workout keeps the sets already logged.
  Plan _withSetProgress(Plan plan, Plan? from) {
    if (from == null) return plan;
    final progress = <String, WorkoutSet>{
      for (final w in from.workouts)
        for (final e in w.exercises)
          for (final s in e.sets)
            if (s.isCompleted) s.id: s,
    };
    if (progress.isEmpty) return plan;
    return plan.copyWith(
      workouts: plan.workouts.map((w) {
        return w.copyWith(
          exercises: w.exercises.map((e) {
            return e.copyWith(
              sets: e.sets.map((s) {
                final p = progress[s.id];
                if (p == null) return s;
                return s.copyWith(
                  isCompleted: true,
                  actualWeight: p.actualWeight,
                  actualReps: p.actualReps,
                );
              }).toList(),
            );
          }).toList(),
        );
      }).toList(),
    );
  }

  void startWorkout() {
    final saved = _activeSession;
    if (saved != null) {
      if (_restoreActiveSession(saved)) {
        _startSessionTimer();
        notifyListeners();
        return;
      }
      _clearActiveSession();
    }

    final workout = selectedWorkout;
    if (workout == null) return;
    // Progress left over from a session that ended without a reset.
    _resetSetProgress(workout.id);
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;
    _isWorkoutActive = true;
    _workoutStartTime = _now();
    _activeSession = ActiveSession(
      workoutId: workout.id,
      startedAt: _workoutStartTime!,
      shortOnTime: _isShortOnTimeMode,
      shortWorkout: _isShortOnTimeMode ? _activeShortWorkout : null,
    );
    storageService?.setActiveSession(_activeSession!);
    _startSessionTimer();
    notifyListeners();
  }

  bool _restoreActiveSession(ActiveSession session) {
    final plan = _currentPlan;
    if (plan == null) return false;
    final index = plan.workouts.indexWhere((w) => w.id == session.workoutId);
    if (index == -1) return false;
    _activeSession = session;
    _workoutStartTime = session.startedAt;
    _isWorkoutActive = true;
    _selectedWorkoutIndex = index;
    _restTargetSeconds = session.restTargetSeconds;
    final restStartedAt = session.restStartedAt;
    if (session.restRunning && restStartedAt != null) {
      final elapsed = _now().difference(restStartedAt).inSeconds;
      if (elapsed >= _restTargetSeconds) {
        _restElapsedSeconds = _restTargetSeconds;
        _restStartedAt = null;
        _isRestRunning = false;
      } else {
        _restElapsedSeconds = 0;
        _restStartedAt = restStartedAt;
        _isRestRunning = true;
      }
    } else {
      _restElapsedSeconds = session.restElapsedSeconds.clamp(
        0,
        _restTargetSeconds,
      );
      _restStartedAt = null;
      _isRestRunning = false;
    }
    if (session.shortOnTime && session.shortWorkout != null) {
      _isShortOnTimeMode = true;
      _activeShortWorkout = session.shortWorkout;
    } else {
      _isShortOnTimeMode = false;
      _activeShortWorkout = null;
    }
    return true;
  }

  /// Runs [body] so the storage writes it issues commit together.
  void _atomically(void Function() body) {
    final svc = storageService;
    if (svc == null) return body();
    svc.atomically(body);
  }

  void _clearActiveSession() {
    _activeSession = null;
    _workoutStartTime = null;
    _isWorkoutActive = false;
    storageService?.clearActiveSession();
  }

  void finishWorkout() {
    _endSession();

    // The log, its sync upload and the end of the active session commit
    // together, so a kill cannot leave a saved log with a session that
    // restores and gets logged twice.
    final workout = selectedWorkout;
    _atomically(() {
      // Persist workout session log only when at least one set was completed.
      final completedSets = workout?.completedSets ?? 0;
      if (workout != null && _workoutStartTime != null && completedSets > 0) {
        final endTime = _now();
        final duration = sessionDurationSeconds;
        final completedSetLogs = <CompletedSetLog>[];
        double totalVolume = 0.0;

        for (final ex in workout.exercises) {
          for (final s in ex.sets) {
            if (s.isCompleted) {
              final weight = s.loggedWeight;
              final reps = s.loggedReps;
              // Stored weights are kg even when the set carries a display unit.
              final weightKg = weight;
              totalVolume += weightKg * reps;

              completedSetLogs.add(
                CompletedSetLog(
                  setId: s.id,
                  exerciseId: ex.id,
                  exerciseName: ex.name,
                  setNumber: s.setNumber,
                  weight: weight,
                  reps: reps,
                  unit: WeightUnit.kg,
                  completedAt: endTime,
                ),
              );
            }
          }
        }

        final sessionLog = WorkoutSessionLog(
          id: 'session-${_workoutStartTime!.millisecondsSinceEpoch}',
          workoutKey: workout.key,
          workoutTitle: workout.title,
          startTime: _workoutStartTime!,
          endTime: endTime,
          durationSeconds: duration,
          totalVolumeKg: totalVolume,
          totalSets: completedSetLogs.length,
          completedSets: completedSetLogs,
        );

        _sessionLogs.add(sessionLog);
        storageService?.saveWorkoutSessionLog(sessionLog);
        syncDelegate?.sessionSaved(sessionLog);
      } else if (workout != null && completedSets == 0) {
        _pendingMessage = 'No sets logged';
      }
      _clearActiveSession();
    });

    _applyHeldPlan();
    // The log has the sets; the plan goes back to its template.
    if (workout != null) _resetSetProgress(workout.id);
    _clearShortOnTimeSession();
    // The finished workout is behind the user now; show the next one.
    _selectedWorkoutIndex = _nextWorkoutIndex();
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;
    _refreshProgressFlags();
    _refreshHistoryViews();
    notifyListeners();
  }

  /// Leaves the active workout without logging it (backing out of the
  /// logger): set progress is reset and a held server plan applies now.
  void discardWorkout() {
    if (!_isWorkoutActive) return;
    _endSession();
    _clearActiveSession();
    final workout = selectedWorkout;
    _applyHeldPlan();
    if (workout != null) _resetSetProgress(workout.id);
    _clearShortOnTimeSession();
    notifyListeners();
  }

  /// A short-on-time variant lasts one session.
  void _clearShortOnTimeSession() {
    _isShortOnTimeMode = false;
    _activeShortWorkout = null;
  }

  void _endSession() {
    _isWorkoutActive = false;
    _sessionTimer?.cancel();
    _restTimer?.cancel();
    _restStartedAt = null;
    _isRestRunning = false;
  }

  /// Keeps the rest countdown in the saved session, so an app kill mid-rest
  /// resumes at the real elapsed time instead of losing it.
  void _persistActiveSession() {
    final session = _activeSession;
    if (session == null) return;
    _activeSession = ActiveSession(
      workoutId: session.workoutId,
      startedAt: session.startedAt,
      shortOnTime: session.shortOnTime,
      shortWorkout: session.shortWorkout,
      restStartedAt: _restStartedAt,
      restElapsedSeconds: _isRestRunning
          ? _restElapsedSeconds
          : restElapsedSeconds,
      restTargetSeconds: _restTargetSeconds,
      restRunning: _isRestRunning,
    );
    storageService?.setActiveSession(_activeSession!);
  }

  /// A remote plan that arrived mid-workout applies now (§5.5).
  void _applyHeldPlan() {
    final applied = isHoldingRemotePlan;
    final pending = _pendingRemoteChange;
    if (pending != null) {
      _clearPendingRemoteChange();
      _setActivePlan(_adoptedPlan(pending));
    }
    final held = _heldServerPlan;
    if (held != null) {
      _heldServerPlan = null;
      _setActivePlan(held);
    }
    if (applied && _editedWhileHolding) {
      _pendingMessage = 'Plan updated from server';
    }
    _editedWhileHolding = false;
  }

  /// Clears completion and actuals on every set of [workoutId] and persists.
  void _resetSetProgress(String workoutId) {
    final plan = _currentPlan;
    if (plan == null) return;
    var changed = false;
    final workouts = plan.workouts.map((w) {
      if (w.id != workoutId) return w;
      return w.copyWith(
        exercises: w.exercises.map((e) {
          if (!e.sets.any(_hasProgress)) return e;
          changed = true;
          return e.copyWith(sets: e.sets.map(_clearedSet).toList());
        }).toList(),
      );
    }).toList();
    if (!changed) return;
    _currentPlan = plan.copyWith(workouts: workouts);
    storageService?.setActivePlan(_currentPlan!);
  }

  static bool _hasProgress(WorkoutSet s) =>
      s.isCompleted || s.actualWeight != null || s.actualReps != null;

  static WorkoutSet _clearedSet(WorkoutSet s) => WorkoutSet(
    id: s.id,
    setNumber: s.setNumber,
    targetWeight: s.targetWeight,
    targetReps: s.targetReps,
    unit: s.unit,
  );

  void _startSessionTimer() {
    _sessionTimer?.cancel();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      tickClocks();
    });
  }

  /// Recomputes the clocks from wall time and stops the rest timer at target.
  /// UI rebuilds every second while a session or rest timer is running.
  void tickClocks() {
    if (_isRestRunning && restElapsedSeconds >= _restTargetSeconds) {
      _restElapsedSeconds = _restTargetSeconds;
      _restStartedAt = null;
      _restTimer?.cancel();
      _isRestRunning = false;
      if (_notificationPreferences.restTimerCompletion) {
        HapticFeedback.mediumImpact();
      }
      _persistActiveSession();
    }
    notifyListeners();
  }

  @visibleForTesting
  void tickClocksForTest() => tickClocks();

  void toggleRestTimer() {
    if (_isRestRunning) {
      _restElapsedSeconds = restElapsedSeconds;
      _restStartedAt = null;
      _restTimer?.cancel();
      _isRestRunning = false;
    } else {
      if (_restElapsedSeconds >= _restTargetSeconds) _restElapsedSeconds = 0;
      _restStartedAt = _now().subtract(Duration(seconds: _restElapsedSeconds));
      _isRestRunning = true;
      _restTimer?.cancel();
      _restTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        tickClocks();
      });
    }
    _persistActiveSession();
    notifyListeners();
  }

  void resetRestTimer([int? newTargetSeconds]) {
    _restTimer?.cancel();
    _restStartedAt = null;
    _isRestRunning = false;
    _restElapsedSeconds = 0;
    if (newTargetSeconds != null) {
      _restTargetSeconds = newTargetSeconds;
    }
    _persistActiveSession();
    notifyListeners();
  }

  void toggleSetCompleted({required String exerciseId, required String setId}) {
    final workout = selectedWorkout;
    if (workout == null) return;

    final wasResting = _isRestRunning;
    final restBefore = restElapsedSeconds;
    var completedOnThisTap = false;

    final updatedExercises = workout.exercises.map((ex) {
      if (ex.id == exerciseId) {
        final updatedSets = ex.sets.map((s) {
          if (s.id == setId) {
            final nextCompleted = !s.isCompleted;
            if (nextCompleted) {
              completedOnThisTap = true;
              // Trigger rest timer
              resetRestTimer(ex.restTargetSeconds);
              toggleRestTimer();
            }
            return s.copyWith(isCompleted: nextCompleted);
          }
          return s;
        }).toList();

        // Warn only when a strength set is finished before the rest that
        // started after the previous set has reached its target.
        if (completedOnThisTap &&
            wasResting &&
            DomainCalculations.isEarlyStrengthSet(
              role: ex.role,
              restElapsedSeconds: restBefore,
              targetRestSeconds: ex.restTargetSeconds,
            ) &&
            coachingTipsEnabled &&
            !isTipDismissed('early_rest_tip')) {
          _showEarlyRestTip = true;
          _earlyRestTipMessage = 'Galpin recommendation: 3-5 min rest between heavy strength sets for full ATP recovery';
        }

        return ex.copyWith(sets: updatedSets);
      }
      return ex;
    }).toList();

    _updateSessionWorkout(workout.copyWith(exercises: updatedExercises));
    _advanceFocusIndexIfNeeded();
    notifyListeners();
  }

  void updateSetDetails({
    required String exerciseId,
    required String setId,
    required double weight,
    required int reps,
    required bool markCompleted,
  }) {
    final workout = selectedWorkout;
    if (workout == null) return;

    final updatedExercises = workout.exercises.map((ex) {
      if (ex.id == exerciseId) {
        final updatedSets = ex.sets.map((s) {
          if (s.id == setId) {
            if (markCompleted) {
              resetRestTimer(ex.restTargetSeconds);
              toggleRestTimer();
            }
            return s.copyWith(
              actualWeight: weight,
              actualReps: reps,
              isCompleted: markCompleted ? true : s.isCompleted,
            );
          }
          return s;
        }).toList();
        return ex.copyWith(sets: updatedSets);
      }
      return ex;
    }).toList();

    _updateSessionWorkout(workout.copyWith(exercises: updatedExercises));
    if (markCompleted) {
      _advanceFocusIndexIfNeeded();
    }
    notifyListeners();
  }

  void completeCurrentFocusSet() {
    final workout = selectedWorkout;
    if (workout == null || workout.exercises.isEmpty) return;

    final next = _firstIncompleteSet(workout);
    if (next == null) {
      if (_isWorkoutActive) finishWorkout();
      return;
    }
    toggleSetCompleted(exerciseId: next.exerciseId, setId: next.setId);
  }

  /// First set still open, scanning from the top. Null when the workout is done.
  ({String exerciseId, String setId})? _firstIncompleteSet(Workout workout) {
    for (final exercise in workout.exercises) {
      for (final set in exercise.sets) {
        if (!set.isCompleted) {
          return (exerciseId: exercise.id, setId: set.id);
        }
      }
    }
    return null;
  }

  void _advanceFocusIndexIfNeeded() {
    final workout = selectedWorkout;
    if (workout == null) return;

    // Find the first uncompleted set across exercises
    for (int e = 0; e < workout.exercises.length; e++) {
      final ex = workout.exercises[e];
      for (int s = 0; s < ex.sets.length; s++) {
        if (!ex.sets[s].isCompleted) {
          _focusExerciseIndex = e;
          _focusSetIndex = s;
          return;
        }
      }
    }
  }

  /// A local edit to the plan template (not set progress): push it.
  void _planEdited() {
    if (isHoldingRemotePlan) _editedWhileHolding = true;
    syncDelegate?.planEdited();
  }

  /// Set progress for the workout being trained. A short-on-time session is a
  /// one-off variant: its progress lives on [_activeShortWorkout] only and
  /// never touches the saved plan (or triggers a plan push).
  void _updateSessionWorkout(Workout updatedWorkout) {
    if (_isShortOnTimeMode && _activeShortWorkout != null) {
      _activeShortWorkout = updatedWorkout;
      final session = _activeSession;
      if (session != null && session.shortOnTime) {
        _activeSession = session.copyWith(
          shortOnTime: true,
          shortWorkout: updatedWorkout,
        );
        _persistActiveSession();
      }
      return;
    }
    _updateCurrentWorkout(updatedWorkout);
  }

  void _updateCurrentWorkout(Workout updatedWorkout) {
    if (_currentPlan == null) return;

    final updatedWorkouts = _currentPlan!.workouts.map((w) {
      return w.id == updatedWorkout.id ? updatedWorkout : w;
    }).toList();

    _currentPlan = _currentPlan!.copyWith(workouts: updatedWorkouts);
    if (_currentPlan != null) {
      storageService?.setActivePlan(_currentPlan!);
    }
  }

  // Turn 9a: Onboarding methods
  /// False when a workout is in progress. On a re-run the plan it replaces is
  /// archived first, so "Start suggested plan" cannot silently drop it.
  bool completeOnboarding({Plan? chosenPlan}) {
    if (_isWorkoutActive) return false;
    final wasOnboarded = _isOnboardingComplete;
    _isOnboardingComplete = true;
    if (chosenPlan != null) {
      final current = _currentPlan;
      if (wasOnboarded &&
          current != null &&
          current.id != chosenPlan.id &&
          current.workouts.any((w) => w.exercises.isNotEmpty)) {
        _archivePlan(current);
      }
      _currentPlan = chosenPlan;
      _planStartedAt = _now();
      _selectedWorkoutIndex = 0;
      storageService?.setActivePlan(chosenPlan);
      storageService?.setPlanStartedAt(_planStartedAt!);
      _refreshPlanMeta();
      _refreshProgressFlags();
      _planEdited();
    }
    storageService?.setOnboardingComplete(true);
    notifyListeners();
    return true;
  }

  void resetOnboarding() {
    _isOnboardingComplete = false;
    storageService?.setOnboardingComplete(false);
    notifyListeners();
  }

  bool startBlankPlan() {
    return completeOnboarding(chosenPlan: SeedData.createBlankPlan());
  }

  /// Starts a blank plan. A plan with exercises moves to Other plans first;
  /// the caller decides whether to ask before calling this.
  void startNewPlan({String? name, int? totalWeeks, String? sourceCitation}) {
    if (_isWorkoutActive) return;
    final current = _currentPlan;
    if (current != null &&
        current.workouts.any((w) => w.exercises.isNotEmpty)) {
      _archivePlan(current);
    }
    // A fresh id keeps a blank plan archived earlier from colliding with this
    // one, so activating the old plan cannot drop the new one.
    _currentPlan = SeedData.createBlankPlan().copyWith(
      id: 'plan-${_now().microsecondsSinceEpoch}-${_planSequence++}',
      name: name,
      totalWeeks: totalWeeks,
      sourceCitation: sourceCitation,
    );
    _planStartedAt = _now();
    storageService?.setPlanStartedAt(_planStartedAt!);
    _selectedWorkoutIndex = 0;
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;
    storageService?.setActivePlan(_currentPlan!);
    _planEdited();
    notifyListeners();
  }

  /// Swaps [plan] in from Other plans and re-archives the plan it replaces.
  void activatePlan(Plan plan) {
    if (_isWorkoutActive) return;
    final current = _currentPlan;
    final remaining = _otherPlans.where((p) => p.id != plan.id).toList();
    if (current != null && current.id != plan.id) {
      remaining.removeWhere((p) => p.id == current.id);
      remaining.add(current);
    }
    _currentPlan = plan;
    _otherPlans = remaining;
    _planStartedAt = _now();
    storageService?.setPlanStartedAt(_planStartedAt!);
    _selectedWorkoutIndex = 0;
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;
    storageService?.setActivePlan(plan);
    storageService?.setOtherPlans(_otherPlans);
    _refreshPlanMeta();
    _refreshProgressFlags();
    _planEdited();
    notifyListeners();
  }

  /// Removes one workout, refusing to leave the plan with none.
  bool deleteWorkout(String workoutId) {
    if (_isWorkoutActive) return false;
    final plan = _currentPlan;
    if (plan == null || plan.workouts.length <= 1) return false;
    final workouts = plan.workouts.where((w) => w.id != workoutId).toList();
    if (workouts.length == plan.workouts.length) return false;
    _currentPlan = plan.copyWith(workouts: workouts);
    if (_selectedWorkoutIndex >= workouts.length) {
      _selectedWorkoutIndex = workouts.length - 1;
    }
    _focusExerciseIndex = 0;
    _focusSetIndex = 0;
    storageService?.setActivePlan(_currentPlan!);
    _planEdited();
    notifyListeners();
    return true;
  }

  void _archivePlan(Plan plan) {
    _otherPlans = [..._otherPlans.where((p) => p.id != plan.id), plan];
    storageService?.setOtherPlans(_otherPlans);
  }

  bool startSuggestedPlan() {
    return completeOnboarding(chosenPlan: SeedData.createGalpinFullBodyPlan());
  }

  // Turn 9g: Workout Editor methods
  void renameWorkout(String workoutId, String newTitle) {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final updatedWorkouts = _currentPlan!.workouts.map((w) {
      if (w.id == workoutId) {
        return w.copyWith(title: newTitle);
      }
      return w;
    }).toList();
    _currentPlan = _currentPlan!.copyWith(workouts: updatedWorkouts);
    storageService?.setActivePlan(_currentPlan!);
    _planEdited();
    notifyListeners();
  }

  void reorderExercises(String workoutId, int oldIndex, int newIndex) {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final workout = _currentPlan!.workouts.firstWhere(
      (w) => w.id == workoutId,
      orElse: () => _currentPlan!.workouts.first,
    );
    final exercises = List<Exercise>.from(workout.exercises);
    if (oldIndex < 0 || oldIndex >= exercises.length) return;
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    final item = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, item);

    _updateCurrentWorkout(workout.copyWith(exercises: exercises));
    _planEdited();
    notifyListeners();
  }

  void deleteExercise(String workoutId, String exerciseId) {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final workout = _currentPlan!.workouts.firstWhere(
      (w) => w.id == workoutId,
      orElse: () => _currentPlan!.workouts.first,
    );
    final updatedExercises = workout.exercises
        .where((e) => e.id != exerciseId)
        .toList();
    _updateCurrentWorkout(workout.copyWith(exercises: updatedExercises));
    _planEdited();
    notifyListeners();
  }

  void insertExercise(String workoutId, int index, Exercise exercise) {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final workout = _currentPlan!.workouts.firstWhere(
      (w) => w.id == workoutId,
      orElse: () => _currentPlan!.workouts.first,
    );
    final updatedExercises = List<Exercise>.from(workout.exercises);
    if (index >= 0 && index <= updatedExercises.length) {
      updatedExercises.insert(index, exercise);
    } else {
      updatedExercises.add(exercise);
    }
    _updateCurrentWorkout(workout.copyWith(exercises: updatedExercises));
    _planEdited();
    notifyListeners();
  }

  // Turn 9h: Add Exercise
  void addExerciseToWorkout({
    required String workoutId,
    required String name,
    required ExerciseRole role,
    required int setsCount,
    required int repsCount,
    required int restSeconds,
    double weightKg = 0,
  }) {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final workout = _currentPlan!.workouts.firstWhere(
      (w) => w.id == workoutId,
      orElse: () => _currentPlan!.workouts.first,
    );

    final exerciseId = 'ex-${DateTime.now().millisecondsSinceEpoch}';
    final meta = _exerciseMeta(
      sets: setsCount,
      reps: repsCount,
      weightKg: weightKg,
      restSeconds: restSeconds,
    );

    final sets = List.generate(
      setsCount,
      (i) => _targetSet(
        id: '$exerciseId-s$i',
        setNumber: i + 1,
        reps: repsCount,
        weightKg: weightKg,
      ),
    );

    final newExercise = Exercise(
      id: exerciseId,
      name: name,
      role: role,
      meta: meta,
      restTargetSeconds: restSeconds,
      sets: sets,
      weeksInPlan: 1,
    );

    final updatedExercises = List<Exercise>.from(workout.exercises)
      ..add(newExercise);
    _updateCurrentWorkout(workout.copyWith(exercises: updatedExercises));
    _planEdited();
    notifyListeners();
  }

  /// Replaces one exercise's plan targets. Retained set ids stay the same so
  /// the logger keeps pointing at the same rows; every set loses its actuals.
  void updateExercise({
    required String workoutId,
    required String exerciseId,
    required ExerciseDraft draft,
  }) {
    if (_isWorkoutActive) return;
    final plan = _currentPlan;
    if (plan == null) return;
    final workout = plan.workouts.firstWhere(
      (w) => w.id == workoutId,
      orElse: () => plan.workouts.first,
    );
    final index = workout.exercises.indexWhere((e) => e.id == exerciseId);
    if (index == -1) return;

    final exercise = workout.exercises[index];
    final setCount = draft.sets.clamp(1, 20);
    final reps = draft.reps.clamp(1, 100);
    final weightKg = draft.weightKg < 0 ? 0.0 : draft.weightKg;
    final restSeconds = draft.restSeconds.clamp(0, 600);
    final sets = List.generate(setCount, (i) {
      return _targetSet(
        id: i < exercise.sets.length
            ? exercise.sets[i].id
            : '${exercise.id}-s$i',
        setNumber: i + 1,
        reps: reps,
        weightKg: weightKg,
      );
    });

    final updated = exercise.copyWith(
      name: draft.name,
      role: draft.role,
      meta: _exerciseMeta(
        sets: setCount,
        reps: reps,
        weightKg: weightKg,
        restSeconds: restSeconds,
      ),
      restTargetSeconds: restSeconds,
      sets: sets,
      canProgress: false,
    );

    final exercises = List<Exercise>.from(workout.exercises)..[index] = updated;
    _updateCurrentWorkout(workout.copyWith(exercises: exercises));
    _planEdited();
    notifyListeners();
  }

  static WorkoutSet _targetSet({
    required String id,
    required int setNumber,
    required int reps,
    required double weightKg,
  }) {
    return WorkoutSet(
      id: id,
      setNumber: setNumber,
      targetWeight: weightKg,
      targetReps: reps,
      unit: WeightUnit.kg,
    );
  }

  /// "4×4 · 100 kg" in the preferred unit, or the rest target when there is
  /// no weight yet.
  String _exerciseMeta({
    required int sets,
    required int reps,
    required double weightKg,
    required int restSeconds,
  }) {
    final displayWeight = _preferredUnit == WeightUnit.kg
        ? weightKg
        : WeightUnit.kg.toLb(weightKg);
    final weight = displayWeight % 1 == 0
        ? displayWeight.toInt().toString()
        : displayWeight.toStringAsFixed(1);
    final detail = weightKg > 0
        ? '$weight ${_preferredUnit.label}'
        : formatDuration(restSeconds);
    return '$sets×$reps · $detail';
  }

  // Turn 9f: Add new workout to current plan
  void createNewWorkoutInCurrentPlan() {
    if (_isWorkoutActive) return;
    if (_currentPlan == null) return;
    final nextLetter = String.fromCharCode(
      'A'.codeUnitAt(0) + _currentPlan!.workouts.length,
    );
    final newWorkout = Workout(
      id: 'workout-${nextLetter.toLowerCase()}-${DateTime.now().millisecondsSinceEpoch}',
      key: nextLetter,
      title: 'Workout $nextLetter',
      subtitle: _currentPlan!.name,
      estimatedMinutes: 60,
      exercises: [],
    );
    final updatedWorkouts = List<Workout>.from(_currentPlan!.workouts)
      ..add(newWorkout);
    _currentPlan = _currentPlan!.copyWith(workouts: updatedWorkouts);
    storageService?.setActivePlan(_currentPlan!);
    _planEdited();
    notifyListeners();
  }

  // ==========================================
  // History derived from the storage queries
  // ==========================================

  /// Marks derived history caches dirty and reloads them. With storage the
  /// reads go through [LocalStorageService.getWorkoutSessionLogsBetween] and
  /// [LocalStorageService.getCompletedSetsForExercise]; without it they fall
  /// back to [_sessionLogs].
  void _refreshHistoryViews() {
    _historyRevision++;
    _calendarHistoryKey = '';
    _syncCalendarHistory();
    _refreshProgressHistory();
  }

  /// Test hook only: [setStateForTest] can inject logs that are not in storage.
  void _refreshHistoryViewsFromMemory() {
    _historyRevision++;
    _calendarHistoryKey = '';
    _syncCalendarHistoryFromMemory();
    _weeklySetsByMuscle = _countWeeklySets(
      _sessionLogs,
      _now().subtract(const Duration(days: 7)),
    );
    _e1rmEntries = _computeE1rmEntries(_sessionLogs);
  }

  void _syncCalendarHistoryFromMemory() {
    final month = _calendarMonth;
    final date = _selectedCalendarDate;
    _calendarMonthSessions = _pastSessionsBetweenSync(
      DateTime(month.year, month.month, 1),
      DateTime(month.year, month.month + 1, 1),
    );
    if (date == null) {
      _selectedDaySessions = const [];
    } else {
      final day = DateTime(date.year, date.month, date.day);
      _selectedDaySessions = _pastSessionsBetweenSync(
        day,
        day.add(const Duration(days: 1)),
      );
    }
    _calendarHistoryKey = _calendarHistoryId(month, date);
  }

  String _calendarHistoryId(DateTime month, DateTime? date) =>
      '$_historyRevision|${month.year}-${month.month}|'
      '${date?.toIso8601String()}';

  void _syncCalendarHistory() {
    final month = _calendarMonth;
    final date = _selectedCalendarDate;
    final key = _calendarHistoryId(month, date);
    if (key == _calendarHistoryKey) return;
    _calendarHistoryKey = key;
    if (storageService == null) {
      _syncCalendarHistoryFromMemory();
      return;
    }
    _calendarMonthSessions = const [];
    _selectedDaySessions = const [];
    _calendarLoad = _loadCalendarHistory(key, month, date);
  }

  Future<void> _loadCalendarHistory(
    String key,
    DateTime month,
    DateTime? date,
  ) async {
    try {
      final monthSessions = await pastSessionsForMonth(month);
      final daySessions = date == null
          ? const <PastSession>[]
          : await sessionsForDate(date);
      if (_disposed || _calendarHistoryKey != key) return;
      _calendarMonthSessions = monthSessions;
      _selectedDaySessions = daySessions;
      notifyListeners();
    } catch (_) {
      // A background refresh may lose its store during teardown; allow a
      // later notification to try again if the view is still alive.
      if (!_disposed && _calendarHistoryKey == key) _calendarHistoryKey = '';
    }
  }

  Future<List<WorkoutSessionLog>> _historyBetween(
    DateTime from,
    DateTime to,
  ) async {
    final svc = storageService;
    if (svc != null) return svc.getWorkoutSessionLogsBetween(from, to);
    return _sessionLogs
        .where((l) => !l.startTime.isBefore(from) && l.startTime.isBefore(to))
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  /// Every completed set of one exercise, oldest first. [exerciseId] normally
  /// comes from an [Exercise] in the current plan.
  Future<List<CompletedSetLog>> completedSetsForExercise(
    String exerciseId,
  ) async {
    final svc = storageService;
    if (svc != null) return svc.getCompletedSetsForExercise(exerciseId);
    return [
      for (final log in _sessionLogs)
        ...log.completedSets.where((s) => s.exerciseId == exerciseId),
    ]..sort((a, b) => a.completedAt.compareTo(b.completedAt));
  }

  /// Sets for [exercise] by id, keeping only the movement with its current
  /// name (a swapped exercise keeps its id in the plan). If that id has no
  /// sets for this name, fall back to matching the name in history so an
  /// exercise re-added under a new id still finds its old logs.
  Future<List<CompletedSetLog>> _setsForExercise(Exercise exercise) async {
    final needle = exercise.name.trim().toLowerCase();
    final byId = await completedSetsForExercise(exercise.id);
    final sameName = byId
        .where((s) => s.exerciseName.trim().toLowerCase() == needle)
        .toList();
    if (sameName.isNotEmpty) return sameName;
    return [
      for (final log in _sessionLogs)
        ...log.completedSets.where(
          (s) => s.exerciseName.trim().toLowerCase() == needle,
        ),
    ]..sort((a, b) => a.completedAt.compareTo(b.completedAt));
  }

  /// Best e1RM per exercise name from sets logged before [from], limited to
  /// the exercise ids that appear in [rangeLogs] (for PR badges in a range).
  Future<Map<String, double>> _priorBestBefore(
    DateTime from,
    Iterable<WorkoutSessionLog> rangeLogs,
  ) async {
    final ids = {
      for (final log in rangeLogs)
        for (final set in log.completedSets) set.exerciseId,
    };
    if (ids.isEmpty) return const {};
    final best = <String, double>{};
    for (final id in ids) {
      for (final set in await completedSetsForExercise(id)) {
        _recordPriorBest(best, from, set);
      }
    }
    return best;
  }

  Map<String, double> _priorBestBeforeSync(
    DateTime from,
    Iterable<WorkoutSessionLog> rangeLogs,
  ) {
    final ids = {
      for (final log in rangeLogs)
        for (final set in log.completedSets) set.exerciseId,
    };
    final best = <String, double>{};
    if (ids.isEmpty) return best;
    for (final log in _sessionLogs) {
      for (final set in log.completedSets) {
        if (!ids.contains(set.exerciseId)) continue;
        _recordPriorBest(best, from, set);
      }
    }
    return best;
  }

  void _recordPriorBest(
    Map<String, double> best,
    DateTime from,
    CompletedSetLog set,
  ) {
    if (!set.completedAt.isBefore(from) || set.reps > 5) return;
    final e1rm = DomainCalculations.calculateE1RM(
      weight: set.weight,
      reps: set.reps,
    );
    if (e1rm > (best[set.exerciseName] ?? 0)) {
      best[set.exerciseName] = e1rm;
    }
  }

  List<PastSession> _pastSessionsBetweenSync(DateTime from, DateTime to) {
    final logs =
        _sessionLogs
            .where(
              (l) => !l.startTime.isBefore(from) && l.startTime.isBefore(to),
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return PastSession.fromLogs(
      logs,
      priorBestByName: _priorBestBeforeSync(from, logs),
    );
  }

  /// Sessions in [from, to), oldest first, with PR badges compared against
  /// history before [from].
  Future<List<PastSession>> pastSessionsBetween(
    DateTime from,
    DateTime to,
  ) async {
    final logs = await _historyBetween(from, to);
    final prior = await _priorBestBefore(from, logs);
    return PastSession.fromLogs(logs, priorBestByName: prior);
  }

  Future<List<PastSession>> pastSessionsForMonth(DateTime month) {
    return pastSessionsBetween(
      DateTime(month.year, month.month, 1),
      DateTime(month.year, month.month + 1, 1),
    );
  }

  /// Every session logged on [date], oldest first. Two-a-days are real.
  Future<List<PastSession>> sessionsForDate(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return pastSessionsBetween(day, day.add(const Duration(days: 1)));
  }

  /// All past sessions, oldest first.
  Future<List<PastSession>> loadPastSessions() async {
    final logs = await _historyBetween(DateTime(2000), DateTime(3000));
    return PastSession.fromLogs(logs);
  }

  /// Number of sessions logged in [month], for the settings summary.
  Future<int> sessionCountForMonth(DateTime month) async {
    final logs = await _historyBetween(
      DateTime(month.year, month.month, 1),
      DateTime(month.year, month.month + 1, 1),
    );
    return logs.length;
  }

  /// "last: 80×6" for the top set of the latest logged session that included
  /// [exercise], formatted for its stored sets.
  Future<String?> lastSessionHintFor(Exercise exercise) async {
    final sets = await _setsForExercise(exercise);
    return _formatSessionHint(sets);
  }

  /// "last: 80×6" for the top set of the latest logged session that included
  /// [exerciseName], or null if never logged.
  Future<String?> lastSessionHint(String exerciseName) async {
    final needle = exerciseName.trim().toLowerCase();
    final plan = _currentPlan;
    if (plan != null) {
      for (final workout in plan.workouts) {
        for (final exercise in workout.exercises) {
          if (exercise.name.trim().toLowerCase() == needle) {
            final sets = await _setsForExercise(exercise);
            if (sets.isNotEmpty) return _formatSessionHint(sets);
          }
        }
      }
    }
    // Historical sets logged under a name no longer in the current plan.
    final sets = [
      for (final log in _sessionLogs)
        ...log.completedSets.where(
          (s) => s.exerciseName.trim().toLowerCase() == needle,
        ),
    ]..sort((a, b) => a.completedAt.compareTo(b.completedAt));
    return _formatSessionHint(sets);
  }

  String? _formatSessionHint(List<CompletedSetLog> sets) {
    if (sets.isEmpty) return null;
    final latestAt = sets.last.completedAt;
    final latest = sets.where((s) => s.completedAt == latestAt).toList()
      ..sort((a, b) => b.weight.compareTo(a.weight));
    if (latest.isEmpty) return null;
    final top = latest.first;
    final kg = top.weight;
    final w = _preferredUnit == WeightUnit.kg ? kg : WeightUnit.kg.toLb(kg);
    final weightStr = w % 1 == 0 ? w.toInt().toString() : w.toStringAsFixed(1);
    return 'last: $weightStr×${top.reps}';
  }

  void _refreshProgressHistory() {
    final revision = _historyRevision;
    final svc = storageService;
    if (svc == null) {
      final cutoff = _now().subtract(const Duration(days: 7));
      _weeklySetsByMuscle = _countWeeklySets(_sessionLogs, cutoff);
      _e1rmEntries = _computeE1rmEntries(_sessionLogs);
      return;
    }
    _progressLoad = _loadProgressHistory(revision);
  }

  /// Waits for the current background history refresh, for tests that read
  /// the synchronous caches right after construction.
  @visibleForTesting
  Future<void> waitForHistory() async {
    await _calendarLoad;
    await _progressLoad;
  }

  Future<void> _loadProgressHistory(int revision) async {
    final svc = storageService;
    if (svc == null) return;
    try {
      final cutoff = _now().subtract(const Duration(days: 7));
      // Starting one day earlier catches a session that started before the
      // cutoff and ended after it (the old endTime filter counted it).
      final weekLogs = await svc.getWorkoutSessionLogsBetween(
        cutoff.subtract(const Duration(days: 1)),
        DateTime(3000),
      );
      final allLogs = await svc.getWorkoutSessionLogsBetween(
        DateTime(2000),
        DateTime(3000),
      );
      if (_disposed || revision != _historyRevision) return;
      _weeklySetsByMuscle = _countWeeklySets(weekLogs, cutoff);
      _e1rmEntries = _computeE1rmEntries(allLogs);
      notifyListeners();
    } catch (_) {
      // A background refresh may lose its store during teardown.
    }
  }

  Map<MuscleGroup, int> _countWeeklySets(
    Iterable<WorkoutSessionLog> logs,
    DateTime cutoff,
  ) {
    final counts = {for (final m in MuscleGroup.values) m: 0};
    for (final log in logs) {
      if (log.endTime.isBefore(cutoff)) continue;
      for (final s in log.completedSets) {
        final group = DomainCalculations.muscleGroupFor(s.exerciseName);
        if (group != null) counts[group] = counts[group]! + 1;
      }
    }
    return counts;
  }

  List<E1rmEntry> _computeE1rmEntries(List<WorkoutSessionLog> logs) {
    final sorted = List<WorkoutSessionLog>.from(logs)
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final best = <String, double>{};
    final previousBest = <String, double>{};
    for (final log in sorted) {
      final sessionBest = <String, double>{};
      for (final s in log.completedSets) {
        if (s.reps > 5) continue;
        final e1rm = DomainCalculations.calculateE1RM(
          weight: s.weight,
          reps: s.reps,
        );
        if (e1rm > (sessionBest[s.exerciseName] ?? 0)) {
          sessionBest[s.exerciseName] = e1rm;
        }
      }
      sessionBest.forEach((name, value) {
        if (best.containsKey(name)) previousBest[name] = best[name]!;
        if (value > (best[name] ?? 0)) best[name] = value;
      });
    }
    final entries = best.entries
        .map(
          (e) => E1rmEntry(
            exerciseName: e.key,
            e1rmKg: e.value,
            deltaKg: previousBest.containsKey(e.key)
                ? e.value - previousBest[e.key]!
                : null,
          ),
        )
        .toList();
    entries.sort((a, b) => b.e1rmKg.compareTo(a.e1rmKg));
    return entries;
  }

  /// Working sets per muscle group over the last 7 days.
  Map<MuscleGroup, int> get weeklySetsByMuscle => _weeklySetsByMuscle;

  /// Best e1RM per exercise from sets of <=5 reps, highest first. The delta
  /// compares the latest session with the best of all sessions before it.
  List<E1rmEntry> get e1rmEntries => _e1rmEntries;

  /// 1-based training week: weeks since the first logged session, else 1.
  int get currentTrainingWeek => currentPlanWeek;

  List<String> getExerciseHistoryNames() {
    final names = <String>{};
    if (_currentPlan != null) {
      for (final w in _currentPlan!.workouts) {
        for (final e in w.exercises) {
          names.add(e.name);
        }
      }
    }
    for (final log in _sessionLogs) {
      for (final s in log.completedSets) {
        names.add(s.exerciseName);
      }
    }
    return names.toList();
  }

  String formatDuration(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// "JUST NOW", "2 MIN AGO", "3 H AGO", "4 D AGO" (AI change card header).
  String relativeTimeLabel(DateTime time, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(time);
    if (diff.inMinutes < 1) return 'JUST NOW';
    if (diff.inHours < 1) return '${diff.inMinutes} MIN AGO';
    if (diff.inDays < 1) return '${diff.inHours} H AGO';
    return '${diff.inDays} D AGO';
  }

  String get restTimerDisplay {
    final target = formatDuration(_restTargetSeconds);
    if (isRestComplete) return 'REST DONE · $target';
    return 'REST ${formatDuration(restElapsedSeconds)} / $target';
  }

  @override
  void dispose() {
    _disposed = true;
    _storageErrors?.cancel();
    _sessionTimer?.cancel();
    _restTimer?.cancel();
    super.dispose();
  }
}
