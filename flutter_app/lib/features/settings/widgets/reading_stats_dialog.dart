import 'package:flutter/material.dart';
import '../../../core/services/reading_stats.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';

/// Bảng thống kê thời gian đọc: tuần, tháng, năm và số sách đọc xong.
void showReadingStatsDialog(BuildContext context) {
  ReadingStats.instance.flushNow();
  showNeoFloatingDialog<void>(
    context: context,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height - 64),
      child: const _StatsBody(),
    ),
  );
}

String _long(int s) {
  final m = (s / 60).round();
  if (m < 60) return '$m phút';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h giờ' : '$h giờ $r phút';
}

String _short(int s) {
  final m = (s / 60).round();
  if (m <= 0) return '';
  if (m < 60) return '${m}p';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '${h}g' : '${h}g$r';
}

class _StatsBody extends StatefulWidget {
  const _StatsBody();

  @override
  State<_StatsBody> createState() => _StatsBodyState();
}

class _StatsBodyState extends State<_StatsBody> {
  final stats = ReadingStats.instance;
  int _tab = 0; // 0 tuần, 1 tháng, 2 năm
  int _weekOffset = 0; // 0 = tuần này, -1 = tuần trước...
  int _monthOffset = 0;

  DateTime get _now => DateTime.now();

  /// Chỉ xem lui trong năm hiện tại: năm cũ chỉ còn tổng.
  bool get _canWeekBack {
    final monday = stats.weekDays(_now.add(Duration(days: 7 * (_weekOffset - 1))));
    return monday.last.year >= _now.year;
  }

  bool get _canMonthBack => _now.month + _monthOffset > 1;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: stats,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    boxShadow: neoDrop(context),
                    color: BooknewColors.amberGold,
                    shape: BoxShape.circle,
                    border: Border.all(color: neo.inkBorder, width: 1.5),
                  ),
                  child: const Icon(Icons.timer_rounded,
                      size: 18, color: BooknewColors.neoInkLight),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Thời gian đọc',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w900)),
                      Text('Tính lúc mở màn đọc và lúc đang nghe giọng đọc',
                          style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            NeoSegmentedCapsule(
              labels: const ['Tuần', 'Tháng', 'Năm'],
              selectedIndex: _tab,
              onSelect: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 2, bottom: 4),
                child: switch (_tab) {
                  0 => _week(context, cs),
                  1 => _month(context, cs),
                  _ => _year(context, cs),
                },
              ),
            ),
            const SizedBox(height: 10),
            NeoPrimaryButton(
              text: 'Đóng',
              height: 40,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  // --- Tuần ---------------------------------------------------------------

  Widget _week(BuildContext context, ColorScheme cs) {
    final days = stats.weekDays(_now.add(Duration(days: 7 * _weekOffset)));
    final secs = [for (final d in days) stats.secondsOn(d)];
    final total = secs.fold<int>(0, (a, b) => a + b);
    final todayIdx = _weekOffset == 0 ? _now.weekday - 1 : -1;
    String dm(DateTime d) => '${d.day}/${d.month}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Navigator(
          label: '${dm(days.first)} – ${dm(days.last)}/${days.last.year}',
          onBack: _canWeekBack ? () => setState(() => _weekOffset--) : null,
          onForward: _weekOffset < 0 ? () => setState(() => _weekOffset++) : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Tile('Tổng tuần', _long(total)),
            const SizedBox(width: 8),
            _Tile('Trung bình/ngày', _long((total / 7).round())),
            const SizedBox(width: 8),
            _Tile('Hôm nay', _long(stats.secondsOn(_now))),
          ],
        ),
        const SizedBox(height: 10),
        _Bars(
          values: secs,
          labels: const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'],
          highlight: todayIdx,
          showValues: true,
        ),
      ],
    );
  }

  // --- Tháng ----------------------------------------------------------------

  Widget _month(BuildContext context, ColorScheme cs) {
    final first = DateTime(_now.year, _now.month + _monthOffset, 1);
    final count = DateTime(first.year, first.month + 1, 0).day;
    final secs = [
      for (var d = 1; d <= count; d++)
        stats.secondsOn(DateTime(first.year, first.month, d)),
    ];
    final total = secs.fold<int>(0, (a, b) => a + b);
    final isThisMonth = _monthOffset == 0;
    final elapsed = isThisMonth ? _now.day : count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Navigator(
          label: 'Tháng ${first.month}/${first.year}',
          onBack: _canMonthBack ? () => setState(() => _monthOffset--) : null,
          onForward: _monthOffset < 0 ? () => setState(() => _monthOffset++) : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Tile('Tổng tháng', _long(total)),
            const SizedBox(width: 8),
            _Tile('Trung bình/ngày', _long((total / elapsed).round())),
            const SizedBox(width: 8),
            _Tile('Sách đọc xong',
                '${stats.booksInMonth(first.year, first.month)} quyển'),
          ],
        ),
        const SizedBox(height: 10),
        _Bars(
          values: secs,
          labels: [for (var d = 1; d <= count; d++) '$d'],
          highlight: isThisMonth ? _now.day - 1 : -1,
          showValues: false,
          labelEvery: 5,
        ),
      ],
    );
  }

  // --- Năm ------------------------------------------------------------------

  Widget _year(BuildContext context, ColorScheme cs) {
    final year = _now.year;
    final secs = [for (var m = 1; m <= 12; m++) stats.monthSeconds(year, m)];
    final total = stats.yearSeconds(year);
    final months = _now.month;
    final past = stats.pastYears;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Text('Năm $year',
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Tile('Tổng năm', _long(total)),
            const SizedBox(width: 8),
            _Tile('Trung bình/tháng', _long((total / months).round())),
            const SizedBox(width: 8),
            _Tile('Sách đọc xong', '${stats.booksInYear(year)} quyển'),
          ],
        ),
        const SizedBox(height: 10),
        _Bars(
          values: secs,
          labels: [for (var m = 1; m <= 12; m++) '$m'],
          highlight: _now.month - 1,
          showValues: true,
        ),
        if (past.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Các năm trước',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          for (final e in past)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: neoRaised(context, radius: 12),
              child: Row(
                children: [
                  Text('${e.key}',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w900)),
                  const Spacer(),
                  Text('${_long(e.value[0])} · ${e.value[1]} quyển',
                      style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Navigator extends StatelessWidget {
  const _Navigator({required this.label, this.onBack, this.onForward});
  final String label;
  final VoidCallback? onBack;
  final VoidCallback? onForward;

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, VoidCallback? onTap) => Opacity(
          opacity: onTap == null ? 0.3 : 1,
          child: NeoCircleIconButton(
            size: 30,
            enabled: onTap != null,
            onTap: onTap ?? () {},
            child: Icon(icon, size: 14),
          ),
        );
    return Row(
      children: [
        arrow(Icons.arrow_back_ios_new_rounded, onBack),
        Expanded(
          child: Center(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w900)),
          ),
        ),
        arrow(Icons.arrow_forward_ios_rounded, onForward),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.title, this.value);
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: neoRaised(context, radius: 12),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 3),
            Text(title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                    fontSize: 10.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// Biểu đồ cột: chiều cao theo số giây, cột hiện tại tô đỏ.
class _Bars extends StatelessWidget {
  const _Bars({
    required this.values,
    required this.labels,
    required this.highlight,
    required this.showValues,
    this.labelEvery = 1,
  });

  final List<int> values;
  final List<String> labels;
  final int highlight;
  final bool showValues;
  final int labelEvery;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final peak = values.fold<int>(0, (a, b) => a > b ? a : b);
    const chartH = 120.0;
    final narrow = values.length > 12;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      decoration: neoRaised(context, radius: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: narrow ? 0.7 : 3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 14,
                      child: showValues && values[i] > 0
                          ? FittedBox(
                              child: Text(_short(values[i]),
                                  style: const TextStyle(
                                      fontSize: 9, fontWeight: FontWeight.w800)),
                            )
                          : null,
                    ),
                    SizedBox(
                      height: chartH,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: peak == 0
                              ? 3
                              : (values[i] / peak * chartH).clamp(3.0, chartH),
                          decoration: BoxDecoration(
                            color: i == highlight
                                ? BooknewColors.coralRed
                                : (values[i] == 0
                                    ? neo.inkBorder.withValues(alpha: 0.18)
                                    : BooknewColors.amberGold),
                            borderRadius: BorderRadius.circular(narrow ? 2 : 6),
                            border: values[i] == 0
                                ? null
                                : Border.all(color: neo.inkBorder, width: 1),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 13,
                      child: (i % labelEvery == 0 || i == values.length - 1)
                          ? OverflowBox(
                              maxWidth: 30,
                              child: Text(labels[i],
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: i == highlight
                                          ? FontWeight.w900
                                          : FontWeight.w600)),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
