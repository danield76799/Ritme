import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../generated/l10n/app_localizations.dart';

class SleepDetailScreen extends StatefulWidget {
  const SleepDetailScreen({super.key});

  @override
  State<SleepDetailScreen> createState() => _SleepDetailScreenState();
}

class _SleepDetailScreenState extends State<SleepDetailScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _sleepData = [];
  double _avgSleep = 0;
  double _bestSleep = 0;
  double _worstSleep = 0;

  // Format hours as "9u 30m" instead of "9.5u"
  String _formatHours(double hours) {
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0 && m > 0) return '${h}u ${m}m';
    if (h > 0) return '${h}u';
    return '${m}m';
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final dailyLogs = await db.getDailyLogs();
      final now = DateTime.now();
      final weekAgo = now.subtract(const Duration(days: 7));

      final sleepEntries = <Map<String, dynamic>>[];
      final seenDates = <String>{};
      double totalSleep = 0;
      double best = 0;
      double worst = double.infinity;
      int count = 0;

      for (final log in dailyLogs) {
        final date = log['date']?.toString();
        if (date == null) continue;

        try {
          final logDate = DateTime.parse(date);
          if (logDate.isBefore(weekAgo)) continue;

          // Alleen een eerder toegevoegde geldige slaapregel wint. Een nieuwere
          // lege/ongeldige rij mag een oudere geldige meting niet verbergen.
          if (seenDates.contains(date)) continue;

          double? sleep;
          final rawSleep = log['sleep_hours'];
          final rawUren = log['uren_slaap'];
          final rawAwake = log['awake_minutes'];
          int awakeMinutes = 0;
          if (rawAwake != null) {
            if (rawAwake is num) {
              awakeMinutes = rawAwake.toInt();
            } else if (rawAwake is String) {
              awakeMinutes = int.tryParse(rawAwake) ?? 0;
            }
          }

          // EERST kijken naar sleep_hours (van slaap tracking - al correct berekend)
          if (rawSleep != null) {
            if (rawSleep is num) {
              sleep = rawSleep.toDouble();
            } else if (rawSleep is String) {
              sleep = double.tryParse(rawSleep);
            }
          }
          // Dan kijken naar uren_slaap (van mood/quick check-in - GEEN awake_minutes aftrekken)
          // uren_slaap is altijd de netto slaapduur zoals de user deze heeft ingevoerd
          if (sleep == null && rawUren != null) {
            if (rawUren is num) {
              sleep = rawUren.toDouble();
            } else if (rawUren is String) {
              sleep = double.tryParse(rawUren);
            }
          }

          // Alleen toevoegen als we geldige sleep data hebben
          if (sleep != null && sleep > 0) {
            seenDates.add(date);
            sleepEntries.add({
              'date': date,
              'sleep': sleep,
              'day': _dayName(logDate.weekday),
              'dateShort': '${logDate.day}/${logDate.month}',
              'awakeMinutes': awakeMinutes,
            });
            totalSleep += sleep;
            if (sleep > best) best = sleep;
            if (sleep < worst) worst = sleep;
            count++;
          }
        } catch (_) {
          continue;
        }
      }

      if (!mounted) return;
      setState(() {
        _sleepData = sleepEntries;
        _avgSleep = count > 0 ? totalSleep / count : 0;
        _bestSleep = best;
        _worstSleep = worst == double.infinity ? 0 : worst;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  String _dayName(int weekday) {
    final l10n = AppLocalizations.of(context);
    final days = ['', l10n.dagMa, l10n.dagDi, l10n.dagWo, l10n.dagDo, l10n.dagVr, l10n.dagZa, l10n.dagZo];
    return days[weekday];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          AppLocalizations.of(context).slaapDetailsNetto,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
          : RefreshIndicator(
              onRefresh: _loadData,
              color: Theme.of(context).colorScheme.primary,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Stats cards
                    Row(
                      children: [
                        Expanded(child: _buildStatCard(AppLocalizations.of(context).gemiddeld, _formatHours(_avgSleep), Icons.trending_flat)),
                        const SizedBox(width: 12),
                        Expanded(child: _buildStatCard(AppLocalizations.of(context).beste, _formatHours(_bestSleep), Icons.trending_up)),
                        const SizedBox(width: 12),
                        Expanded(child: _buildStatCard(AppLocalizations.of(context).minste, _formatHours(_worstSleep), Icons.trending_down)),
                      ],
                    ),
                    const SizedBox(height: 24),
                    
                    // Sleep chart
                    if (_sleepData.isNotEmpty) ...[
                      Text(
                      AppLocalizations.of(context).slaapPerDagLaatste7Dagen,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        height: 220,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: AppTheme.cardBorder(context),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: BarChart(
                          BarChartData(
                            alignment: BarChartAlignment.spaceAround,
                            maxY: 12,
                            barTouchData: BarTouchData(
                              touchTooltipData: BarTouchTooltipData(
                                getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                  final data = _sleepData[groupIndex];
                                  return BarTooltipItem(
                                    '${_formatHours(data['sleep'] as double)}\n${data['dateShort']}',
                                    TextStyle(color: Theme.of(context).colorScheme.surface, fontSize: 12),
                                  );
                                },
                              ),
                            ),
                            titlesData: FlTitlesData(
                              show: true,
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    if (value.toInt() >= 0 && value.toInt() < _sleepData.length) {
                                      return Text(
                                        _sleepData[value.toInt()]['day'],
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      );
                                    }
                                    return const Text('');
                                  },
                                  reservedSize: 30,
                                ),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 30,
                                  interval: 4,
                                  getTitlesWidget: (value, meta) {
                                    return Text(
                                      '${value.toInt()}u',
                                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                                    );
                                  },
                                ),
                              ),
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            gridData: const FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: 4,
                            ),
                            borderData: FlBorderData(show: false),
                            barGroups: _sleepData.asMap().entries.map((entry) {
                              return BarChartGroupData(
                                x: entry.key,
                                barRods: [
                                  BarChartRodData(
                                    toY: entry.value['sleep'].toDouble(),
                                    color: entry.value['sleep'] >= 7 
                                        ? Theme.of(context).colorScheme.primary 
                                        : entry.value['sleep'] >= 5 
                                            ? Colors.orange 
                                            : Colors.redAccent,
                                    width: 20,
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                    
                    const SizedBox(height: 24),
                    
                    // Sleep log list
                    Text(
                      AppLocalizations.of(context).slaapLogboek,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    if (_sleepData.isEmpty)
                      _buildEmptyState(AppLocalizations.of(context).geenSlaapdataGevonden, AppLocalizations.of(context).voegSlaapurenToe)
                    else
                      ..._sleepData.reversed.map((entry) => _buildSleepLogItem(context, entry)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSleepLogItem(BuildContext context, Map<String, dynamic> entry) {
    final l10n = AppLocalizations.of(context);
    final sleep = entry['sleep'] as double;
    final awakeMinutes = entry['awakeMinutes'] as int? ?? 0;
    final quality = sleep >= 8 ? l10n.uitstekendLabel : sleep >= 6 ? l10n.goed : sleep >= 5 ? l10n.matigLabel : l10n.slecht;
    final qualityColor = sleep >= 8 ? Theme.of(context).colorScheme.primary : sleep >= 6 ? Colors.green : sleep >= 5 ? Colors.orange : Colors.redAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: qualityColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              sleep >= 6 ? Icons.bedtime : Icons.bedtime_off,
              color: qualityColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry['day']} ${entry['dateShort']}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$quality (${awakeMinutes}m ${AppLocalizations.of(context).slaapLogAwakeMin})',
                  style: TextStyle(
                    fontSize: 14,
                    color: qualityColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _formatHours(sleep),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: AppTheme.cardBorder(context),
      ),
      child: Column(
        children: [
          Icon(Icons.nightlight_outlined, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.outline,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
