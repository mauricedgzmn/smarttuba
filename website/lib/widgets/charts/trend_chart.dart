import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

/// A generic trend line chart. Takes its data as a plain parameter —
/// it has no idea whether that data is mock, demo, or real, and its
/// axis configuration adapts to whatever range the data actually has,
/// so it won't break when real sensor data (different ranges/decimals)
/// eventually replaces the mock data.
class TrendChart extends StatelessWidget {
  final List<FlSpot> data;
  final Color lineColor;
  final bool curved;
  final bool showDots;
  final int decimalPlaces;

  const TrendChart({
    super.key,
    required this.data,
    required this.lineColor,
    this.curved = true,
    this.showDots = false,
    this.decimalPlaces = 1,
  });

  /// Computes a "nice" axis range and interval from the actual data,
  /// so ticks land on round, evenly-spaced numbers (e.g. 26, 27, 28...)
  /// rather than whatever raw min/max the data happens to have.
  _AxisScale _computeScale() {
    if (data.isEmpty) {
      return const _AxisScale(min: 0, max: 1, interval: 1);
    }

    final values = data.map((e) => e.y).toList();
    final rawMin = values.reduce((a, b) => a < b ? a : b);
    final rawMax = values.reduce((a, b) => a > b ? a : b);

    // Add a little breathing room above/below the data.
    final range = (rawMax - rawMin).abs();
    final padding = range == 0 ? 1.0 : range * 0.15;

    final paddedMin = rawMin - padding;
    final paddedMax = rawMax + padding;

    // Aim for ~6 ticks; round the interval to a "nice" step size.
    const targetTicks = 6;
    final rawInterval = (paddedMax - paddedMin) / targetTicks;
    final niceInterval = _niceStep(rawInterval);

    // Snap min/max to multiples of the interval so labels are clean
    // round numbers (e.g. 26, 27, 28 instead of 26.3, 27.1, ...).
    final snappedMin = (paddedMin / niceInterval).floor() * niceInterval;
    final snappedMax = (paddedMax / niceInterval).ceil() * niceInterval;

    return _AxisScale(
      min: snappedMin,
      max: snappedMax == snappedMin ? snappedMin + niceInterval : snappedMax,
      interval: niceInterval,
    );
  }

  /// Rounds a raw step size to the nearest "nice" value (1, 2, 2.5, 5,
  /// or a power-of-ten multiple of those) so axis ticks are readable
  /// round numbers instead of odd fractions.
  double _niceStep(double raw) {
    if (raw <= 0) return 1;
    final magnitude = _pow10Floor(raw);
    final normalized = raw / magnitude;

    double niceNormalized;
    if (normalized <= 1) {
      niceNormalized = 1;
    } else if (normalized <= 2) {
      niceNormalized = 2;
    } else if (normalized <= 2.5) {
      niceNormalized = 2.5;
    } else if (normalized <= 5) {
      niceNormalized = 5;
    } else {
      niceNormalized = 10;
    }

    return niceNormalized * magnitude;
  }

  double _pow10Floor(double value) {
    var magnitude = 1.0;
    if (value >= 1) {
      while (magnitude * 10 <= value) {
        magnitude *= 10;
      }
    } else {
      while (magnitude > value) {
        magnitude /= 10;
      }
    }
    return magnitude;
  }

  String _formatLabel(double value) {
    // Trim to the configured decimal places and strip a trailing ".0"
    // when the value is a whole number, so "28.0" renders as "28".
    final fixed = value.toStringAsFixed(decimalPlaces);
    if (decimalPlaces > 0 && fixed.endsWith('.0')) {
      return value.toStringAsFixed(0);
    }
    return fixed;
  }

  @override
  Widget build(BuildContext context) {
    final scale = _computeScale();

    // Reserve enough width for the longest label we'll actually show,
    // e.g. "-12.5" needs more room than "5". Roughly 8px per character
    // plus a little buffer, with a sane minimum/maximum.
    final maxLabel = _formatLabel(scale.max);
    final minLabel = _formatLabel(scale.min);
    final longestLabelLength =
        maxLabel.length > minLabel.length ? maxLabel.length : minLabel.length;
    final reservedWidth = (longestLabelLength * 7.5 + 12).clamp(32.0, 56.0);

    return LineChart(LineChartData(
      minY: scale.min,
      maxY: scale.max,
      gridData: FlGridData(
        show: true,
        horizontalInterval: scale.interval,
        drawVerticalLine: false,
        getDrawingHorizontalLine: (value) => FlLine(
          color: Colors.grey.shade200,
          strokeWidth: 1,
        ),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: reservedWidth,
            interval: scale.interval,
            getTitlesWidget: (value, meta) {
              // Only label values that land on the grid interval, to
              // avoid fl_chart inserting extra, oddly-spaced ticks.
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  _formatLabel(value),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.grey.shade500,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(show: false),
      lineBarsData: [
        LineChartBarData(
          spots: data,
          isCurved: curved,
          color: lineColor,
          barWidth: 2.5,
          dotData: FlDotData(show: showDots),
          belowBarData: BarAreaData(
            show: true,
            color: lineColor.withOpacity(0.08),
          ),
        ),
      ],
    ));
  }
}

class _AxisScale {
  final double min;
  final double max;
  final double interval;

  const _AxisScale(
      {required this.min, required this.max, required this.interval});
}
