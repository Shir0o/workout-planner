import '../domain/models/models.dart';

/// One source of truth for what the paywall shows and what the stores sell.
/// The store product ids must match App Store Connect and Play Console.
class Pricing {
  const Pricing._();

  static const double monthly = 4.99;
  static const double yearly = 29.99;
  static const int trialDays = 7;

  static const String monthlyProductId = 'forma_pro_monthly';
  static const String yearlyProductId = 'forma_pro_yearly';

  static String productId(BillingCycle cycle) =>
      cycle == BillingCycle.yearly ? yearlyProductId : monthlyProductId;

  static String priceLabel(BillingCycle cycle) =>
      cycle == BillingCycle.yearly ? r'$29.99' : r'$4.99';

  static String perPeriodLabel(BillingCycle cycle) =>
      cycle == BillingCycle.yearly ? r'$29.99/yr' : r'$4.99/mo';

  static String cycleLabel(BillingCycle cycle) =>
      cycle == BillingCycle.yearly ? 'Yearly' : 'Monthly';

  static double price(BillingCycle cycle) =>
      cycle == BillingCycle.yearly ? yearly : monthly;

  /// $29.99 against twelve monthly payments of $4.99.
  static String get yearlyDiscountLabel => '−50%';
}
