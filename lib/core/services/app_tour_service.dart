import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks which screen-specific onboarding tours have already been shown,
/// so [AppTourMixin] only triggers a given tour once per install.
///
/// Screens don't touch [SharedPreferences] directly — they pass a unique
/// tour id (e.g. `'home_screen_tour'`) and this service owns the storage
/// key format and read/write logic, matching [StorageService]'s pattern.
@lazySingleton
class AppTourService {
  final SharedPreferences _prefs;

  AppTourService(this._prefs);

  static const _keyPrefix = 'tour_completed_';

  bool isCompleted(String tourId) =>
      _prefs.getBool('$_keyPrefix$tourId') ?? false;

  Future<void> markCompleted(String tourId) =>
      _prefs.setBool('$_keyPrefix$tourId', true);

  /// Clears one tour's completed flag, or every tour's if [tourId] is
  /// omitted — for a debug "replay tours" menu item, not used in normal flow.
  Future<void> reset([String? tourId]) async {
    if (tourId != null) {
      await _prefs.remove('$_keyPrefix$tourId');
      return;
    }
    final tourKeys = _prefs.getKeys().where((k) => k.startsWith(_keyPrefix));
    for (final key in tourKeys.toList()) {
      await _prefs.remove(key);
    }
  }
}
