import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

String _locale(BuildContext context) => Localizations.localeOf(context).toLanguageTag();

String formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(_locale(context)).format(date);

String formatTime(BuildContext context, DateTime date) =>
    DateFormat.Hm(_locale(context)).format(date);

String formatDateTime(BuildContext context, DateTime date) =>
    '${formatDate(context, date)} · ${formatTime(context, date)}';

/// A percentage for a 0–1 value, e.g. 0.912 → "91.2".
String formatPercent(BuildContext context, double value, {int decimals = 1}) =>
    NumberFormat.decimalPatternDigits(locale: _locale(context), decimalDigits: decimals)
        .format(value * 100);

String timeAgo(BuildContext context, DateTime date) {
  final AppLocalizations l = AppLocalizations.of(context);
  final Duration diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return l.timeJustNow;
  if (diff.inMinutes < 60) return l.timeMinutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return l.timeHoursAgo(diff.inHours);
  if (diff.inDays < 7) return l.timeDaysAgo(diff.inDays);
  return formatDate(context, date);
}

/// Shorter "time of day, or date" stamp used in the conversation list.
String chatStamp(BuildContext context, DateTime date) {
  final DateTime now = DateTime.now();
  final bool today = date.year == now.year && date.month == now.month && date.day == now.day;
  return today ? formatTime(context, date) : DateFormat.MMMd(_locale(context)).format(date);
}

String statusLabel(AppLocalizations l, String status) => switch (status) {
      'submitted' => l.statusSubmitted,
      'diagnosed' => l.statusDiagnosed,
      'reviewed' => l.statusReviewed,
      'closed' => l.statusClosed,
      _ => status,
    };

String initialsOf(String name) {
  final List<String> parts =
      name.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}
