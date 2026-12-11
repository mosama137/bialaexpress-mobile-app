part of 'storage_service.dart';

/// Cart, cart recipient fallback, recent shipping recipients, and temporary
/// prescription draft persistence for [StorageService].
mixin _StorageCartMixin on ChangeNotifier {
  SharedPreferences get _prefs;
  int? getUserId();

  static const String _cartKey = 'shop_cart';
  static const String _cartRecipientNameKey = 'shop_cart_recipient_name';
  static const String _cartRecipientPhoneKey = 'shop_cart_recipient_phone';
  static const String _cartRecipientAddressKey = 'shop_cart_recipient_address';
  static const String _cartRecipientNotesKey = 'shop_cart_recipient_notes';
  static const String _cartRecipientFallbackKey =
      'shop_cart_recipient_fallback_v2';
  static const String _shippingRecipientsPrefix = 'shipping_recipients_v1_';
  static const int _shippingRecipientsLimit = 8;
  static const String _prescriptionDraftPrefix = 'prescription_draft_v1_';
  static const Duration _prescriptionDraftTtl = Duration(hours: 24);

  /// Recent shipping recipients for the store quick-add flow. Scoped to the
  /// signed-in account so switching users never leaks recipients.
  String get _shippingRecipientsKey =>
      '$_shippingRecipientsPrefix${getUserId() ?? 'guest'}';

  List<Map<String, String>> getShippingRecipients() {
    final raw = _prefs.getString(_shippingRecipientsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (entry) => {
              'name': '${entry['name'] ?? ''}',
              'phone': '${entry['phone'] ?? ''}',
              'address': '${entry['address'] ?? ''}',
            },
          )
          .where((entry) => entry['phone']!.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveShippingRecipient({
    required String name,
    required String phone,
    required String address,
  }) async {
    final trimmedPhone = phone.trim();
    final trimmedName = name.trim();
    if (trimmedPhone.isEmpty || trimmedName.isEmpty) return;
    final entry = {
      'name': trimmedName,
      'phone': trimmedPhone,
      'address': address.trim(),
    };
    final recipients = getShippingRecipients()
      ..removeWhere((item) => item['phone'] == trimmedPhone);
    recipients.insert(0, entry);
    if (recipients.length > _shippingRecipientsLimit) {
      recipients.removeRange(_shippingRecipientsLimit, recipients.length);
    }
    await _prefs.setString(_shippingRecipientsKey, jsonEncode(recipients));
  }

  /// Persists the shop cart as a raw JSON string (encoding is the caller's job).
  Future<void> saveCartJson(String json) async {
    await _prefs.setString(_cartKey, json);
  }

  String? getCartJson() => _prefs.getString(_cartKey);

  Future<void> clearCart() async {
    await _prefs.remove(_cartKey);
  }

  String get _prescriptionDraftKey =>
      '$_prescriptionDraftPrefix${getUserId() ?? 'guest'}';

  /// Persists a recently uploaded temporary prescription URL so it survives
  /// app restarts even before being attached to a pharmacy place in the cart.
  Future<void> savePrescriptionDraft(String imgUrl) async {
    final trimmed = imgUrl.trim();
    if (trimmed.isEmpty) {
      await clearPrescriptionDraft();
      return;
    }
    await _prefs.setString(
      _prescriptionDraftKey,
      jsonEncode({
        'imgUrl': trimmed,
        'savedAtMs': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  String? getPrescriptionDraftUrl() {
    final raw = _prefs.getString(_prescriptionDraftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      final url = decoded['imgUrl']?.toString().trim();
      final savedAtMs = decoded['savedAtMs'];
      if (url == null || url.isEmpty || savedAtMs is! int) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      final ageMs = DateTime.now().millisecondsSinceEpoch - savedAtMs;
      if (ageMs < 0 || ageMs > _prescriptionDraftTtl.inMilliseconds) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      return url;
    } catch (_) {
      unawaited(clearPrescriptionDraft());
      return null;
    }
  }

  Future<void> clearPrescriptionDraft() async {
    await _prefs.remove(_prescriptionDraftKey);
  }

  /// Persists the shop cart's recipient form fields (name/phone/address/notes)
  /// so they survive navigating away from the cart screen or an app restart.
  Future<void> saveCartRecipientInfo({
    required String name,
    required String phone,
    required String address,
    required String notes,
  }) async {
    await Future.wait([
      _prefs.setString(_cartRecipientNameKey, name),
      _prefs.setString(_cartRecipientPhoneKey, phone),
      _prefs.setString(_cartRecipientAddressKey, address),
      _prefs.setString(_cartRecipientNotesKey, notes),
      _prefs.setBool(_cartRecipientFallbackKey, true),
    ]);
  }

  bool get _hasCartRecipientFallback =>
      _prefs.getBool(_cartRecipientFallbackKey) ?? false;
  String? getCartRecipientName() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientNameKey)
      : null;
  String? getCartRecipientPhone() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientPhoneKey)
      : null;
  String? getCartRecipientAddress() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientAddressKey)
      : null;
  String? getCartRecipientNotes() => _prefs.getString(_cartRecipientNotesKey);

  Future<void> saveCartNotes(String notes) async {
    await _prefs.setString(_cartRecipientNotesKey, notes);
  }

  String? getCartNotes() => _prefs.getString(_cartRecipientNotesKey);

  Future<void> clearCartRecipientInfo() async {
    await Future.wait([
      _prefs.remove(_cartRecipientNameKey),
      _prefs.remove(_cartRecipientPhoneKey),
      _prefs.remove(_cartRecipientAddressKey),
      _prefs.remove(_cartRecipientNotesKey),
      _prefs.remove(_cartRecipientFallbackKey),
    ]);
  }
}
