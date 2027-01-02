part of 'dashboard_screen.dart';

extension _DashboardCards on _DashboardScreenState {
  Widget _buildGreetingCard(String username, String dateStr, bool isDark) {
    return AnimatedBuilder(
      animation: _greetingAnimation,
      builder: (context, child) => FadeTransition(
        opacity: _greetingAnimation,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero).animate(_greetingAnimation),
          child: child,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.largeRadius),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: AppTheme.heroGradient(context),
            boxShadow: [
              BoxShadow(
                // In light mode was dit #B4A8D4 (paars) — een kleur uit een
                // ander merk. Nu een teal-tint die bij de kaart hoort.
                color: (isDark
                        ? Colors.black
                        : const Color(0xFF4FB2C1))
                    .withValues(alpha: isDark ? 0.35 : 0.22),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Decoratieve gloeiende vormen (geen interactie, geen tekst).
              Positioned(
                top: -48,
                right: -42,
                child: _HeroOrb(size: 150, brightness: Theme.of(context).brightness),
              ),
              Positioned(
                bottom: -56,
                left: -52,
                child: _HeroOrb(size: 120, brightness: Theme.of(context).brightness, strong: false),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: _buildGreetingContent(username, dateStr),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// De inhoud van de begroetingskaart (losse widget zodat de hero met
  /// decoratieve vormen kan lay-outen zonder dat de boom te diep wordt).
  Widget _buildGreetingContent(String username, String dateStr) {
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _getGreeting(username),
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.black
                              : Colors.white)
                          .withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.today,
                            size: 14,
                            color: AppTheme.primaryTextOn(Theme.of(context).brightness)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            dateStr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_dagStreak > 0) const SizedBox(width: 8),
                if (_dagStreak > 0) _buildStreakChip(),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildTimeChip(Icons.wb_sunny_outlined, AppLocalizations.of(context).opstaan, _settings?['target_opstaan'] ?? '08:00'),
                _buildTimeChip(Icons.bedtime, AppLocalizations.of(context).slapen, _settings?['target_slapen'] ?? '23:00'),
              ],
            ),
          ],
    );
  }

  Widget _buildTimeChip(IconData icon, String label, String time) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, '/settings'),
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            border: AppTheme.cardBorder(context),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.onSurface, size: 16),
              const SizedBox(width: 6),
              // De chip mag niet krimpen: dan wordt de tijd afgeknipt.
              // Hij staat in een Wrap, dus hij springt op de volgende regel
              // in plaats van te krimpen.
              Text(
                AppLocalizations.of(context)
                    .dashboardTijdchip(label, time),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 4),
              Icon(Icons.edit_outlined, size: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTodayHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Tikbaar: hiermee kies je de dag waarvan het dashboard de
        // check-ins toont (de herbouw had de datumkiezer verloren).
        Flexible(
          child: InkWell(
            onTap: () => _selectDate(context),
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today, size: 20, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _formatSelectedDate(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.expand_more, size: 18, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                ],
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            AppLocalizations.of(context)
                .dagStatusMeter(_checkinTypes.length, 4),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onPrimaryContainer),
          ),
        ),
      ],
    );
  }

  Set<DateTime> _filledDays() {
    final days = <DateTime>{};
    for (final log in _dailyLogs) {
      final ds = log['date']?.toString();
      if (ds == null || ds.isEmpty) continue;
      final d = DateTime.tryParse(ds);
      if (d == null) continue;
      if (ochtendGedaan(log) || avondGedaan(_srmActivitiesList, ds)) {
        days.add(DateTime(d.year, d.month, d.day));
      }
    }
    return days;
  }

  Widget _buildWeekStrip() {
    return WeekStrip(
      filledDays: _filledDays(),
      weekStart: WeekStrip.mondayOf(_selectedDate),
      selected: _selectedDate,
      onSelected: (dag) {
        if (dag.year == _selectedDate.year &&
            dag.month == _selectedDate.month &&
            dag.day == _selectedDate.day) {
          return;
        }
        HapticFeedback.selectionClick();
        _updateState(() => _selectedDate = dag);
        _loadDataForDate(dag);
      },
      onShiftWeek: (stap) {
        HapticFeedback.selectionClick();
        final nieuw = _selectedDate.add(Duration(days: stap * 7));
        _updateState(() => _selectedDate = nieuw);
        _loadDataForDate(nieuw);
      },
    );
  }

  Widget _buildTaskGrid() {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.12,
      children: [
        _StaggeredCard(
          animation: _cardAnimations[0],
          child: _buildCheckinCard(context, icon: lucideIcon('sun'), accent: TileAccent.morning, title: AppLocalizations.of(context).ochtendCheckIn, route: '/morning-checkin', date: _selectedDate, isOchtend: true),
        ),
        _StaggeredCard(
          animation: _cardAnimations[1],
          child: _buildCheckinCard(context, icon: lucideIcon('moonStar'), accent: TileAccent.evening, title: AppLocalizations.of(context).avondCheckIn, route: '/evening-checkin', date: _selectedDate, isOchtend: false),
        ),
        _StaggeredCard(
          animation: _cardAnimations[2],
          child: _buildActionCard(context, icon: lucideIcon('pill'), accent: TileAccent.medication, title: AppLocalizations.of(context).medicatie, route: '/medication', isCompleted: _checkinTypes.contains('medicatie'), meta: _medExpected > 0 ? '$_medTaken/$_medExpected' : null, metaIcon: lucideIcon('pill')),
        ),
        _StaggeredCard(
          animation: _cardAnimations[3],
          child: _buildActionCard(context, icon: lucideIcon('bookOpen'), accent: TileAccent.journal, title: AppLocalizations.of(context).dagboek, route: '/dagboek', isCompleted: _checkinTypes.contains('dagboek')),
        ),
      ],
    );
  }

  Widget _buildSecondaryActions() {
    return Row(
      children: [
        Expanded(
          child: _SecondaryActionButton(
            icon: lucideIcon('fileText'),
            label: AppLocalizations.of(context).rapport,
            accent: TileAccent.report,
            onTap: () => Navigator.pushNamed(context, '/rapport'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SecondaryActionButton(
            icon: lucideIcon('calendarDays'),
            label: AppLocalizations.of(context).afspraken,
            accent: TileAccent.appointments,
            onTap: () => Navigator.pushNamed(context, '/appointments'),
          ),
        ),
      ],
    );
  }

  Widget _buildCheckinCard(BuildContext context, {required IconData icon, required TileAccent accent, required String title, required String route, DateTime? date, bool isOchtend = false}) {
    final ds = '${date!.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    bool hasLog = isOchtend ? _dailyLogs.where((l) => l['date'] == ds).any(ochtendGedaan) : avondGedaan(_srmActivitiesList, ds);
    // Tijdregel met echte data: opgestaan (SRM 'Opstaan') resp. bedtijd
    // (SRM 'Naar bed'). Alleen tonen als die tijd echt bekend is.
    String? meta;
    if (hasLog) {
      final activiteit = isOchtend ? 'Opstaan' : 'Naar bed';
      for (final a in _srmActivitiesList) {
        if (a['date']?.toString() != ds) continue;
        if (a['activity_type']?.toString() != activiteit) continue;
        final tijd = a['actual_time']?.toString() ?? '';
        if (tijd.isEmpty) continue;
        meta = tijd.length > 5 ? tijd.substring(0, 5) : tijd;
        break;
      }
    }
    return _buildActionCard(context, icon: icon, accent: accent, title: title, route: route, isCompleted: hasLog, meta: meta);
  }

  Widget _buildActionCard(BuildContext context, {required IconData icon, required TileAccent accent, required String title, required String route, bool isCompleted = false, String? meta, IconData? metaIcon}) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accentKleur = accent.colorFor(brightness);
    final isDark = brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final success = AppTheme.successOn(brightness);
    return OpenContainer<bool>(
      transitionType: ContainerTransitionType.fadeThrough,
      transitionDuration: const Duration(milliseconds: 400),
      closedElevation: 0,
      closedColor: Colors.transparent,
      closedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      openColor: theme.scaffoldBackgroundColor,
      onClosed: (_) {
        _loadData();
        if (dagenVerschil(_selectedDate) != 0) _loadDataForDate(_selectedDate);
      },
      closedBuilder: (context, openContainer) => InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          openContainer();
        },
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  accentKleur.withValues(alpha: isDark ? 0.28 : 0.22),
                  AppTheme.tileSurface(context, accentKleur),
                ),
                AppTheme.tileSurface(context, accentKleur),
              ],
            ),
            border: Border.all(
              color: isCompleted
                  ? AppTheme.accentMint.withValues(alpha: 0.75)
                  : accentKleur.withValues(alpha: 0.45),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: accentKleur.withValues(alpha: 0.20),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          padding: const EdgeInsets.all(8),
          child: Stack(
            children: [
              // Zacht watermerk rechtsonder voor diepte.
              Positioned(
                right: -18,
                bottom: -22,
                child: Icon(
                  icon,
                  size: 132,
                  color: accentKleur.withValues(alpha: isDark ? 0.18 : 0.15),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TileIconBadge(
                        icon: icon,
                        accent: accent,
                        size: 46,
                        iconSize: 22,
                      ),
                      if (isCompleted)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: success.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.check, color: success, size: 18),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      letterSpacing: -0.1,
                      color: isDark ? AppTheme.darkText : AppTheme.textCharcoal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Status als getinte pil (zoals het vinkje), met de dagcijfers
                  // (tijd resp. voortgang) ernaast. De secundaire tekst naast de
                  // pil wrapt over maximaal twee regels.
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isCompleted
                              ? success.withValues(alpha: 0.14)
                              : AppTheme.mutedText(context).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCompleted ? Icons.check_circle_outline : Icons.circle_outlined,
                              size: 12,
                              color: isCompleted ? success : AppTheme.secondaryText(context),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                isCompleted ? l10n.tegelGedaan : l10n.tegelNogTeDoen,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isCompleted ? success : AppTheme.secondaryText(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        ),
                      ),
                      if (meta != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          metaIcon ?? Icons.schedule,
                          size: 12,
                          color: AppTheme.secondaryText(context),
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            meta,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.secondaryText(context),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      openBuilder: (context, closeContainer) => _routeBuilder(route, closeContainer: closeContainer),
    );
  }

  Widget _buildOverviewHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            AppLocalizations.of(context).overzicht,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (_lastUpdated != null)
          Flexible(
            child: Text(
              _formatLastUpdated(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
            ),
          ),
      ],
    );
  }

  // --- Helper methods from original file ---
  List<double> _slaapSparkline() {
    final gesorteerd = _sleepPerDay.keys.toList()..sort();
    return [for (final d in gesorteerd.skip(gesorteerd.length > 14 ? gesorteerd.length - 14 : 0)) _sleepPerDay[d]!];
  }

  List<double> _srtSparkline() {
    final perDag = <String, List<int>>{};
    for (final a in _srmActivitiesList) {
      final actualTime = a['actual_time'];
      final rawPScore = a['p_score'];
      if (actualTime == null || rawPScore == null) continue;
      final int pScore = rawPScore is int ? rawPScore : int.tryParse(rawPScore.toString()) ?? 0;
      if (pScore <= 0) continue;
      final date = a['date']?.toString();
      if (date == null || date.isEmpty) continue;
      perDag.putIfAbsent(date, () => []).add(pScore);
    }
    final gesorteerd = perDag.keys.toList()..sort();
    return [for (final d in gesorteerd.skip(gesorteerd.length > 14 ? gesorteerd.length - 14 : 0)) perDag[d]!.reduce((x, y) => x + y) / perDag[d]!.length];
  }

  /// Gemiddelde stemming over het sparkline-venster (SRM -5..+5), of null als
  /// er nog geen logs zijn. Dezelfde dagselectie als [stemmingSparklineWaarden],
  /// zodat de kaartwaarde en de lijn eronder altijd kloppen.
  double? get _stemmingGemiddelde {
    final waarden = stemmingSparklineWaarden(_weeklyLogs);
    if (waarden.isEmpty) return null;
    return waarden.reduce((a, b) => a + b) / waarden.length;
  }

  Widget _buildMetricCard(BuildContext context, {required IconData icon, required String title, required String? value, String? emptyValue, String? subtitle, String? secondSubtitle, String? emptyHint, required Color color, required String route, bool isEmpty = false, Widget? footer, List<double>? sparkline, Color? sparklineKleur, bool sparklineNulLijn = false}) {
    final theme = Theme.of(context);
    return OpenContainer<bool>(
      transitionType: ContainerTransitionType.fadeThrough,
      transitionDuration: const Duration(milliseconds: 400),
      closedElevation: 0,
      closedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppTheme.cardBorderColor(context))),
      closedColor: theme.cardColor,
      openColor: theme.scaffoldBackgroundColor,
      onClosed: (_) { _loadData(); if (dagenVerschil(_selectedDate) != 0) _loadDataForDate(_selectedDate); },
      openBuilder: (context, _) => _routeBuilder(route),
      closedBuilder: (context, openContainer) => MetricCardShell(
        icon: icon, color: color, onTap: openContainer,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (isEmpty && emptyHint != null)
              Text(emptyHint, style: TextStyle(fontSize: 14, color: AppTheme.secondaryText(context)))
            else if (subtitle != null)
              Text(subtitle, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: theme.textTheme.bodyMedium?.color)),
            if (value != null)
              // Het getal is de held van de kaart: 28px, met een
              // terugval voor ongewoon lange waarden ("Niet beschikbaar").
              Text(
                value,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: value.length > 12 ? 16 : 28,
                  height: 1.15,
                ),
              )
            else if (emptyValue != null)
              // Dit is een zin, geen getal — daarom blijft hij klein.
              Text(
                emptyValue,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppTheme.secondaryText(context),
                ),
              ),
            if (secondSubtitle != null) Text(secondSubtitle, style: TextStyle(fontSize: 13, color: AppTheme.secondaryText(context))),
            if (footer != null) ...[const SizedBox(height: 8), footer],
            if (!isEmpty && sparkline != null && sparkline.length >= 2) ...[const SizedBox(height: 8), Sparkline(waarden: sparkline, kleur: sparklineKleur ?? color, toonNulLijn: sparklineNulLijn)],
          ],
        ),
      ),
    );
  }

  /// De geselecteerde dag om aan een scherm mee te geven, of null als het
  /// vandaag is. Zie [dagboekDatumArgument] voor waarom dit niet uit een
  /// Duration mag worden afgeleid.
  String? get _initialDateArg => dagboekDatumArgument(_selectedDate);

  Widget _routeBuilder(String route, {void Function({bool? returnValue})? closeContainer}) {
    switch (route) {
      case '/mood': return MoodAssessmentScreen(onClose: closeContainer == null ? null : (saved) => closeContainer(returnValue: saved));
      case '/dagboek': return DagboekScreen(initialDate: _initialDateArg, onClose: closeContainer == null ? null : (saved) => closeContainer(returnValue: saved));
      case '/morning-checkin': return MorningCheckInScreen(initialDate: _initialDateArg, onClose: closeContainer == null ? null : (saved) => closeContainer(returnValue: saved));
      case '/evening-checkin': return EveningCheckInScreen(initialDate: _initialDateArg, onClose: closeContainer == null ? null : (saved) => closeContainer(returnValue: saved));
      case '/activity': return const ActivityScreen();
      case '/medication': return const MedicationScreen();
      case '/weight': return const WeightScreen();
      case '/appointments': return const AppointmentsScreen();
      case '/voortekenen': return const VoortekenenScreen();
      case '/crisisplan': return const CrisisPlanScreen();
      case '/rapport': return const RapportScreen();
      case '/sleep-detail': return const SleepDetailScreen();
      case '/rhythm-detail': return const RhythmDetailScreen();
      case '/statistics': return const StatistiekenScherm();
      default: return const SizedBox.shrink();
    }
  }

  Widget _buildAlertCard(Alert alert, ThemeData theme) {
    AlertSeverity severity = alert.severity == 'high' ? AlertSeverity.high : AlertSeverity.medium;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(color: severity == AlertSeverity.high ? AppTheme.error : AppTheme.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(severity == AlertSeverity.high ? Icons.warning_amber : Icons.warning, color: severity == AlertSeverity.high ? AppTheme.error : AppTheme.warning, size: 24),
              const SizedBox(width: 12),
              Expanded(child: Text(alert.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
            ],
          ),
          const SizedBox(height: 8),
          Text(alert.message, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          Text(AppLocalizations.of(context).geregistreerdOp(DateTime.now().toLocal().toString().split(' ')[0]), style: TextStyle(fontSize: 12, color: theme.textTheme.bodyMedium?.color)),
        ],
      ),
    );
  }

  Color _getSrtColor(double score) {
    if (score <= 20) return AppTheme.error;
    if (score <= 40) return AppTheme.warning;
    if (score <= 60) return AppTheme.success;
    return Theme.of(context).colorScheme.primary;
  }

  String _getSrtLabel(double score, BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (score <= 20) return l10n.laag;
    if (score <= 40) return l10n.matigLabel;
    if (score <= 60) return l10n.goed;
    return l10n.uitstekendLabel;
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime.now(),
      locale: Localizations.localeOf(context).languageCode == 'nl' ? const Locale('nl', 'NL') : null,
      helpText: AppLocalizations.of(context).kiesDatum,
      cancelText: AppLocalizations.of(context).annuleren,
      confirmText: AppLocalizations.of(context).bekijken,
    );
    if (picked != null && mounted) {
      _updateState(() => _selectedDate = picked);
      _loadDataForDate(picked);
    }
  }

  Future<void> _loadDataForDate(DateTime date) async {
    try {
      final ds = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      final venster = weekVenster(date);
      final results = await Future.wait([
        db.getSettings(),
        db.getDailyLogsRange(venster[0], venster[1]),
        db.getSrmActivitiesRange(venster[0], venster[1]),
      ]);
      if (!mounted) return;
      final settings = results[0] as Map<String, dynamic>?;
      final dailyLogs = results[1] as List<Map<String, dynamic>>;
      final weeklyActivities = results[2] as List<Map<String, dynamic>>;
      final selectedDs = ds;
      final todayLogForDate = dailyLogs.where((l) => l['date'] == selectedDs).firstOrNull;
      final todayActsForDate = weeklyActivities.where((a) => a['date'] == selectedDs).toList();
      final checkinTypesForDate = <String>{};
      if (todayLogForDate != null && ochtendGedaan(todayLogForDate)) checkinTypesForDate.add('ochtend');
      try {
        final intake = await db.getMedicationIntake(selectedDs);
        if (intake.any((row) => (row['aantal_ingenomen'] is int ? row['aantal_ingenomen'] : int.tryParse(row['aantal_ingenomen']?.toString() ?? '') ?? 0) > 0)) checkinTypesForDate.add('medicatie');
      } catch (e, stack) {
        AppLogger.warning(
          'Medicatie-inname voor $selectedDs laden mislukt',
          error: e,
          stackTrace: stack,
        );
      }
      try {
        final dagboek = await db.getDagboek(selectedDs);
        if (dagboek != null) checkinTypesForDate.add('dagboek');
      } catch (e, stack) {
        AppLogger.warning(
          'Dagboek voor $selectedDs laden mislukt',
          error: e,
          stackTrace: stack,
        );
      }
      if (avondGedaan(todayActsForDate, selectedDs)) checkinTypesForDate.add('avond');
      _updateState(() {
        _settings = settings;
        _dailyLogs = dailyLogs;
        _srmActivitiesList = weeklyActivities;
        _checkinTypes = checkinTypesForDate;
      });
    } catch (e, stack) {
      AppLogger.error(
        'Gegevens voor geselecteerde datum laden mislukt',
        error: e,
        stackTrace: stack,
      );
    }
  }

  String _formatSelectedDate(BuildContext context) {
    // Niet uit een Duration: dat gaf 0 voor 'gisteren 23:00 tegenover
    // vandaag 01:00', waarna de kop "Vandaag" zei terwijl je op een verleden
    // dag stond. Zie dagenVerschil.
    final diff = dagenVerschil(_selectedDate);
    final locale = Localizations.localeOf(context).languageCode;
    if (diff == 0) return locale == 'nl' ? 'Vandaag' : 'Today';
    if (diff == -1) return locale == 'nl' ? 'Gisteren' : 'Yesterday';
    if (diff == -2) return locale == 'nl' ? 'Eergisteren' : 'Day before yesterday';
    if (diff > 0) return locale == 'nl' ? 'Overmorgen' : 'Tomorrow';
    return DateFormat('d MMMM', locale).format(_selectedDate);
  }

  Widget _buildStreakChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulsingFlame(
            color: AppTheme.streakText(Theme.of(context).brightness),
            semanticLabel: AppLocalizations.of(context).streakMeerdereDagen(_dagStreak),
          ),
          const SizedBox(width: 5),
          Text(
            _dagStreak == 1 ? AppLocalizations.of(context).streakEenDag : AppLocalizations.of(context).streakMeerdereDagen(_dagStreak),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.streakText(Theme.of(context).brightness)),
          ),
        ],
      ),
    );
  }
}
