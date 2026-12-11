import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Single source of truth for the backend base URL and every API path used
/// by this app (captain + client + store). Build with
/// `--dart-define-from-file=.env` (or explicit `--dart-define=...`).
class ApiConfig {
  ApiConfig._();

  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _definedAppToken = String.fromEnvironment('APP_TOKEN');
  static const String _definedPrivacyPolicyUrl =
      String.fromEnvironment('PRIVACY_POLICY_URL');

  static String _read(String defined, String key) {
    final trimmed = defined.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (dotenv.isInitialized) {
      return (dotenv.env[key] ?? '').trim();
    }
    return '';
  }

  static String get baseUrl {
    final raw = _read(_definedBaseUrl, 'API_BASE_URL');
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }
  static String get appToken => _read(_definedAppToken, 'APP_TOKEN');

  static String get privacyPolicyUrl {
    final explicit = _read(_definedPrivacyPolicyUrl, 'PRIVACY_POLICY_URL');
    if (explicit.isNotEmpty) return explicit;
    final parsed = Uri.tryParse(baseUrl);
    if (parsed != null && parsed.scheme == 'https' && parsed.host.isNotEmpty) {
      return Uri(
        scheme: parsed.scheme,
        host: parsed.host,
        port: parsed.hasPort ? parsed.port : null,
        path: '/privacy',
      ).toString();
    }
    return '';
  }
}

class ApiEndpoints {
  ApiEndpoints._();

  // Auth
  static const String appCheck = '/auth/app-check';
  static const String maintenanceStatus = '/auth/maintenance-status';
  static const String publicCustomerService = '/auth/customer-service';
  static const String publicServiceAreas = '/auth/service-areas';
  static const String requestOtp = '/auth/otp/request';
  static const String verifyOtp = '/auth/otp/verify';
  static const String completeRegistration = '/auth/register/complete';
  static const String refreshToken = '/auth/refresh-token';
  static const String deleteAccount = '/auth/delete-user';
  static const String logout = '/auth/logout';
  static const String updateProfile = '/auth/user';
  static const String refreshFcmToken = '/auth/refresh-fcmtoken';
  static const String switchRole = '/auth/switch-role';

  // Client
  static const String clientCoverageCheck = '/client/coverage-check';
  static const String clientServiceAreas = '/client/service-areas';
  static const String clientPricing = '/client/pricing';
  static const String clientShippingVehicles = '/client/shipping-vehicles';
  static const String clientAds = '/client/ads';
  static const String clientStores = '/client/stores';
  static const String clientProducts = '/client/products';
  static const String clientProductOffers = '/client/products/offers';
  static const String clientCheckPromo = '/client/check-promo';
  // Note: 'cusomer' typo matches the live backend route exactly — do not "fix" it here.
  static const String customerService = '/client/cusomer-service';
  static const String clientBusyStatus = '/client/busy-status';
  static const String clientUploadPrescription = '/client/upload-prescription';

  // Orders — client
  static const String orderClient = '/order/client';
  static const String orderClientCancel = '/order/client/cancel';

  // Captain
  static const String captainStats = '/captain/stats';
  static const String captainStatus = '/captain/status';
  static const String captainStores = '/captain/stores';

  // Orders — captain
  static const String orderCaptain = '/order/captain';
  static const String captainOrderAccept = '/order/captain/accept';
  static const String captainOrderReject = '/order/captain/reject';
  static const String captainOrderDelivered = '/order/captain/delivered';
  static const String captainOrderOnTheWay = '/order/captain/on-the-way';
  static const String captainShopStatus = '/order/captain/shop/status';

  // Store
  static const String storeProfile = '/store/profile';
  static const String storeOrders = '/store/orders';
  static String storeOrderPrepared(int shopOrderId) =>
      '/store/orders/$shopOrderId/prepared';
  static const String storeSubcategories = '/store/subcategories';
  static const String storeProducts = '/store/products';
  static const String storeProductStatus = '/store/products/status';
  static String storeProductById(int id) => '/store/products/$id';
  static String storeProductOffer(int id) => '/store/products/$id/offer';
}
