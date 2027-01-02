import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../theme/app_theme.dart';
import '../generated/l10n/app_localizations.dart';
import '../utils/slaap_waarden.dart';

/// Slaap-trend met periodekiezer (7 of 14 dagen).
///
/// Zelfde opzet als [ ] de stemminggrafiek (weekly_mood_chart.dart): de kiezer
/// staat in de kaartkop zodat één tik de grafiek omzet zonder dat het
/// dashboard opnieuw hoeft te laden. De data komt als dag → uren-kaart binnen
/// (uit _loadData van het dashboard).
class WeeklySleepChart extends StatefulWidget {
  final Map<String, double> slaapPerDag;

  const WeeklySleepChart({super.key, required this.slaapPerDag});

  @override
  State<WeeklySleepChart> createState() => _WeeklySleepChartState();
}

class _WeeklySleepChartState extends State<WeeklySleepChart> {
  /// Gekozen periode in unieke dagen. Standaard 7, net als bij de stemming.
  int _selectedDays = 7;

  @override
  Widget build(BuildContext context) {
    final punten = slaapTrendPunten(widget.slaapPerDag, maxDagen: _selectedDays);

    if (widget.slaapPerDag.isEmpty) {
      return _LegeSlaapKaart(
        height: 160,
        icon: Icons.show_chart,
        iconColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        title: AppLocalizations.of(context).geenSlaapdataGevonden,
        hint: AppLocalizations.of(context).voegSlaapurenToe,
      );
    }

    // Need at least 2 data points for a meaningful trend line
    if (punten.length < 2) {
      return _LegeSlaapKaart(
        height: 160,
        icon: Icons.trending_up,
        iconColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        title: AppLocalizations.of(context).eenLogOpgeslagen,
        hint: AppLocalizations.of(context).voegNogEenLogToe,
      );
    }

    final spots = <FlSpot>[];
    final titles = <String>[];

    for (int i = 0; i < punten.length; i++) {
      final p = punten[i];
      spots.add(FlSpot(i.toDouble(), p.value));

      final parts = p.key.split('-');
      if (parts.length >= 3) {
        titles.add('${parts[2]}/${parts[1]}');
      }
    }

    // Bij veel punten wordt elk label te krap: toon er dan de helft, maar
    // houd de laatste altijd zichtbaar zodat de meest recente dag klopt.
    final labelStap = punten.length > 8 ? 2 : 1;

    // Bovenkant van de as: nachten boven de 12 uur passen dan alsnog.
    double maxUren = 12;
    for (final p in punten) {
      if (p.value > maxUren) maxUren = p.value;
    }

    final l10n = AppLocalizations.of(context);

    return Container(
      height: 200,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  punten.length == 1
                      ? l10n.slaapTrendDag
                      : l10n.slaapTrendDagen(punten.length),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              // Periodekiezer: zelfde compacte M3-knoppen als de stemming.
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 7, label: Text(l10n.zevenDagen)),
                  ButtonSegment(value: 14, label: Text(l10n.veertienDagen)),
                ],
                selected: {_selectedDays},
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                ),
                onSelectionChanged: (keuze) {
                  if (keuze.first != _selectedDays) {
                    setState(() => _selectedDays = keuze.first);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 3,
                  getDrawingHorizontalLine: (value) {
                    // De nul-lijn (geen slaap) is de visueel belangrijkste
                    // rasterlijn: donkerder dan de rest.
                    final isNul = value == 0;
                    return FlLine(
                      color: isNul
                          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.25)
                          : Colors.grey.withValues(alpha: 0.15),
                      strokeWidth: isNul ? 1.5 : 1,
                    );
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        // Alleen bij integer posities tonen (half-integers
                        // als 0.5, 1.5 etc. moeten geen label tonen — anders
                        // wordt dezelfde datum meerdere keren weergegeven).
                        if (value % 1 != 0) return const Text('');
                        final index = value.toInt();
                        if (index < 0 || index >= titles.length) {
                          return const Text('');
                        }
                        final toonLabel =
                            index % labelStap == 0 || index == titles.length - 1;
                        if (!toonLabel) return const Text('');
                        return Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            titles[index],
                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75)),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 3,
                      getTitlesWidget: (value, meta) {
                        // Uren-as: 0 (geen slaap), 6 en de bovenkant.
                        if (value == 0) return const Text('0', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold));
                        if (value == 6 || value == maxUren) {
                          return Text(value.toInt().toString(), style: const TextStyle(fontSize: 12));
                        }
                        return const Text('');
                      },
                    ),
                  ),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                minX: -0.5,
                maxX: spots.length - 0.5,
                minY: 0,
                maxY: maxUren,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: Theme.of(context).colorScheme.primary,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 5,
                          color: _slaapKleur(spot.y, context),
                          strokeWidth: 2,
                          strokeColor: Theme.of(context).colorScheme.onPrimary,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Theme.of(context).colorScheme.primary.withAlpha(100),
                          Theme.of(context).colorScheme.primary.withAlpha(10),
                        ],
                      ),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (touchedSpot) {
                      return Theme.of(context).colorScheme.surface;
                    },
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        // Toon datum + duur, dezelfde notatie als de
                        // slaapkaart op het dashboard (7u 30m).
                        final idx = spot.x.toInt();
                        final datum = (idx >= 0 && idx < titles.length) ? '${titles[idx]}  ' : '';
                        return LineTooltipItem(
                          '$datum${_formatUren(spot.y)}',
                          TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Zelfde duurnotatie als de slaapkaart op het dashboard.
  String _formatUren(double hours) {
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0 && m > 0) return '${h}u ${m}m';
    if (h > 0) return '${h}u';
    return '${m}m';
  }

  /// Slaapduur-kleuring: te weinig rood/oranje, gezond groen, veel blauw —
  /// dezelfde signalering als de slaapwaarschuwingen in de app.
  Color _slaapKleur(double uren, BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (uren < 5) return isDark ? Colors.red.shade400 : Colors.red.shade600;
    if (uren < 6) return isDark ? Colors.orange.shade400 : Colors.orange.shade600;
    if (uren <= 9) return isDark ? Colors.green.shade400 : Colors.green.shade600;
    return isDark ? Colors.blue.shade400 : Colors.blue.shade600;
  }
}

/// Lege/een-log staat van de slaaptrend: zelfde kaartstijl, zonder grafiek
/// en zonder periodekiezer (die heeft zonder data geen zin).
class _LegeSlaapKaart extends StatelessWidget {
  final double height;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String hint;

  const _LegeSlaapKaart({
    required this.height,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: iconColor),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                hint,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
