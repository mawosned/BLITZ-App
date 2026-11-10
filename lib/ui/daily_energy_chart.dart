import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import 'brand.dart';

/// Real calendar-day aggregation of the already filtered sessions.
/// No invented values are introduced for empty days.
class DailyEnergyPoint {
  const DailyEnergyPoint(this.date, this.kwh);
  final DateTime date;
  final double kwh;
}

List<DailyEnergyPoint> dailyEnergyTotals(
  List<BlitzSession> sessions, DateTime start, DateTime end,
) {
  final first = DateTime(start.year, start.month, start.day);
  final last = DateTime(end.year, end.month, end.day);
  // Use UTC calendar dates for indexing: local elapsed hours differ on DST days.
  int ordinal(DateTime day) => DateTime.utc(day.year, day.month, day.day)
    .millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  final firstOrdinal = ordinal(first);
  final count = ordinal(last) - firstOrdinal + 1;
  if (count <= 0) return const [];
  final values = List<double>.filled(count, 0);
  for (final session in sessions) {
    final day = DateTime(session.date.year, session.date.month, session.date.day);
    final index = ordinal(day) - firstOrdinal;
    if (index >= 0 && index < count) values[index] += session.kwh;
  }
  return List<DailyEnergyPoint>.generate(count, (i) =>
    DailyEnergyPoint(DateTime(first.year, first.month, first.day + i), values[i]));
}

class DailyEnergyChart extends StatefulWidget {
  const DailyEnergyChart({super.key, required this.sessions,
    required this.from, required this.to});
  final List<BlitzSession> sessions;
  final DateTime from;
  final DateTime to;

  @override
  State<DailyEnergyChart> createState() => _DailyEnergyChartState();
}

class _DailyEnergyChartState extends State<DailyEnergyChart> {
  DateTime? selectedDate;
  final ScrollController _scroll = ScrollController();
  String? _scrolledWindow;
  Offset? _gestureStart;

  @override
  void didUpdateWidget(covariant DailyEnergyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.from != widget.from || oldWidget.to != widget.to) {
      selectedDate = null;
      _scrolledWindow = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _selectPointer(PointerEvent event, double itemExtent,
      List<DailyEnergyPoint> data) {
    if (data.isEmpty || itemExtent <= 0) return;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final index = ((event.localPosition.dx + offset) / itemExtent)
      .floor().clamp(0, data.length - 1);
    final day = data[index].date;
    if (day != selectedDate) setState(() => selectedDate = day);
  }

  String _day(DateTime day) {
    const months = [
      'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
      'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
    ];
    return '${day.day}. ${months[day.month - 1]} ${day.year}';
  }

  @override
  Widget build(BuildContext context) {
    final data = dailyEnergyTotals(widget.sessions, widget.from, widget.to);
    if (data.isEmpty) {
      return const Text('Für diesen Zeitraum liegen keine Tage vor.');
    }
    final fallback = data.lastIndexWhere((day) => day.kwh > 0);
    final index = selectedDate == null
        ? (fallback < 0 ? data.length - 1 : fallback)
        : data.indexWhere((day) => day.date == selectedDate);
    final selectedIndex = index < 0
        ? (fallback < 0 ? data.length - 1 : fallback) : index;
    final selected = data[selectedIndex];
    final peak = data.fold<double>(0, (value, point) =>
      math.max(value, point.kwh));

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Energie pro Tag',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
        Text('kWh', style: TextStyle(fontSize: 9,
          color: BlitzStyle.muted(context))),
      ]),
      const SizedBox(height: 13),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic, children: [
        Text('${selected.kwh.toStringAsFixed(2).replaceAll('.', ',')} kWh',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(width: 9),
        Expanded(child: Text(_day(selected.date),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10,
            color: BlitzStyle.muted(context)))),
      ]),
      const SizedBox(height: 14),
      SizedBox(height: 151, child: LayoutBuilder(builder: (context, size) {
        // Daily granularity on 7/30 days; for long filters the day series
        // remains scrollable instead of being condensed into fake averages.
        final extent = math.max(12.0, size.maxWidth / data.length);
        final scrollable = extent * data.length > size.maxWidth + 1;
        final key = '${widget.from.millisecondsSinceEpoch}:'
          '${widget.to.millisecondsSinceEpoch}:${data.length}';
        if (scrollable && _scrolledWindow != key) {
          _scrolledWindow = key;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _scroll.hasClients) {
              _scroll.jumpTo(_scroll.position.maxScrollExtent);
            }
          });
        }
        return Listener(
          key: const ValueKey('daily-energy-bars'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            _gestureStart = event.localPosition;
            _selectPointer(event, extent, data);
          },
          onPointerMove: (event) {
            final start = _gestureStart;
            if (start == null) return;
            final delta = event.localPosition - start;
            // Vertical scrolling keeps working without changing the day.
            if (delta.dx.abs() >= delta.dy.abs()) {
              _selectPointer(event, extent, data);
            }
          },
          onPointerUp: (_) => _gestureStart = null,
          onPointerCancel: (_) => _gestureStart = null,
          child: ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: scrollable ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
            itemExtent: extent,
            itemCount: data.length,
            itemBuilder: (context, i) {
              final value = data[i];
              final active = i == selectedIndex;
              final height = peak <= 0 ? 3.0
                  : math.max(3.0, value.kwh / peak * 128);
              return Semantics(
                label: '${_day(value.date)}: '
                  '${value.kwh.toStringAsFixed(2)} Kilowattstunden',
                selected: active,
                child: Stack(children: [
                  if (active)
                    Positioned(top: 0, bottom: 0, left: extent / 2,
                      child: Column(children: [
                        for (var j = 0; j < 20; j++)
                          Container(width: 1.5, height: 3,
                            margin: const EdgeInsets.only(bottom: 4),
                            color: BlitzStyle.mint.withAlpha(135)),
                      ])),
                  Align(alignment: Alignment.bottomCenter,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      height: height,
                      margin: const EdgeInsets.symmetric(horizontal: 1.6),
                      decoration: BoxDecoration(
                        color: active ? BlitzStyle.mint
                          : BlitzStyle.mintDeep.withAlpha(173),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4)),
                      ),
                    )),
                ]),
              );
            },
          ),
        );
      })),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('${data.first.date.day.toString().padLeft(2, '0')}.'
          '${data.first.date.month.toString().padLeft(2, '0')}.',
          style: TextStyle(fontSize: 9,
            color: BlitzStyle.muted(context))),
        Expanded(child: Text(data.length > 35
            ? 'Seitlich scrollen · Tag wählen'
            : 'Tippen oder wischen',
          textAlign: TextAlign.center,
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 9,
            color: BlitzStyle.muted(context)))),
        Text('${data.last.date.day.toString().padLeft(2, '0')}.'
          '${data.last.date.month.toString().padLeft(2, '0')}.',
          style: TextStyle(fontSize: 9,
            color: BlitzStyle.muted(context))),
      ]),
    ]);
  }
}
