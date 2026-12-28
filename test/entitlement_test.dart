import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/sync_delegate.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

class FakeSyncDelegate implements SyncDelegate {
  Entitlement trial = Entitlement(
    tier: SubscriptionTier.trial,
    trialEndsAt: DateTime.now().add(const Duration(days: 7)),
    canWrite: true,
    trialAvailable: false,
  );
  List<HeldAiEdit> edits = [];
  Plan? appliedPlan;
  String? dismissed;
  String? recovered;
  int trialStarts = 0;
  int verified = 0;

  @override
  bool get isConfigured => true;
  @override
  String get serverOrigin => 'https://api.test';
  @override
  bool get isRegistered => true;

  @override
  Future<Entitlement> startTrial() async {
    trialStarts++;
    return trial;
  }

  @override
  Future<Entitlement> verifyPurchase({
    required String platform,
    required String productId,
    required String receipt,
  }) async {
    verified++;
    return trial;
  }

  @override
  Future<Entitlement?> fetchEntitlement() async => trial;
  @override
  Future<List<HeldAiEdit>> listHeldEdits() async => edits;
  @override
  Future<Plan?> applyHeldEdit(String id) async => appliedPlan;
  @override
  Future<void> dismissHeldEdit(String id) async => dismissed = id;

  @override
  Future<String?> createRecoveryCode() async => 'wpr_test';
  @override
  Future<bool> recoverAccount(String code) async {
    recovered = code;
    return code.startsWith('wpr_');
  }

  // Unused by these tests.
  @override
  void planEdited() {}
  @override
  void sessionSaved(WorkoutSessionLog log) {}
  @override
  void sessionDeleted(String id) {}
  @override
  Future<NewAiConnection> connectAi({
    required String clientName,
    required bool canWrite,
  }) async => throw UnimplementedError();
  @override
  Future<List<ConnectedAi>> listAis() async => [];
  @override
  Future<ConnectedAi> setAiWriteAccess(String id, bool canWrite) async =>
      throw UnimplementedError();
  @override
  Future<void> revokeAi(String id) async {}
  @override
  Future<void> revokeAllAis() async {}
  @override
  Future<bool> deleteAccount() async => true;
}

void main() {
  group('Entitlement', () {
    test('maps the server tier and write permission', () {
      final free = Entitlement.fromJson({
        'tier': 'free',
        'canWrite': false,
        'trialAvailable': true,
      });
      expect(free.tier, SubscriptionTier.free);
      expect(free.canWrite, isFalse);
      expect(free.trialAvailable, isTrue);

      final pro = Entitlement.fromJson({
        'tier': 'pro',
        'periodEndsAt': '2027-01-01T00:00:00.000Z',
        'canWrite': true,
      });
      expect(pro.tier, SubscriptionTier.pro);
      expect(pro.canWrite, isTrue);
      expect(pro.periodEndsAt, isNotNull);
    });

    test('counts trial days from the server end date', () {
      final info = SubscriptionInfo(
        tier: SubscriptionTier.trial,
        trialEndsAt: DateTime.now().add(const Duration(days: 7)),
      );
      expect(info.trialDaysRemaining, 7);
      expect(info.trialDayCurrent, 1);

      final ending = SubscriptionInfo(
        tier: SubscriptionTier.trial,
        trialEndsAt: DateTime.now().add(const Duration(hours: 2)),
      );
      expect(ending.trialDaysRemaining, 1);
    });

    test('a plain app starts on Free and cannot edit plans', () {
      final vm = WorkoutViewModel();
      expect(vm.subscriptionTier, SubscriptionTier.free);
      expect(vm.canEditPlans, isFalse);
      expect(vm.hasActiveSubscription, isFalse);
    });
  });

  group('Subscription wiring', () {
    test('setEntitlement drives the paywall state', () {
      final vm = WorkoutViewModel();
      vm.setEntitlement(
        Entitlement(
          tier: SubscriptionTier.trial,
          trialEndsAt: DateTime.now().add(const Duration(days: 7)),
          canWrite: true,
          trialAvailable: false,
        ),
      );
      expect(vm.subscriptionTier, SubscriptionTier.trial);
      expect(vm.canEditPlans, isTrue);
      expect(vm.subscriptionInfo.trialDaysRemaining, 7);

      vm.setEntitlement(Entitlement.free);
      expect(vm.subscriptionTier, SubscriptionTier.free);
      expect(vm.canEditPlans, isFalse);
    });

    test('beginTrial asks the server and applies its answer', () async {
      final delegate = FakeSyncDelegate();
      final vm = WorkoutViewModel(syncDelegate: delegate);
      final started = await vm.beginTrial(cycle: BillingCycle.monthly);
      expect(started, isTrue);
      expect(delegate.trialStarts, 1);
      expect(vm.subscriptionTier, SubscriptionTier.trial);
      expect(vm.subscriptionInfo.billingCycle, BillingCycle.monthly);
    });

    test(
      'purchasePro falls back to the server trial without a store',
      () async {
        final delegate = FakeSyncDelegate();
        final vm = WorkoutViewModel(syncDelegate: delegate);
        final outcome = await vm.purchasePro(BillingCycle.yearly);
        expect(outcome, PurchaseOutcome.trialStarted);
        expect(delegate.trialStarts, 1);
      },
    );

    test(
      'applying a held edit adopts the server plan and clears the card',
      () async {
        final delegate = FakeSyncDelegate();
        final vm = WorkoutViewModel(syncDelegate: delegate);
        delegate.edits = [
          HeldAiEdit(
            id: 'held-1',
            aiName: 'Claude',
            summary: 'Back squat 4×4 → 4×3',
            details: 'Heavier triples',
            timestamp: DateTime.now(),
          ),
        ];
        vm.setHeldEdits(delegate.edits);
        expect(vm.heldAiEdit?.id, 'held-1');

        delegate.appliedPlan = vm.currentPlan;
        final applied = await vm.applyHeldEdit(vm.heldAiEdit!);
        expect(applied, isTrue);
        expect(vm.heldAiEdit, isNull);
      },
    );

    test('recovery delegates to the account service', () async {
      final delegate = FakeSyncDelegate();
      final vm = WorkoutViewModel(syncDelegate: delegate);
      expect(await vm.recoverAccount('wpr_abc'), isTrue);
      expect(delegate.recovered, 'wpr_abc');
      expect(await vm.recoverAccount('nope'), isFalse);
    });
  });
}
