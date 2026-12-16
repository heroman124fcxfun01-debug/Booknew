import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/library/models/library_models.dart';

/// Thời gian đọc và số sách đọc xong.
///
/// Tính giờ khi mở màn đọc (màn sáng, app ở phía trước) hoặc khi đang nghe
/// giọng đọc (kể cả nghe nền). Chi tiết từng ngày chỉ giữ cho năm hiện tại;
/// sang năm mới thì năm cũ gộp lại thành một con số tổng.
class ReadingStats extends ChangeNotifier with WidgetsBindingObserver {
  ReadingStats._();
  static final ReadingStats instance = ReadingStats._();

  static const _key = 'booknew_reading_stats_v1';

  /// Giây đọc theo ngày ('2026-12-16'), chỉ năm hiện tại.
  final Map<String, int> _daily = {};

  /// Sách đọc xong trong năm hiện tại: mã sách -> thời điểm.
  final Map<String, int> _finished = {};

  /// Mọi sách đã được tính là đọc xong (kể cả của năm cũ).
  final Set<String> _counted = {};

  /// Tổng của các năm đã qua: năm -> [giây, số sách].
  final Map<int, List<int>> _years = {};

  bool _loaded = false;
  bool _seeded = false;
  int _readers = 0;
  bool _resumed = true;
  final Set<Object> _listening = {};
  DateTime? _since;
  Timer? _flushTimer;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        (j['d'] as Map?)?.forEach((k, v) => _daily['$k'] = (v as num).toInt());
        (j['f'] as Map?)
            ?.forEach((k, v) => _finished['$k'] = (v as num).toInt());
        for (final id in (j['c'] as List?) ?? const []) {
          _counted.add('$id');
        }
        (j['y'] as Map?)?.forEach((k, v) {
          final l = (v as List).map((e) => (e as num).toInt()).toList();
          _years[int.parse('$k')] = [l[0], l.length > 1 ? l[1] : 0];
        });
        _seeded = j['s'] == true;
      }
    } catch (_) {}
    _rollYears();
    WidgetsBinding.instance.addObserver(this);
  }

  // --- Ghi nhận ---------------------------------------------------------

  /// Màn đọc (sách chữ, truyện tranh...) mở ra / đóng lại.
  void setReading(bool open) {
    _readers = (_readers + (open ? 1 : -1)).clamp(0, 99).toInt();
    _update();
  }

  /// Giọng đọc của [source] đang phát / dừng.
  void setListening(Object source, bool on) {
    final changed = on ? _listening.add(source) : _listening.remove(source);
    if (changed) _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _update();
  }

  bool get _active => (_readers > 0 && _resumed) || _listening.isNotEmpty;

  void _update() {
    if (!_loaded) return;
    if (_active) {
      _since ??= DateTime.now();
      _flushTimer ??=
          Timer.periodic(const Duration(seconds: 60), (_) => flushNow());
    } else {
      flushNow();
      _since = null;
      _flushTimer?.cancel();
      _flushTimer = null;
    }
  }

  /// Ghi phần thời gian đang chạy vào ngày tương ứng.
  void flushNow() {
    final start = _since;
    if (start == null) return;
    final now = DateTime.now();
    _since = _active ? now : null;
    var from = start;
    while (from.isBefore(now)) {
      final nextMidnight = DateTime(from.year, from.month, from.day + 1);
      final to = nextMidnight.isBefore(now) ? nextMidnight : now;
      final secs = to.difference(from).inSeconds;
      if (secs > 0) _daily[_dayKey(from)] = (_daily[_dayKey(from)] ?? 0) + secs;
      from = to;
    }
    _rollYears();
    _save();
    notifyListeners();
  }

  /// Gọi mỗi khi danh sách sách đổi: ghi nhận sách vừa đọc xong.
  void syncBooks(List<LibraryBook> books) {
    if (!_loaded) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final year = DateTime.now().year;
    var changed = false;
    final done = <String>{
      for (final b in books)
        if (b.readingStatus == BookReadingStatus.completed) b.id,
    };
    for (final b in books) {
      if (!done.contains(b.id) || _counted.contains(b.id)) continue;
      // Lần đầu có tính năng: sách đã xong từ trước lấy ngày mở gần nhất.
      var at = now;
      if (!_seeded && b.lastOpenedAtMillis > 0) at = b.lastOpenedAtMillis;
      _counted.add(b.id);
      final y = DateTime.fromMillisecondsSinceEpoch(at).year;
      if (y < year) {
        final l = _years.putIfAbsent(y, () => [0, 0]);
        l[1]++;
      } else {
        _finished[b.id] = at;
      }
      changed = true;
    }
    // Đánh dấu lại thành chưa xong thì bỏ khỏi số đếm của năm nay.
    for (final id in _finished.keys.toList()) {
      if (!done.contains(id) && books.any((b) => b.id == id)) {
        _finished.remove(id);
        _counted.remove(id);
        changed = true;
      }
    }
    if (!_seeded) {
      _seeded = true;
      changed = true;
    }
    if (changed) {
      _save();
      notifyListeners();
    }
  }

  /// Sang năm mới: chi tiết năm cũ gộp thành một tổng rồi bỏ đi.
  void _rollYears() {
    final year = DateTime.now().year;
    for (final k in _daily.keys.toList()) {
      final y = int.tryParse(k.substring(0, 4)) ?? year;
      if (y >= year) continue;
      _years.putIfAbsent(y, () => [0, 0])[0] += _daily.remove(k)!;
    }
    for (final e in _finished.entries.toList()) {
      final y = DateTime.fromMillisecondsSinceEpoch(e.value).year;
      if (y >= year) continue;
      _years.putIfAbsent(y, () => [0, 0])[1]++;
      _finished.remove(e.key);
    }
  }

  Future<void> _save() async {
    try {
      (await SharedPreferences.getInstance()).setString(
          _key,
          jsonEncode({
            'd': _daily,
            'f': _finished,
            'c': _counted.toList(),
            'y': {for (final e in _years.entries) '${e.key}': e.value},
            's': _seeded,
          }));
    } catch (_) {}
  }

  // --- Đọc số liệu ------------------------------------------------------

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Giây đọc trong ngày [d] (có cả phần đang chạy).
  int secondsOn(DateTime d) {
    var s = _daily[_dayKey(d)] ?? 0;
    final start = _since;
    if (start != null && _dayKey(start) == _dayKey(d)) {
      s += DateTime.now().difference(start).inSeconds;
    }
    return s;
  }

  /// 7 ngày của tuần chứa [any], từ thứ Hai.
  List<DateTime> weekDays(DateTime any) {
    final monday = DateTime(any.year, any.month, any.day - (any.weekday - 1));
    return [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];
  }

  int monthSeconds(int year, int month) {
    var total = 0;
    final days = DateTime(year, month + 1, 0).day;
    for (var d = 1; d <= days; d++) {
      total += secondsOn(DateTime(year, month, d));
    }
    return total;
  }

  /// Tổng giây của năm; năm đã qua chỉ có tổng.
  int yearSeconds(int year) {
    if (year != DateTime.now().year) return _years[year]?[0] ?? 0;
    var total = 0;
    for (var m = 1; m <= 12; m++) {
      total += monthSeconds(year, m);
    }
    return total;
  }

  int booksInMonth(int year, int month) => _finished.values.where((ms) {
        final d = DateTime.fromMillisecondsSinceEpoch(ms);
        return d.year == year && d.month == month;
      }).length;

  int booksInYear(int year) => year == DateTime.now().year
      ? _finished.length
      : (_years[year]?[1] ?? 0);

  /// Các năm đã qua (mới nhất trước) kèm [giây, số sách].
  List<MapEntry<int, List<int>>> get pastYears {
    final year = DateTime.now().year;
    final list = _years.entries.where((e) => e.key < year).toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    return list;
  }
}
