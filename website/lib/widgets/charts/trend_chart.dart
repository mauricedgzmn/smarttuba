import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TrendChart extends StatelessWidget {
  final List<FlSpot> data;
  final Color lineColor;
  final bool curved;
  final bool showDots;
  final int decimalPlaces;
  final String yAxisLabel;

  const TrendChart({
    super.key,
    required this.data,
    required this.lineColor,
    this.curved = true,
    this.showDots = false,
    this.decimalPlaces = 1,
    this.yAxisLabel = 'Value',
  });

  static const Duration _minute = Duration(minutes: 1);
  static const Duration _hour = Duration(hours: 1);
  static const Duration _day = Duration(days: 1);

  DateTime _philippineTime(double milliseconds) {
    // Epoch milliseconds represent an absolute instant.
    // Convert to the computer's configured local time zone.
    // Do not manually add eight hours here.
    return DateTime.fromMillisecondsSinceEpoch(
      milliseconds.round(),
    );
  }

  String _formatTime(double milliseconds, double span) {
    final date = _philippineTime(milliseconds);

    if (span >= _day.inMilliseconds) {
      return DateFormat('MMM d').format(date);
    }

    if (span >= _hour.inMilliseconds) {
      return DateFormat('h:mm a').format(date);
    }

    return DateFormat('h:mm:ss a').format(date);
  }

  double _niceStep(double raw) {
    if (raw <= 0 || !raw.isFinite) return 1;

    var magnitude = 1.0;

    while (magnitude * 10 <= raw) {
      magnitude *= 10;
    }

    while (magnitude > raw) {
      magnitude /= 10;
    }

    final normalized = raw / magnitude;

    final step = normalized <= 1
        ? 1.0
        : normalized <= 2
            ? 2.0
            : normalized <= 2.5
                ? 2.5
                : normalized <= 5
                    ? 5.0
                    : 10.0;

    return step * magnitude;
  }

  @override
  Widget build(BuildContext context) {
    final sorted = data.where((spot) {
      return spot.x.isFinite && spot.y.isFinite;
    }).toList()
      ..sort((a, b) => a.x.compareTo(b.x));

    if (sorted.isEmpty) {
      return const Center(
        child: Text('No readings available.'),
      );
    }

    final values = sorted.map((spot) => spot.y).toList();

    final rawMin = values.reduce((a, b) => a < b ? a : b);
    final rawMax = values.reduce((a, b) => a > b ? a : b);

    final valueRange = rawMax - rawMin;
    final padding = valueRange == 0 ? 0.5 : valueRange * 0.15;

    final step = _niceStep((valueRange + padding * 2) / 5);

    final minY = ((rawMin - padding) / step).floor() * step;
    final maxY = ((rawMax + padding) / step).ceil() * step;

    final firstX = sorted.first.x;
    final lastX = sorted.last.x;
    final originalSpan = lastX - firstX;

    final safeSpan =
        originalSpan <= 0 ? _minute.inMilliseconds.toDouble() : originalSpan;

    final minX = originalSpan <= 0 ? firstX - safeSpan / 2 : firstX;
    final maxX = originalSpan <= 0 ? lastX + safeSpan / 2 : lastX;

    const axisColor = Color(0xFF64748B);
    const gridColor = Color(0xFFE2E8F0);

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY <= minY ? minY + step : maxY,
        gridData: FlGridData(
          show: true,
          horizontalInterval: step,
          drawVerticalLine: true,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: gridColor,
              strokeWidth: 1,
              dashArray: [4, 4],
            );
          },
          getDrawingVerticalLine: (value) {
            return FlLine(
              color: gridColor.withOpacity(0.55),
              strokeWidth: 1,
              dashArray: [4, 4],
            );
          },
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: Text(
              yAxisLabel,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            axisNameSize: 25,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 52,
              interval: step,
              getTitlesWidget: (value, meta) {
                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Text(
                    value.toStringAsFixed(decimalPlaces),
                    style: const TextStyle(
                      fontSize: 10,
                      color: axisColor,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            axisNameWidget: const Text(
              'Time',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            axisNameSize: 25,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: safeSpan / 4,
              getTitlesWidget: (value, meta) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _formatTime(value, safeSpan),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 9,
                      color: axisColor,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            tooltipBgColor: const Color(0xFFF0FDFA),
            getTooltipItems: (spots) {
              return spots.map((spot) {
                final timestamp = _philippineTime(spot.x);

                return LineTooltipItem(
                  '${DateFormat('MMM d, yyyy').format(timestamp)}\n'
                  '${DateFormat('h:mm:ss a').format(timestamp)} '
                  'Philippine Time\n'
                  'Value: ${spot.y.toStringAsFixed(decimalPlaces)}',
                  const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: sorted,
            isCurved: curved,
            color: lineColor,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: showDots,
              getDotPainter: (spot, percent, bar, index) {
                return FlDotCirclePainter(
                  radius: 3,
                  color: lineColor,
                  strokeWidth: 1.5,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              color: lineColor.withOpacity(0.10),
            ),
          ),
        ],
      ),
    );
  }
}
