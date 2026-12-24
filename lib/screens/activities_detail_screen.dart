import 'package:flutter/material.dart';
import '../utils/activity_icon.dart';
import '../utils/activity_type_l10n.dart';
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../generated/l10n/app_localizations.dart';

class ActivitiesDetailScreen extends StatefulWidget {
  const ActivitiesDetailScreen({super.key});

  @override
  State<ActivitiesDetailScreen> createState() => _ActivitiesDetailScreenState();
}

class _ActivitiesDetailScreenState extends State<ActivitiesDetailScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _dailyActivities = [];
  int _totalCount = 0;
  Map<String, int> _typeBreakdown = {};
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData(context);
    });
  }

  Future<void> _loadData(BuildContext context) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final now = DateTime.now();
      
      List<Map<String, dynamic>> daysData = [];
      Map<String, int> typeCounts = {};
      int total = 0;

      for (int i = 0; i < 7; i++) {
        final checkDate = now.subtract(Duration(days: i));
        final checkDateStr = '${checkDate.year}-${checkDate.month.toString().padLeft(2, '0')}-${checkDate.day.toString().padLeft(2, '0')}';
        final dayActivities = await db.getSrmActivities(checkDateStr);
        if (!context.mounted) return;

        if (dayActivities.isNotEmpty) {
          List<Map<String, dynamic>> acts = [];
          for (var activity in dayActivities) {
            final type = activity['activity_type']?.toString() ?? AppLocalizations.of(context).onbekend;
            acts.add({
              'type': type,
              'actual_time': activity['actual_time']?.toString() ?? '-',
              'target_time': activity['target_time']?.toString() ?? '-',
              'p_score': _parseInt(activity['p_score']),
            });
            typeCounts[type] = (typeCounts[type] ?? 0) + 1;
            total++;
          }
          
          daysData.add({
            'date': checkDateStr,
            'day': _dayName(checkDate.weekday),
            'dayFull': _dayNameFull(context, checkDate.weekday),
            'dateShort': '${checkDate.day}/${checkDate.month}',
            'activities': acts,
            'count': acts.length,
          });
        }
      }

      setState(() {
        _dailyActivities = daysData;
        _totalCount = total;
        _typeBreakdown = typeCounts;
        _isLoading = false;
      });
    } catch (e, stackTrace) {
      debugPrint('ActivitiesDetailScreen error: $e');
      debugPrint(stackTrace.toString());
      setState(() {
        _isLoading = false;
        _errorMessage = 'Kon activiteiten niet laden: $e';
      });
    }
  }

  int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  String _dayName(int weekday) {
    const days = ['', 'Ma', 'Di', 'Wo', 'Do', 'Vr', 'Za', 'Zo'];
    return days[weekday];
  }

  String _dayNameFull(BuildContext context, int weekday) {
    final l10n = AppLocalizations.of(context);
    const days = ['', 'maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag', 'zondag'];
    switch (days[weekday]) {
      case 'maandag': return l10n.maandag;
      case 'dinsdag': return l10n.dinsdag;
      case 'woensdag': return l10n.woensdag;
      case 'donderdag': return l10n.donderdag;
      case 'vrijdag': return l10n.vrijdag;
      case 'zaterdag': return l10n.zaterdag;
      case 'zondag': return l10n.zondag;
      default: return '';
    }
  }

  // Icoon komt uit de gedeelde helper: de lokale kopie miste de varianten
  // 'avondeten', 'eerste contact' en 'werk / hobby'.
  IconData _getActivityIcon(String type) => activityTypeIcon(type);

  Color _getPScoreColor(int score) {
    if (score >= 5) return Colors.green;
    if (score >= 3) return Theme.of(context).colorScheme.primary;
    if (score >= 1) return Colors.orange;
    return Colors.redAccent;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          AppLocalizations.of(context).activiteitenDezeWeek,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
          : _errorMessage != null
              ? _buildErrorState()
              : RefreshIndicator(
                  onRefresh: () => _loadData(context),
                  color: Theme.of(context).colorScheme.primary,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Summary card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Theme.of(context).colorScheme.primary,
                                Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                color: Theme.of(context).colorScheme.surface,
                                size: 32,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$_totalCount',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.surface,
                                  fontSize: 48,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppLocalizations.of(context).dagen(_totalCount),
                                style: TextStyle(color: Theme.of(context).colorScheme.onPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        
                        const SizedBox(height: 24),
                        
                        // Type breakdown
                        if (_typeBreakdown.isNotEmpty) ...[
                          Text(
                            AppLocalizations.of(context).verdelingPerType,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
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
                              children: _typeBreakdown.entries.map((entry) {
                                final percentage = _totalCount > 0 
                                    ? (entry.value / _totalCount * 100).toStringAsFixed(0)
                                    : '0';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _getActivityIcon(entry.key),
                                        color: Theme.of(context).colorScheme.primary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          entry.key.localizedActivityType(AppLocalizations.of(context)),
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${entry.value}x ($percentage%)',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                        
                        // Daily breakdown
                        Text(
                          AppLocalizations.of(context).perDag,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                          ),
                        ),
                        const SizedBox(height: 12),
                        
                        if (_dailyActivities.isEmpty)
                          _buildEmptyState(AppLocalizations.of(context).geenActiviteitenDezeWeek, AppLocalizations.of(context).voegActiviteitenToeVia)
                        else
                          ..._dailyActivities.map((day) => _buildDayCard(day)),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: AppTheme.danger(context)),
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: TextStyle(fontSize: 16, color: Colors.red[600]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _loadData(context),
            icon: const Icon(Icons.refresh),
            label: Text(AppLocalizations.of(context).opnieuwProberen),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCard(Map<String, dynamic> day) {
    final activities = (day['activities'] as List<dynamic>).cast<Map<String, dynamic>>();
    
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Day header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Text(
                  day['dayFull'],
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  day['dateShort'],
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                  ),
                  child: Text(
                    AppLocalizations.of(context).activiteitenCount(day['count']),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.surface,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Activities list
          ...activities.map((activity) => _buildActivityRow(activity)),
        ],
      ),
    );
  }

  Widget _buildActivityRow(Map<String, dynamic> activity) {
    final pScore = _parseInt(activity['p_score']);
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          Icon(
            _getActivityIcon(activity['type']),
            color: _getPScoreColor(pScore),
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (activity['type']?.toString() ?? '').localizedActivityType(AppLocalizations.of(context)),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                    color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                  ),
                ),
                if (activity['actual_time'] != '-')
                  Text(
                    AppLocalizations.of(context).omTijd(activity['actual_time']),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _getPScoreColor(pScore),
              shape: BoxShape.circle,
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
          Icon(Icons.event_busy_outlined, size: 48, color: Theme.of(context).colorScheme.outline),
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
