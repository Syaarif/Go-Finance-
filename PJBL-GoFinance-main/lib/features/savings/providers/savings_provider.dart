import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/features/savings/models/savings_target.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

class SavingsProvider extends ChangeNotifier {
  static const String _keyTargets = 'gf_savings_targets_v1';
  static const String _keyCheckIns = 'gf_savings_checkins_v1';

  final List<SavingsTarget> _targets = [];
  final Set<String> _checkInDates = {};

  SavingsProvider() {
    _loadFromStorage();
  }

  List<SavingsTarget> get targets => List.unmodifiable(_targets);

  double get totalSaved =>
      _targets.fold(0, (total, target) => total + target.savedAmount);

  double get totalTarget =>
      _targets.fold(0, (total, target) => total + target.amount);

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool get hasCheckedInToday => _checkInDates.contains(_dateKey(DateTime.now()));

  int get currentStreak {
    var cursor = DateTime.now();
    if (!_checkInDates.contains(_dateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (_checkInDates.contains(_dateKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Set<int> checkedInDaysForMonth(int year, int month) {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';
    return _checkInDates
        .where((k) => k.startsWith(prefix))
        .map((k) => int.tryParse(k.split('-').last) ?? 0)
        .where((d) => d > 0)
        .toSet();
  }

  int checkInCountForMonth(int year, int month) =>
      checkedInDaysForMonth(year, month).length;

  Future<void> _loadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCheckIns = prefs.getStringList(_keyCheckIns) ?? const [];
      _checkInDates
        ..clear()
        ..addAll(savedCheckIns);

      final jsonStr = prefs.getString(_keyTargets);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        _targets.clear();
        for (final item in list) {
          final map = item as Map<String, dynamic>;
          _targets.add(
            SavingsTarget(
              id: map['id'].toString(),
              name: map['name'].toString(),
              amount: (map['amount'] as num).toDouble(),
              savedAmount: (map['savedAmount'] as num? ?? 0).toDouble(),
              targetDate: DateTime.parse(map['targetDate'].toString()),
              intervalDays: (map['intervalDays'] as num? ?? 1).toInt(),
            ),
          );
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[SavingsProvider] Gagal memuat target tabungan: $e');
    }
  }

  Future<void> _saveToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _targets
          .map((t) => {
                'id': t.id,
                'name': t.name,
                'amount': t.amount,
                'savedAmount': t.savedAmount,
                'targetDate': t.targetDate.toIso8601String(),
                'intervalDays': t.intervalDays,
              })
          .toList();
      await prefs.setString(_keyTargets, jsonEncode(list));
      await prefs.setStringList(_keyCheckIns, _checkInDates.toList());
    } catch (e) {
      debugPrint('[SavingsProvider] Gagal menyimpan target tabungan: $e');
    }
  }

  Future<void> clearLocalSession() async {
    _targets.clear();
    _checkInDates.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyTargets);
    await prefs.remove(_keyCheckIns);
    notifyListeners();
  }

  void addTarget(SavingsTarget target) {
    _targets.insert(0, target);
    notifyListeners();
    _saveToStorage();
  }

  /// Check-in harian tabungan: memasukkan nominal uang ke target tabungan
  /// sekaligus memindahkan dari saldo aktif ke saldo tabungan (jika tersedia).
  Future<bool> dailyCheckIn({
    required String targetId,
    required double amount,
    TransactionProvider? txProvider,
  }) async {
    if (amount <= 0) return false;
    final idx = _targets.indexWhere((t) => t.id == targetId);
    if (idx == -1) return false;

    final target = _targets[idx];
    if (txProvider != null) {
      final ok = txProvider.setorTabungan(
        amount,
        catatan: 'Check-in Tabungan: ${target.name}',
      );
      if (!ok) return false;
    }

    _targets[idx] = target.copyWith(savedAmount: target.savedAmount + amount);
    _checkInDates.add(_dateKey(DateTime.now()));
    notifyListeners();
    await _saveToStorage();
    return true;
  }
}