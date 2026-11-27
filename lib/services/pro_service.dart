import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'app_state_service.dart';

/// One-time "Remove ads" purchase via Google Play / App Store.
///
/// Create a non-consumable product with id [productId] in Play Console and
/// App Store Connect before release.
class ProService {
  static final ProService _instance = ProService._internal();
  factory ProService() => _instance;
  ProService._internal();

  static const String productId = 'remove_ads';

  final ValueNotifier<ProductDetails?> product = ValueNotifier(null);
  final ValueNotifier<String?> error = ValueNotifier(null);
  StreamSubscription<List<PurchaseDetails>>? _sub;

  /// Call once at startup (non-blocking).
  Future<void> init() async {
    if (kIsWeb || _sub != null) return;
    final iap = InAppPurchase.instance;
    _sub = iap.purchaseStream.listen(_onPurchases,
        onError: (Object e) => error.value = e.toString());
    try {
      if (!await iap.isAvailable()) return;
      final resp = await iap.queryProductDetails({productId});
      if (resp.productDetails.isNotEmpty) {
        product.value = resp.productDetails.first;
      }
    } catch (e) {
      debugPrint('IAP init failed: $e');
    }
  }

  Future<void> buy() async {
    final p = product.value;
    if (p == null) {
      error.value = 'Store unavailable. Try again later.';
      return;
    }
    error.value = null;
    await InAppPurchase.instance
        .buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
  }

  /// Asks the store for earlier purchases; if the store can't be reached
  /// (offline, no Play services), says so instead of throwing.
  Future<void> restore() async {
    error.value = null;
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (e) {
      debugPrint('Restore failed: $e');
      error.value = "The store isn't available right now. Try again later.";
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != productId) continue;
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await AppStateService().setPro(true);
        case PurchaseStatus.error:
          error.value = p.error?.message ?? 'Purchase failed';
        case PurchaseStatus.pending:
        case PurchaseStatus.canceled:
          break;
      }
      if (p.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(p);
      }
    }
  }
}
