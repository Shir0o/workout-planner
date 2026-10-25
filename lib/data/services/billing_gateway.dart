import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../config/pricing.dart';
import '../../domain/models/models.dart';

/// A purchase the server can verify. iOS sends the app receipt, Android the
/// subscription purchase token.
class StorePurchase {
  final String platform;
  final String productId;
  final String receipt;

  const StorePurchase({
    required this.platform,
    required this.productId,
    required this.receipt,
  });
}

/// Thin wrapper over the store so the view model and tests never touch a
/// plugin directly.
abstract class BillingGateway {
  bool get isSupported;

  /// Returns null when the store is unavailable, the product is not configured,
  /// or the user cancelled.
  Future<StorePurchase?> purchase(BillingCycle cycle);

  Future<StorePurchase?> restore();
}

/// The real store: StoreKit on iOS, Play Billing on Android.
class InAppPurchaseGateway implements BillingGateway {
  final InAppPurchase _store;
  final Duration timeout;

  InAppPurchaseGateway({
    InAppPurchase? store,
    this.timeout = const Duration(minutes: 5),
  }) : _store = store ?? InAppPurchase.instance;

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<ProductDetails?> _product(BillingCycle cycle) async {
    if (!isSupported || !await _store.isAvailable()) return null;
    final response = await _store.queryProductDetails({
      Pricing.productId(cycle),
    });
    return response.productDetails.isEmpty
        ? null
        : response.productDetails.first;
  }

  StorePurchase? _toPurchase(PurchaseDetails details) {
    final receipt = details.verificationData.serverVerificationData;
    if (receipt.isEmpty) return null;
    return StorePurchase(
      platform: _platform,
      productId: details.productID,
      receipt: receipt,
    );
  }

  /// Waits for the first terminal event for [productId].
  Future<StorePurchase?> _awaitPurchase(
    String productId,
    Future<bool> Function() start,
  ) async {
    final completer = Completer<StorePurchase?>();
    final subscription = _store.purchaseStream.listen((purchases) async {
      for (final purchase in purchases) {
        if (purchase.productID != productId) continue;
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            await _store.completePurchase(purchase);
            if (!completer.isCompleted) {
              completer.complete(_toPurchase(purchase));
            }
          case PurchaseStatus.error:
          case PurchaseStatus.canceled:
            if (!completer.isCompleted) completer.complete(null);
          case PurchaseStatus.pending:
            break;
        }
      }
    });

    final started = await start();
    if (!started) {
      await subscription.cancel();
      return null;
    }
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      return null;
    } finally {
      await subscription.cancel();
    }
  }

  @override
  Future<StorePurchase?> purchase(BillingCycle cycle) async {
    try {
      final product = await _product(cycle);
      if (product == null) return null;
      return await _awaitPurchase(
        product.id,
        () => _store.buyNonConsumable(
          purchaseParam: PurchaseParam(productDetails: product),
        ),
      );
    } catch (e) {
      debugPrint('billing: purchase failed: $e');
      return null;
    }
  }

  @override
  Future<StorePurchase?> restore() async {
    try {
      if (!isSupported || !await _store.isAvailable()) return null;
      final completer = Completer<StorePurchase?>();
      final subscription = _store.purchaseStream.listen((purchases) async {
        for (final purchase in purchases) {
          if (purchase.status != PurchaseStatus.restored &&
              purchase.status != PurchaseStatus.purchased) {
            continue;
          }
          await _store.completePurchase(purchase);
          if (!completer.isCompleted) completer.complete(_toPurchase(purchase));
        }
      });
      await _store.restorePurchases();
      try {
        return await completer.future.timeout(const Duration(seconds: 20));
      } on TimeoutException {
        return null;
      } finally {
        await subscription.cancel();
      }
    } catch (e) {
      debugPrint('billing: restore failed: $e');
      return null;
    }
  }
}
