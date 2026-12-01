import 'floating_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:intl/intl.dart' show DateFormat;
import '../../core/app_brand.dart';
import '../../icons/lucide_adapter.dart';
import '../../theme/app_font_weights.dart';
import '../../theme/app_semantic_colors.dart';
import 'ios_tactile.dart';

DateTime _calendarDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);
DateTime _addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

Future<DateTime?> showIosDatePicker(
  BuildContext context, {
  required DateTime firstDate,
  required DateTime lastDate,
  required DateTime initialDate,
  String? title,
  bool Function(DateTime)? selectableDay,
}) {
  final useDialog =
      AppBrand.isVio ||
      (switch (defaultTargetPlatform) {
        TargetPlatform.macOS ||
        TargetPlatform.windows ||
        TargetPlatform.linux => true,
        _ => MediaQuery.sizeOf(context).width >= 720,
      });
  final normalizedInitial = _calendarDate(initialDate);
  if (useDialog) {
    return showDialog<DateTime>(
      context: context,
      builder: (context) {
        final panel = _IosDatePickerPanel(
          firstDate: firstDate,
          lastDate: lastDate,
          initialDate: normalizedInitial,
          title: title,
          selectableDay: selectableDay,
          desktop: true,
        );
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: AppBrand.isVio ? 16 : 24,
            vertical: 24,
          ),
          backgroundColor: Colors.transparent,
          child: AppBrand.isVio ? SingleChildScrollView(child: panel) : panel,
        );
      },
    );
  }

  return showFloatingPanel<DateTime>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _IosDatePickerPanel(
      firstDate: firstDate,
      lastDate: lastDate,
      initialDate: normalizedInitial,
      title: title,
      selectableDay: selectableDay,
    ),
  );
}

class _IosDatePickerPanel extends StatefulWidget {
  const _IosDatePickerPanel({
    required this.firstDate,
    required this.lastDate,
    required this.initialDate,
    this.title,
    this.selectableDay,
    this.desktop = false,
  });

  final String? title;
  final bool Function(DateTime)? selectableDay;
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime initialDate;
  final bool desktop;

  @override
  State<_IosDatePickerPanel> createState() => _IosDatePickerPanelState();
}

class _IosDatePickerPanelState extends State<_IosDatePickerPanel> {
  late DateTime _visibleMonth;
  late DateTime _selectedDate;
  var _mode = _CalendarPickerMode.day;

  @override
  void initState() {
    super.initState();
    _selectedDate = _calendarDate(widget.initialDate);
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final local = MaterialLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final showDays = _mode == _CalendarPickerMode.day;
    final content = Container(
      width: widget.desktop ? 360 : double.infinity,
      margin: widget.desktop
          ? EdgeInsets.zero
          : EdgeInsets.only(left: 12, right: 12, bottom: 12 + bottomInset),
      decoration: BoxDecoration(
        color: AppBrand.isVio ? cs.surface : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(
          AppBrand.isVio
              ? 16
              : widget.desktop
              ? 18
              : 22,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        key: const ValueKey('ios-date-picker-calendar'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.title case final title?)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  title,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

          Row(
            children: [
              _navigationButton(
                key: const ValueKey('ios-date-picker-prev-year'),
                previous: true,
                tooltip: showDays ? local.previousMonthTooltip : null,
                onTap: showDays
                    ? (_canShowPreviousMonth() ? () => _shiftMonth(-1) : null)
                    : (_canShowPreviousYear() ? () => _shiftYear(-1) : null),
              ),
              Expanded(
                child: Center(
                  child: IosCardPress(
                    key: const ValueKey('ios-date-picker-title'),
                    onTap: () => setState(() {
                      _mode = _mode == _CalendarPickerMode.day
                          ? _CalendarPickerMode.month
                          : _CalendarPickerMode.day;
                    }),
                    borderRadius: BorderRadius.circular(13),
                    baseColor: AppBrand.isVio
                        ? Colors.transparent
                        : cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    child: Text(
                      showDays
                          ? (AppBrand.isVio
                                    ? DateFormat.yMMMM(locale)
                                    : DateFormat('yyyy-MM'))
                                .format(_visibleMonth)
                          : DateFormat('yyyy').format(_visibleMonth),
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.9),
                        fontSize: AppBrand.isVio ? 17 : 15,
                        fontWeight: AppFontWeights.heavy,
                      ),
                    ),
                  ),
                ),
              ),
              _navigationButton(
                key: const ValueKey('ios-date-picker-next-year'),
                previous: false,
                tooltip: showDays ? local.nextMonthTooltip : null,
                onTap: showDays
                    ? (_canShowNextMonth() ? () => _shiftMonth(1) : null)
                    : (_canShowNextYear() ? () => _shiftYear(1) : null),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_mode == _CalendarPickerMode.day) ...[
            Row(
              children: [
                for (final label in _weekdayLabels(context))
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: AppBrand.isVio
                              ? cs.onSurfaceVariant
                              : cs.onSurface.withValues(alpha: 0.42),
                          fontSize: AppBrand.isVio ? 12 : 11,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            _MonthGrid(
              visibleMonth: _visibleMonth,
              selectedDate: _selectedDate,
              firstDate: _calendarDate(widget.firstDate),
              lastDate: _calendarDate(widget.lastDate),
              selectableDay: widget.selectableDay,
              onSelected: (date) {
                _selectedDate = date;
                Navigator.of(context).pop(date);
              },
            ),
          ] else
            _YearMonthGrid(
              visibleMonth: _visibleMonth,
              selectedDate: _selectedDate,
              firstDate: _calendarDate(widget.firstDate),
              lastDate: _calendarDate(widget.lastDate),
              onSelected: (month) {
                setState(() {
                  _visibleMonth = DateTime(_visibleMonth.year, month);
                  _mode = _CalendarPickerMode.day;
                });
              },
            ),
        ],
      ),
    );

    if (widget.desktop) return content;
    return SafeArea(top: false, child: content);
  }

  Widget _navigationButton({
    required Key key,
    required bool previous,
    required String? tooltip,
    required VoidCallback? onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    final reversed = Directionality.of(context) == TextDirection.rtl;
    final left = previous != reversed;
    final button = IosIconButton(
      key: key,
      icon: AppBrand.isVio
          ? (left ? Lucide.ArrowLeft : Lucide.ArrowRight)
          : (previous ? Lucide.ChevronLeft : Lucide.ChevronRight),
      size: AppBrand.isVio ? 20 : 18,
      minSize: AppBrand.isVio ? 44 : null,
      tooltip: AppBrand.isVio ? tooltip : null,
      padding: const EdgeInsets.all(7),
      onTap: onTap,
    );
    if (!AppBrand.isVio) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        color: colors.primaryContainer.withValues(
          alpha: onTap == null ? .2 : .75,
        ),
      ),
      child: button,
    );
  }

  bool _canShowPreviousYear() {
    return _visibleMonth.year > widget.firstDate.year;
  }

  bool _canShowNextYear() {
    return _visibleMonth.year < widget.lastDate.year;
  }

  bool _canShowPreviousMonth() {
    final firstMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    return _visibleMonth.isAfter(firstMonth);
  }

  bool _canShowNextMonth() {
    final lastMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    return _visibleMonth.isBefore(lastMonth);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = _clampVisibleMonth(
        DateTime(_visibleMonth.year, _visibleMonth.month + delta),
      );
    });
  }

  void _shiftYear(int delta) {
    setState(() {
      _visibleMonth = _clampVisibleMonth(
        DateTime(_visibleMonth.year + delta, _visibleMonth.month),
      );
    });
  }

  DateTime _clampVisibleMonth(DateTime month) {
    final firstMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final lastMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    if (month.isBefore(firstMonth)) return firstMonth;
    if (month.isAfter(lastMonth)) return lastMonth;
    return month;
  }

  List<String> _weekdayLabels(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final weekStart = DateTime(2026, 5, 4);
    final formatter = AppBrand.isVio && locale.startsWith('zh')
        ? DateFormat('EEEEE', locale)
        : DateFormat.E(locale);
    return [
      for (var i = 0; i < 7; i++)
        formatter.format(_addCalendarDays(weekStart, i)),
    ];
  }
}

enum _CalendarPickerMode { day, month }

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.visibleMonth,
    required this.selectedDate,
    required this.firstDate,
    required this.lastDate,
    this.selectableDay,
    required this.onSelected,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final bool Function(DateTime)? selectableDay;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final monthStart = DateTime(visibleMonth.year, visibleMonth.month);
    final gridStart = _addCalendarDays(
      monthStart,
      DateTime.monday - monthStart.weekday,
    );
    final today = _calendarDate(DateTime.now());
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: AppBrand.isVio ? 4 : 7,
        crossAxisSpacing: AppBrand.isVio ? 4 : 7,
      ),
      itemCount: 42,
      itemBuilder: (context, index) {
        final date = _addCalendarDays(gridStart, index);
        if (AppBrand.isVio && date.month != visibleMonth.month) {
          return const SizedBox.shrink();
        }
        return _DateCell(
          date: date,
          today: date == today,
          inVisibleMonth: date.month == visibleMonth.month,
          selected: _calendarDate(date) == selectedDate,
          enabled:
              !date.isBefore(firstDate) &&
              !date.isAfter(lastDate) &&
              (selectableDay?.call(date) ?? true),
          onTap: () => onSelected(_calendarDate(date)),
        );
      },
    );
  }
}

class _YearMonthGrid extends StatelessWidget {
  const _YearMonthGrid({
    required this.visibleMonth,
    required this.selectedDate,
    required this.firstDate,
    required this.lastDate,
    required this.onSelected,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final formatter = DateFormat.MMM(locale);
    return GridView.builder(
      key: const ValueKey('ios-date-picker-months'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.85,
      ),
      itemCount: 12,
      itemBuilder: (context, index) {
        final month = index + 1;
        final monthDate = DateTime(visibleMonth.year, month);
        final enabled =
            !_monthIsBefore(monthDate, firstDate) &&
            !_monthIsAfter(monthDate, lastDate);
        return _MonthCell(
          key: ValueKey('ios-date-picker-month-$month'),
          label: formatter.format(monthDate),
          selected:
              selectedDate.year == visibleMonth.year &&
              selectedDate.month == month,
          enabled: enabled,
          onTap: () => onSelected(month),
        );
      },
    );
  }

  bool _monthIsBefore(DateTime month, DateTime boundary) {
    return month.year < boundary.year ||
        (month.year == boundary.year && month.month < boundary.month);
  }

  bool _monthIsAfter(DateTime month, DateTime boundary) {
    return month.year > boundary.year ||
        (month.year == boundary.year && month.month > boundary.month);
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = selected
        ? AppBrand.isVio
              ? cs.primaryContainer
              : cs.onSurface.withValues(alpha: isDark ? 0.18 : 0.14)
        : context.appColors.surfaceFill;
    return IosCardPress(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(13),
      baseColor: background,
      pressedBlendStrength: selected ? 0 : null,
      padding: EdgeInsets.zero,
      child: Center(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cs.onSurface.withValues(alpha: enabled ? 0.82 : 0.22),
            fontSize: 12,
            fontWeight: selected
                ? AppFontWeights.heavy
                : AppFontWeights.emphasis,
          ),
        ),
      ),
    );
  }
}

class _DateCell extends StatelessWidget {
  const _DateCell({
    required this.date,
    required this.today,
    required this.inVisibleMonth,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final DateTime date;
  final bool today;
  final bool inVisibleMonth;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final highlighted = selected && (!AppBrand.isVio || enabled);
    final background = highlighted
        ? AppBrand.isVio
              ? cs.primaryContainer
              : cs.onSurface.withValues(alpha: isDark ? 0.18 : 0.14)
        : Colors.transparent;
    final alpha = !enabled
        ? (AppBrand.isVio ? 0.34 : 0.18)
        : inVisibleMonth
        ? 0.82
        : 0.34;
    final label = Center(
      child: Text(
        date.day.toString(),
        style: TextStyle(
          color: AppBrand.isVio && highlighted
              ? cs.onPrimaryContainer
              : cs.onSurface.withValues(alpha: alpha),
          fontSize: AppBrand.isVio ? 15 : 12,
          fontWeight: highlighted
              ? AppFontWeights.heavy
              : AppFontWeights.semibold,
        ),
      ),
    );
    final cell = IosCardPress(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(AppBrand.isVio ? 8 : 12),
      baseColor: background,
      pressedBlendStrength: highlighted ? 0 : null,
      padding: EdgeInsets.zero,
      child: AppBrand.isVio && today
          ? Stack(
              alignment: Alignment.bottomCenter,
              children: [
                label,
                Positioned(
                  bottom: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: enabled ? 1 : .4),
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 4),
                  ),
                ),
              ],
            )
          : label,
    );
    if (!AppBrand.isVio || !enabled || highlighted) return cell;
    return CustomPaint(
      foregroundPainter: _CalendarDateOutline(
        cs.outline.withValues(alpha: .65),
      ),
      child: cell,
    );
  }
}

class _CalendarDateOutline extends CustomPainter {
  const _CalendarDateOutline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(8),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final metric = path.computeMetrics().first;
    for (var offset = 0.0; offset < metric.length; offset += 7) {
      canvas.drawPath(metric.extractPath(offset, offset + 4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CalendarDateOutline oldDelegate) =>
      color != oldDelegate.color;
}
