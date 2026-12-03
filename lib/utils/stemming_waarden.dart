/// Stemmingswaarden voor de dashboard-sparkline: één waarde per unieke dag op
/// de SRM-schaal (-5..+5), chronologisch, hoogstens [maxDagen] dagen.
///
/// Spiegelt de logica van de grote stemminggrafiek ([WeeklyMoodChart]): per
/// dag telt de eerste log (in de lijst staat de nieuwste eerste), en oude
/// 0-100-waarden worden omgerekend naar de SRM-schaal. Zo kloppen de
/// sparkline in de tegel en de grafiek eronder altijd met elkaar.
List<double> stemmingSparklineWaarden(
  List<Map<String, dynamic>> logs, {
  int maxDagen = 14,
}) {
  final perDag = <String, double>{};
  for (final log in logs) {
    final date = log['date']?.toString() ?? '';
    // Eerste log per dag wint (dat is de nieuwste in de aflopende lijst).
    if (date.isEmpty || perDag.containsKey(date)) continue;

    final raw = log['stemming_hoog'];
    var waarde = raw is num
        ? raw.toDouble()
        : double.tryParse(raw?.toString() ?? '') ?? 0.0;
    // Converteer oude 0-100-waarden naar -5..+5.
    if (waarde > 5 || waarde < -5) {
      waarde = (waarde - 50) / 10;
    }
    perDag[date] = waarde;
  }

  final datums = perDag.keys.toList()..sort();
  final waarden = [for (final d in datums) perDag[d]!];
  return waarden.length > maxDagen
      ? waarden.sublist(waarden.length - maxDagen)
      : waarden;
}
