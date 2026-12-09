import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/services/aws_auth_service.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

class TransactionProvider extends ChangeNotifier {
  static const String _keySaldoAktif = 'gf_saldo_aktif_v1';
  static const String _keySaldoTabungan = 'gf_saldo_tabungan_v1';
  static const String _keyTransactions = 'gf_transactions_json_v1';
  static const String _keyDeletedTxKeys = 'gf_deleted_tx_keys_v1';
  static const String _keyDeletedBalanceDelta = 'gf_deleted_balance_delta_v1';

  double _saldoAktif = 0.0;
  double _saldoTabungan = 0.0;
  double _pendingDeletedDelta = 0.0;
  int? _defaultWalletId;
  List<TransactionModel> _all = [];
  final List<TransactionModel> _undoHistory = [];
  final Set<String> _cancelledIds = {};
  final Set<String> _deletedTxKeys = {};
  bool _isLoaded = false;
  bool _isSyncing = false;
  String? _lastSyncError;

  String _searchQuery = '';
  TransactionCategory _selectedCategory = TransactionCategory.semua;
  int _selectedTabIndex = 0;

  TransactionProvider() {
    _loadFromStorage();
  }

  double get saldoAktif => _saldoAktif;
  double get saldoTabungan => _saldoTabungan;
  bool get isLoaded => _isLoaded;
  bool get isSyncing => _isSyncing;
  String? get lastSyncError => _lastSyncError;
  List<TransactionModel> get allTransactions => List.unmodifiable(_all);
  TransactionModel? get lastUndoableTransaction =>
      _undoHistory.isEmpty ? null : _undoHistory.last;
  bool get canUndoLastTransaction => _undoHistory.isNotEmpty;

  String get searchQuery => _searchQuery;
  TransactionCategory get selectedCategory => _selectedCategory;
  int get selectedTabIndex => _selectedTabIndex;

  int? _extractInt(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final val = map[key];
      if (val is num) return val.toInt();
      if (val != null) {
        final parsed = int.tryParse(val.toString());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  Future<void> _loadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _saldoAktif = prefs.getDouble(_keySaldoAktif) ?? 0.0;
      _saldoTabungan = prefs.getDouble(_keySaldoTabungan) ?? 0.0;
      _pendingDeletedDelta = prefs.getDouble(_keyDeletedBalanceDelta) ?? 0.0;
      _deletedTxKeys
        ..clear()
        ..addAll(prefs.getStringList(_keyDeletedTxKeys) ?? const []);

      final jsonStr = prefs.getString(_keyTransactions);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        _all = list
            .map((item) =>
                TransactionModel.fromJson(item as Map<String, dynamic>))
            .toList();
      }

      final token = await AwsAuthService.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await syncFromAws();
      }
    } catch (e) {
      _lastSyncError = e.toString();
      debugPrint('[TransactionProvider] Gagal memuat data: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  /// Panggil method ini setelah Login sukses atau saat Pull-to-Refresh
  Future<void> syncFromAws() async {
    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();

    try {
      // 1. Pastikan profil user di RDS terdaftar/tersinkron lewat /me
      await AwsApiService.instance.getMyProfile();

      // 2. Ambil daftar dompet dari RDS
      final wallets = await AwsApiService.instance.getWallets();
      if (wallets.isNotEmpty) {
        final primaryWallet =
            Map<String, dynamic>.from(wallets.first as Map);
        _defaultWalletId = _extractInt(primaryWallet, ['wallet_id', 'id']);
        _saldoAktif =
            double.tryParse(primaryWallet['balance'].toString()) ?? _saldoAktif;

        if (wallets.length > 1) {
          final savingsWallet =
              Map<String, dynamic>.from(wallets[1] as Map);
          _saldoTabungan =
              double.tryParse(savingsWallet['balance'].toString()) ??
                  _saldoTabungan;
        }
      }

      // 3. Ambil daftar transaksi dari RDS (kecualikan yang sudah dihapus user)
      final rawTx = await AwsApiService.instance.getTransactions();
      final allFromAws = rawTx.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        final typeStr = (map['type'] ?? 'expense').toString();
        final isIncome = typeStr == 'income' || typeStr == 'pemasukan';
        final catName = (map['category_name'] ?? '').toString();
        final rawNote = (map['note'] ?? '').toString();
        final txId = _extractInt(map, ['transaction_id', 'id'])?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString();

        String title = catName.isNotEmpty ? catName : 'Transaksi';
        String subtitle = rawNote;
        if (rawNote.contains(' - ')) {
          final parts = rawNote.split(' - ');
          title = parts.first;
          subtitle = parts.sublist(1).join(' - ');
        } else if (rawNote.isNotEmpty) {
          title = rawNote;
          subtitle = catName;
        }

        return TransactionModel(
          id: txId,
          title: title,
          subtitle: subtitle,
          amount: double.tryParse(map['amount'].toString()) ?? 0.0,
          type: isIncome
              ? TransactionType.pemasukan
              : TransactionType.pengeluaran,
          category: _mapBackendCategory(catName),
          date: DateTime.tryParse(map['transaction_date'].toString()) ??
              DateTime.now(),
          note: rawNote,
        );
      }).toList();

      final deletedStillInAws = allFromAws.where((tx) {
        return _deletedTxKeys.contains(tx.id) ||
            _deletedTxKeys.contains(_txSignature(tx));
      }).toList();

      if (deletedStillInAws.isNotEmpty) {
        // Backend masih menyimpan transaksi yang sudah dihapus user,
        // hitung koreksi saldo secara presisi dari transaksi yang tersaring.
        var correction = 0.0;
        for (final tx in deletedStillInAws) {
          correction +=
              tx.type == TransactionType.pemasukan ? -tx.amount : tx.amount;
        }
        _pendingDeletedDelta = correction;
        _saldoAktif += _pendingDeletedDelta;
      } else {
        _pendingDeletedDelta = 0.0;
      }

      _all = allFromAws.where((tx) {
        return !_deletedTxKeys.contains(tx.id) &&
            !_deletedTxKeys.contains(_txSignature(tx));
      }).toList();

      await _saveToStorage();
    } catch (e) {
      _lastSyncError = e.toString();
      debugPrint('[TransactionProvider] Gagal sync dari AWS: $e');
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Bersihkan cache lokal saat logout agar akun berikutnya tidak tercampur
  Future<void> clearLocalSession() async {
    _saldoAktif = 0.0;
    _saldoTabungan = 0.0;
    _pendingDeletedDelta = 0.0;
    _defaultWalletId = null;
    _all = [];
    _undoHistory.clear();
    _cancelledIds.clear();
    _deletedTxKeys.clear();
    _lastSyncError = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keySaldoAktif);
    await prefs.remove(_keySaldoTabungan);
    await prefs.remove(_keyTransactions);
    await prefs.remove(_keyDeletedTxKeys);
    await prefs.remove(_keyDeletedBalanceDelta);
    notifyListeners();
  }

  String _txSignature(TransactionModel tx) =>
      '${tx.type.name}|${tx.amount.toStringAsFixed(0)}|${tx.title.trim().toLowerCase()}|${tx.date.year}-${tx.date.month}-${tx.date.day}';

  Future<void> _saveToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keySaldoAktif, _saldoAktif);
      await prefs.setDouble(_keySaldoTabungan, _saldoTabungan);
      await prefs.setDouble(_keyDeletedBalanceDelta, _pendingDeletedDelta);
      final jsonList = _all.map((t) => t.toJson()).toList();
      await prefs.setString(_keyTransactions, jsonEncode(jsonList));
      await prefs.setStringList(_keyDeletedTxKeys, _deletedTxKeys.toList());
    } catch (e) {
      debugPrint('[TransactionProvider] Gagal menyimpan ke storage: $e');
    }
  }

  /// Cocok dengan category_id di tabel categories RDS MySQL:
  /// 1=Gaji, 2=Bonus & Freelance, 3=Makanan & Minuman, 4=Transportasi,
  /// 5=Tagihan & Utilitas, 6=Belanja, 7=Hiburan, 8=Kesehatan
  int _categoryToBackendId(TransactionCategory cat) {
    switch (cat) {
      case TransactionCategory.gaji:
        return 1;
      case TransactionCategory.transfer:
        return 2;
      case TransactionCategory.makananMinuman:
        return 3;
      case TransactionCategory.transportasi:
        return 4;
      case TransactionCategory.tagihan:
        return 5;
      case TransactionCategory.belanja:
        return 6;
      case TransactionCategory.semua:
      case TransactionCategory.lainnya:
        return 7;
    }
  }

  TransactionCategory _mapBackendCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('makan') || lower.contains('minum')) {
      return TransactionCategory.makananMinuman;
    }
    if (lower.contains('transport')) return TransactionCategory.transportasi;
    if (lower.contains('belanja')) return TransactionCategory.belanja;
    if (lower.contains('tagihan') || lower.contains('utilitas')) {
      return TransactionCategory.tagihan;
    }
    if (lower.contains('gaji') || lower.contains('pemasukan')) {
      return TransactionCategory.gaji;
    }
    if (lower.contains('transfer') ||
        lower.contains('bonus') ||
        lower.contains('freelance')) {
      return TransactionCategory.transfer;
    }
    return TransactionCategory.lainnya;
  }

  Future<void> _pushTransactionToAws(TransactionModel tx) async {
    if (_cancelledIds.contains(tx.id)) return;
    try {
      if (_defaultWalletId == null) {
        await AwsApiService.instance.getMyProfile();
        final wallets = await AwsApiService.instance.getWallets();
        if (wallets.isNotEmpty) {
          final firstWallet =
              Map<String, dynamic>.from(wallets.first as Map);
          _defaultWalletId = _extractInt(firstWallet, ['wallet_id', 'id']);
        }
      }
      if (_defaultWalletId == null) {
        _lastSyncError = 'Wallet ID tidak ditemukan di backend.';
        notifyListeners();
        return;
      }

      final combinedNote = tx.subtitle.isNotEmpty
          ? '${tx.title} -${tx.subtitle}'
          : tx.title;

      await AwsApiService.instance.createTransaction(
        walletId: _defaultWalletId!,
        categoryId: _categoryToBackendId(tx.category),
        type: tx.type == TransactionType.pemasukan ? 'income' : 'expense',
        amount: tx.amount,
        note: combinedNote,
        transactionDate: tx.date.toIso8601String().split('T').first,
      );
      await syncFromAws();
    } catch (e) {
      _lastSyncError = e.toString();
      debugPrint('[TransactionProvider] Gagal kirim transaksi ke AWS: $e');
      notifyListeners();
    }
  }

  void setSearch(String q) {
    _searchQuery = q;
    notifyListeners();
  }

  void setCategory(TransactionCategory cat) {
    _selectedCategory = cat;
    notifyListeners();
  }

  void setTab(int idx) {
    _selectedTabIndex = idx;
    notifyListeners();
  }

  void addTransaction(TransactionModel tx) {
    _cancelledIds.remove(tx.id);
    _deletedTxKeys.remove(tx.id);
    _deletedTxKeys.remove(_txSignature(tx));
    _all = [tx, ..._all];
    _undoHistory.add(tx);
    if (_undoHistory.length > 20) {
      _undoHistory.removeAt(0);
    }
    if (tx.type == TransactionType.pemasukan) {
      _saldoAktif += tx.amount;
    } else {
      _saldoAktif -= tx.amount;
    }
    _saveToStorage();
    notifyListeners();
    _pushTransactionToAws(tx);
  }

  /// Memperbarui judul/status/catatan transaksi lokal berdasarkan ID (mis. status pelunasan pinjaman).
  void updateTransactionDetails(
    String id, {
    String? title,
    String? subtitle,
    String? note,
  }) {
    final idx = _all.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    final current = _all[idx];
    final nextTitle = title ?? current.title;
    final nextSubtitle = subtitle ?? current.subtitle;
    final nextNote = note ?? current.note;
    if (nextTitle == current.title &&
        nextSubtitle == current.subtitle &&
        nextNote == current.note) {
      return;
    }
    _all[idx] = TransactionModel(
      id: current.id,
      title: nextTitle,
      subtitle: nextSubtitle,
      amount: current.amount,
      type: current.type,
      category: current.category,
      date: current.date,
      note: nextNote,
      incomeFrequency: current.incomeFrequency,
    );
    _saveToStorage();
    notifyListeners();
  }

  /// Membatalkan/menghapus transaksi yang sudah terlanjur dicatat atau di-scan
  /// dan mengembalikan saldo aktif ke kondisi semula.
  bool undoTransaction(TransactionModel tx) {
    // Transaksi dua pihak (APPROVED) tidak boleh dihapus sepihak.
    if (tx.isLockedApproved) return false;
    _cancelledIds.add(tx.id);
    _undoHistory.removeWhere((item) => item.id == tx.id);

    int idx = _all.indexWhere((item) => item.id == tx.id);
    if (idx == -1) {
      // Fallback jika id sudah berubah setelah syncFromAws
      idx = _all.indexWhere(
        (item) =>
            item.amount == tx.amount &&
            item.type == tx.type &&
            item.title == tx.title &&
            item.date.year == tx.date.year &&
            item.date.month == tx.date.month &&
            item.date.day == tx.date.day,
      );
    }
    if (idx == -1) return false;

    final removed = _all[idx];
    _deletedTxKeys.add(removed.id);
    _deletedTxKeys.add(_txSignature(removed));
    _all = List<TransactionModel>.from(_all)..removeAt(idx);
    if (removed.type == TransactionType.pemasukan) {
      _saldoAktif -= removed.amount;
      _pendingDeletedDelta -= removed.amount;
    } else {
      _saldoAktif += removed.amount;
      _pendingDeletedDelta += removed.amount;
    }
    _saveToStorage();
    notifyListeners();
    AwsApiService.instance.deleteTransaction(removed.id).then((deletedOnAws) {
      if (deletedOnAws) {
        _pendingDeletedDelta = 0.0;
        syncFromAws();
      }
    });
    return true;
  }

  /// Meng-undo pencatatan/scan terakhir yang dilakukan pada sesi ini.
  TransactionModel? undoLastTransaction() {
    if (_undoHistory.isEmpty) return null;
    final last = _undoHistory.removeLast();
    final ok = undoTransaction(last);
    return ok ? last : null;
  }

  bool setorTabungan(double nominal, {String? catatan}) {
    if (nominal <= 0) return false;
    if (_saldoAktif < nominal) return false;

    _saldoAktif -= nominal;
    _saldoTabungan += nominal;

    final tx = TransactionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: 'Setor Tabungan',
      subtitle: catatan != null && catatan.isNotEmpty
          ? catatan
          : 'Tabungan Masa Depan',
      amount: nominal,
      type: TransactionType.pengeluaran,
      category: TransactionCategory.lainnya,
      date: DateTime.now(),
      note: 'Setor ke Saldo Tabungan',
    );
    _all = [tx, ..._all];

    _saveToStorage();
    notifyListeners();
    _pushTransactionToAws(tx);
    return true;
  }

  bool tarikTabungan(double nominal, {String? catatan}) {
    if (nominal <= 0) return false;
    if (_saldoTabungan < nominal) return false;

    _saldoTabungan -= nominal;
    _saldoAktif += nominal;

    final tx = TransactionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: 'Tarik Tabungan',
      subtitle: catatan != null && catatan.isNotEmpty
          ? catatan
          : 'Pencairan Tabungan',
      amount: nominal,
      type: TransactionType.pemasukan,
      category: TransactionCategory.transfer,
      date: DateTime.now(),
      note: 'Tarik dari Tabungan ke Saldo Aktif',
    );
    _all = [tx, ..._all];

    _saveToStorage();
    notifyListeners();
    _pushTransactionToAws(tx);
    return true;
  }

  void topUpSaldo(double nominal, {String? sumber}) {
    if (nominal <= 0) return;
    _saldoAktif += nominal;

    final tx = TransactionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: 'Top Up Saldo',
      subtitle: sumber ?? 'Pemasukan Tunai/Transfer',
      amount: nominal,
      type: TransactionType.pemasukan,
      category: TransactionCategory.transfer,
      date: DateTime.now(),
      note: 'Penambahan saldo aktif',
    );
    _all = [tx, ..._all];

    _saveToStorage();
    notifyListeners();
    _pushTransactionToAws(tx);
  }

  List<TransactionModel> get filtered {
    final now = DateTime.now();
    return _all.where((tx) {
      bool inPeriod = true;
      if (_selectedTabIndex == 0) {
        inPeriod = tx.date.year == now.year &&
            tx.date.month == now.month &&
            tx.date.day == now.day;
        if (!_all.any((t) =>
            t.date.year == now.year &&
            t.date.month == now.month &&
            t.date.day == now.day)) {
          inPeriod = true;
        }
      } else if (_selectedTabIndex == 1) {
        final weekAgo = now.subtract(const Duration(days: 7));
        inPeriod = tx.date.isAfter(weekAgo);
      } else {
        inPeriod = tx.date.year == now.year && tx.date.month == now.month;
      }

      bool inCategory = _selectedCategory == TransactionCategory.semua ||
          tx.category == _selectedCategory;

      bool inSearch = _searchQuery.isEmpty ||
          tx.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          tx.subtitle.toLowerCase().contains(_searchQuery.toLowerCase());

      return inPeriod && inCategory && inSearch;
    }).toList();
  }

  Map<DateTime, List<TransactionModel>> get groupedByDate {
    final result = <DateTime, List<TransactionModel>>{};
    for (final tx in filtered) {
      final key = DateTime(tx.date.year, tx.date.month, tx.date.day);
      result.putIfAbsent(key, () => []).add(tx);
    }
    return Map.fromEntries(
      result.entries.toList()..sort((a, b) => b.key.compareTo(a.key)),
    );
  }

  double get totalPemasukan => _all
      .where((t) => t.type == TransactionType.pemasukan)
      .fold(0.0, (s, t) => s + t.amount);

  double get totalPengeluaran => _all
      .where((t) => t.type == TransactionType.pengeluaran)
      .fold(0.0, (s, t) => s + t.amount);
}