import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/data/collections.dart';
import '../../../../core/data/firestore_support.dart';
import '../../../../core/data/stock_ledger.dart';
import '../../domain/entities/dashboard_entities.dart';

class DashboardRemoteDatasource {
  DashboardRemoteDatasource({required FirebaseFirestore firestore})
    : _db = firestore,
      _reports = Reports(firestore);

  final FirebaseFirestore _db;
  final Reports _reports;

  Future<DashboardSummary> getDashboardSummary() async {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekAgo = todayStart.subtract(const Duration(days: 7));

    // Operator counts via aggregate — avoids loading every user document
    // (which also contains phone numbers and fixed salaries).
    final totalOps = (await _db.collection(Col.users).count().get()).count ?? 0;
    final activeOps =
        (await _db
                .collection(Col.users)
                .where('isActive', isEqualTo: true)
                .count()
                .get())
            .count ??
        0;

    // Health reports today via aggregate count (was a full doc read).
    final healthToday =
        (await _countSince(Col.frameHealth, todayStart)) +
        (await _countSince(Col.sheetHealth, todayStart));

    // Production details are still read as documents: the per-day chart and
    // today's totals need each row (embedded line items are not fetched here
    // beyond what the query returns).
    final weekFrame = await _reports.list(
      Col.frameProductionDetails,
      startDate: weekAgo,
    );
    final weekSheet = await _reports.list(
      Col.sheetProductionDetails,
      startDate: weekAgo,
    );

    bool isToday(DocRow r) => !r.date('date').isBefore(todayStart);
    final todayFrameWeight = weekFrame
        .where(isToday)
        .fold<double>(0, (s, r) => s + r.real('totalWeight'));
    final todaySheetFeet = weekSheet
        .where(isToday)
        .fold<double>(0, (s, r) => s + r.real('totalRunningFeet'));

    // Efficiency averages via aggregate (index-only, no document reads).
    final avgFrameEff = await _averageEfficiency(
      Col.frameProductionWeight,
      weekAgo,
    );
    final avgSheetEff = await _averageEfficiency(Col.sheetRunningFeet, weekAgo);

    final frameStock = await _stock(StockKind.frame);
    final sheetStock = await _stock(StockKind.sheet);

    return DashboardSummary(
      totalOperators: totalOps,
      activeOperators: activeOps,
      healthReportsToday: healthToday,
      todayFrameWeight: todayFrameWeight,
      todaySheetRunningFeet: todaySheetFeet,
      avgFrameEfficiency: avgFrameEff,
      avgSheetEfficiency: avgSheetEff,
      weeklyFrameProduction: _toDailyList(_byDay(weekFrame, 'totalWeight')),
      weeklySheetProduction: _toDailyList(
        _byDay(weekSheet, 'totalRunningFeet'),
      ),
      frameStock: frameStock,
      sheetStock: sheetStock,
    );
  }

  Map<String, double> _byDay(List<DocRow> rows, String field) {
    final out = <String, double>{};
    for (final r in rows) {
      final d = r.date('date');
      final key = '${d.year}-${d.month}-${d.day}';
      out[key] = (out[key] ?? 0) + r.real(field);
    }
    return out;
  }

  List<DailyProduction> _toDailyList(Map<String, double> byDay) {
    return byDay.entries.map((e) {
      final parts = e.key.split('-').map(int.parse).toList();
      return DailyProduction(
        date: DateTime(parts[0], parts[1], parts[2]),
        value: e.value,
      );
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  Future<int> _countSince(String collection, DateTime since) async {
    return (await _db
                .collection(collection)
                .where('date', isGreaterThanOrEqualTo: dateKey(since))
                .count()
                .get())
            .count ??
        0;
  }

  Future<double> _averageEfficiency(String collection, DateTime since) async {
    final snap = await _db
        .collection(collection)
        .where('date', isGreaterThanOrEqualTo: dateKey(since))
        .aggregate(average('efficiencyPercentage'))
        .get();
    return snap.getAverage('efficiencyPercentage') ?? 0;
  }

  Future<StockSummary> _stock(String kind) async {
    final data = await StockLedger.read(_db, kind);
    final breakdown =
        data.variants
            .map(
              (v) => StockLineItem(
                variant: v.variant,
                density: v.density,
                color: v.color,
                produced: v.produced,
                packed: v.packed,
                rejected: v.rejected,
              ),
            )
            .where((item) => item.inStock != 0)
            .toList()
          ..sort((a, b) => b.inStock.compareTo(a.inStock));
    return StockSummary(
      totalProduced: data.totalProduced,
      totalPacked: data.totalPacked,
      totalRejected: data.totalRejected,
      stockInPlace: data.totalProduced - data.totalPacked - data.totalRejected,
      breakdown: breakdown,
    );
  }
}
