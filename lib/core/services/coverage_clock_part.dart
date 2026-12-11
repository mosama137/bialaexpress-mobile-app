part of 'coverage_controller.dart';

const _maxCoverageAccuracyMeters = 2500.0;
const _maxCoverageFixAge = Duration(minutes: 15);
const _reducedAccuracyQuickTimeout = Duration(seconds: 5);
const _stageMediumTimeout = Duration(seconds: 25);
const _stageHighTimeout = Duration(seconds: 30);
const _stageLowFallbackTimeout = Duration(seconds: 20);
const _serverClockDeadband = Duration(seconds: 5);

const _httpMonths = <String, int>{
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final _rfc1123DatePattern = RegExp(
  r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+GMT$',
);

DateTime? _parseHttpDate(String? raw) {
  if (raw == null) return null;
  final match = _rfc1123DatePattern.firstMatch(raw.trim());
  if (match == null) return null;
  final month = _httpMonths[match.group(2)!.toLowerCase()];
  if (month == null) return null;
  final day = int.tryParse(match.group(1)!);
  final year = int.tryParse(match.group(3)!);
  final hour = int.tryParse(match.group(4)!);
  final minute = int.tryParse(match.group(5)!);
  final second = int.tryParse(match.group(6)!);
  if (day == null ||
      year == null ||
      hour == null ||
      minute == null ||
      second == null ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  return DateTime.utc(year, month, day, hour, minute, second);
}

Duration _parseServerClockOffset(Headers? headers, {DateTime? now}) {
  final serverTime = _parseHttpDate(headers?.value('date'));
  if (serverTime == null) return Duration.zero;
  final deviceNow = (now ?? DateTime.now()).toUtc();
  final offset = serverTime.difference(deviceNow);
  if (offset.abs() < _serverClockDeadband) return Duration.zero;
  return offset;
}

/// Validates a fix timestamp against the API freshness window (<= 15 min old,
/// <= 30 s future) and returns a server-aligned UTC timestamp when the device
/// clock is skewed. Returns null when stale or implausibly future under both
/// device and server clocks.
@visibleForTesting
DateTime? resolveCoverageCapturedAt(
  DateTime fixTimestamp, {
  Duration clockOffset = Duration.zero,
  DateTime? now,
}) {
  final deviceNow = (now ?? DateTime.now()).toUtc();
  final fixUtc = fixTimestamp.toUtc();
  final serverNow = deviceNow.add(clockOffset);

  bool inWindow(Duration age) =>
      age <= _maxCoverageFixAge && age >= const Duration(seconds: -30);

  final serverAge = serverNow.difference(fixUtc);
  if (inWindow(serverAge)) {
    return fixUtc;
  }

  if (clockOffset != Duration.zero) {
    final deviceAge = deviceNow.difference(fixUtc);
    if (inWindow(deviceAge)) {
      return serverNow.subtract(deviceAge);
    }
  }

  return null;
}

bool _hasValidCoordinates(Position position) =>
    position.latitude.isFinite &&
    position.latitude.abs() <= 90 &&
    position.longitude.isFinite &&
    position.longitude.abs() <= 180;
