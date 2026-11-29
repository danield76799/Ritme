/// Eén bron van waarheid voor de rapportperiode, afgeronde dagen en het
/// wel/niet verstreken zijn van een geplande dosis.
///
/// Alle dagberekeningen gaan via UTC-datums, zodat een 23-urige dag bij de
/// wintertijdwissel nooit als 0 dagen telt.
class ReportWindow {
  /// Datum-only, in UTC.
  final DateTime startDateUtc;

  /// Datum-only, in UTC.
  final DateTime endDateUtc;

  /// Het werkelijke generatiemoment (lokale tijd), inclusief klok.
  final DateTime generatedAt;

  ReportWindow({
    required DateTime startDate,
    required DateTime endDate,
    required this.generatedAt,
  })  : startDateUtc = DateTime.utc(startDate.year, startDate.month, startDate.day),
        endDateUtc = DateTime.utc(endDate.year, endDate.month, endDate.day);

  int get totalCalendarDays =>
      endDateUtc.difference(startDateUtc).inDays + 1;

  /// Loopt de rapportperiode tot en met de dag van [generatedAt]?
  bool get hasOngoingDay =>
      endDateUtc.isAtSameMomentAs(
        DateTime.utc(generatedAt.year, generatedAt.month, generatedAt.day),
      );

  /// Alle dagen vóór de lopende dag; de lopende dag is nog niet afgerond.
  int get completedDays => hasOngoingDay ? totalCalendarDays - 1 : totalCalendarDays;

  /// Is een geplande dosis op [scheduledAt] al verstreken op [generatedAt]?
  ///
  /// Een dosis die exact op het generatiemoment staat, geldt als verstreken.
  bool isDoseElapsed(DateTime scheduledAt) => !scheduledAt.isAfter(generatedAt);
}
