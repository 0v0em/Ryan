import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

String formatDisplayDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMMd(Localizations.localeOf(context).toString()).format(date);

String formatDisplayDay(BuildContext context, DateTime date) {
  final label = formatDisplayDate(context, date);
  final today = DateUtils.dateOnly(DateTime.now());
  final l10n = AppLocalizations.of(context)!;
  if (DateUtils.isSameDay(date, today)) {
    return '${l10n.sideDrawerDateToday} · $label';
  }
  if (DateUtils.isSameDay(date, DateUtils.addDaysToDate(today, -1))) {
    return '${l10n.sideDrawerDateYesterday} · $label';
  }
  return label;
}

String formatDisplayTimestamp(
  BuildContext context,
  DateTime date, {
  bool seconds = false,
}) {
  final locale = Localizations.localeOf(context).toString();
  final time = seconds ? DateFormat.Hms(locale) : DateFormat.Hm(locale);
  return '${formatDisplayDate(context, date)} ${time.format(date)}';
}
