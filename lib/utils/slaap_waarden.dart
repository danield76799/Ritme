/// Punten voor de slaaptrend (grafiek + sparkline).
///
/// Zelfde dagselectie als [stemmingSparklineWaarden]: chronologisch, hoogstens
/// [maxDagen] unieke dagen, en dagen zonder slaapwaarde blijven weg (net als
/// de slaapkaart op het dashboard dat doet).
List<MapEntry<String, double>> slaapTrendPunten(
  Map<String, double> slaapPerDag, {
  int maxDagen = 14,
}) {
  final gesorteerd = slaapPerDag.keys.toList()..sort();
  final dagen = gesorteerd.length > maxDagen
      ? gesorteerd.sublist(gesorteerd.length - maxDagen)
      : gesorteerd;
  return [
    for (final d in dagen)
      if ((slaapPerDag[d] ?? 0) > 0) MapEntry(d, slaapPerDag[d]!),
  ];
}
