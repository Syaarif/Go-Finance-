import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:go_finance/core/services/gemini_config.dart';
import 'package:go_finance/features/analytics/models/financial_analysis_model.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

/// Service analisis pengeluaran & pendapatan harian berbasis aturan cerdas + Gemini AI.
class FinancialAiAnalystService {
  static const List<String> _geminiModels = [
    'gemini-flash-lite-latest',
    'gemini-3.1-flash-lite',
    'gemini-3.8-flash',
  ];

  static const List<String> _discretionaryKeywords = [
    'kopi',
    'coffee',
    'boba',
    'cafe',
    'kafe',
    'snack',
    'jajan',
    'cemilan',
    'es ',
    'teh ',
    'matcha',
    'minuman',
    'game',
    'topup',
    'top up',
    'hiburan',
    'nonton',
    'bioskop',
    'netflix',
    'spotify',
    'shopee',
    'tokopedia',
    'lazada',
    'tiktok',
    'gofood',
    'grabfood',
    'shopeefood',
    'nongkrong',
    'rokok',
    'vape',
    'baju',
    'sepatu',
    'skincare',
    'aksesoris',
  ];

  /// Membangun analisis lengkap.
  /// Jika [useGemini] true dan koneksi tersedia, hasil rekomendasi diperkaya oleh Gemini AI.
  Future<FinancialAnalysisReport> analyze({
    required List<TransactionModel> transactions,
    int periodDays = 30,
    bool useGemini = true,
  }) async {
    final baseline = buildLocalReport(
      transactions: transactions,
      periodDays: periodDays,
    );

    if (!useGemini || transactions.isEmpty || GeminiConfig.apiKey.isEmpty) {
      return baseline;
    }

    try {
      final aiEnhancement = await _fetchGeminiInsights(
        transactions: transactions,
        baseline: baseline,
      );
      if (aiEnhancement == null) return baseline;

      final double aiRecommendedRate =
          aiEnhancement.recommendedSavingPercent ??
              baseline.recommendedSavingRatePercent;
      final double recommendedMonthlySavings =
          baseline.recommendedSavingRatePercent > 0
              ? baseline.recommendedMonthlySavings *
                  (aiRecommendedRate / baseline.recommendedSavingRatePercent)
              : baseline.recommendedMonthlySavings;

      return FinancialAnalysisReport(
        generatedAt: baseline.generatedAt,
        analyzedDays: baseline.analyzedDays,
        totalIncome: baseline.totalIncome,
        totalExpense: baseline.totalExpense,
        dailyAvgIncome: baseline.dailyAvgIncome,
        dailyAvgExpense: baseline.dailyAvgExpense,
        currentSavingRatePercent: baseline.currentSavingRatePercent,
        recommendedSavingRatePercent: aiRecommendedRate,
        recommendedMonthlySavings: recommendedMonthlySavings,
        potentialExtraMonthlySavings: baseline.potentialExtraMonthlySavings,
        projectedTotalMonthlySavings: baseline.projectedTotalMonthlySavings,
        projectedYearlySavings: baseline.projectedYearlySavings,
        healthScore: baseline.healthScore,
        healthLabel: baseline.healthLabel,
        aiHeadline: aiEnhancement.headline ?? baseline.aiHeadline,
        aiRecommendations: aiEnhancement.recommendations.isNotEmpty
            ? aiEnhancement.recommendations
            : baseline.aiRecommendations,
        categoryBreakdowns: baseline.categoryBreakdowns,
        unnecessaryExpenses: baseline.unnecessaryExpenses,
        dailySeries: baseline.dailySeries,
        isAiPowered: true,
      );
    } catch (e) {
      debugPrint('[FinancialAiAnalyst] Fallback ke analisis lokal: $e');
      return baseline;
    }
  }

  /// Menghitung laporan analisis harian secara deterministik & instan (tanpa jaringan).
  FinancialAnalysisReport buildLocalReport({
    required List<TransactionModel> transactions,
    int periodDays = 30,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate = today.subtract(Duration(days: periodDays - 1));

    final windowTx = transactions.where((tx) {
      final d = DateTime(tx.date.year, tx.date.month, tx.date.day);
      return !d.isBefore(startDate) && !d.isAfter(today);
    }).toList();

    final sourceTx = windowTx;

    double totalIncome = 0;
    double monthlyTypeIncome = 0;
    double dailyTypeIncome = 0;
    double totalExpense = 0;
    final Map<DateTime, _DayTotals> dailyMap = {};

    for (int i = 0; i < periodDays; i++) {
      final d = startDate.add(Duration(days: i));
      dailyMap[d] = _DayTotals();
    }

    final Map<TransactionCategory, _CategoryAccum> catMap = {};

    for (final tx in sourceTx) {
      final day = DateTime(tx.date.year, tx.date.month, tx.date.day);
      dailyMap.putIfAbsent(day, () => _DayTotals());

      if (tx.isIncome) {
        totalIncome += tx.amount;
        if (tx.isMonthlyIncome) {
          monthlyTypeIncome += tx.amount;
        } else {
          dailyTypeIncome += tx.amount;
        }
        dailyMap[day]!.income += tx.amount;
      } else {
        totalExpense += tx.amount;
        dailyMap[day]!.expense += tx.amount;

        catMap.putIfAbsent(tx.category, () => _CategoryAccum());
        catMap[tx.category]!.total += tx.amount;
        catMap[tx.category]!.count += 1;
      }
    }

    final sortedDays = dailyMap.keys.toList()..sort();
    final dailySeries = sortedDays
        .map(
          (d) => DailyCashflowPoint(
            date: d,
            income: dailyMap[d]!.income,
            expense: dailyMap[d]!.expense,
          ),
        )
        .toList();

    // Gunakan rentang periode penuh (7 atau 30 hari) agar hasil analisis 7 hari
    // dan 30 hari selalu berbeda dan tidak menggelembung jika baru mencatat 1-2 hari.
    final int activeSpanDays = periodDays;

    // Rata-rata pengeluaran & pemasukan harian selama periode terpilih
    final double dailyAvgIncome = totalIncome / activeSpanDays;
    final double dailyAvgExpense = totalExpense / activeSpanDays;

    // Estimasi pemasukan bulanan yang realistis:
    // - Pemasukan bulanan (gaji, dll.) tidak dikalikan 30 lagi.
    // - Pemasukan harian (uang jajan, dll.) diskalakan ke 30 hari berdasarkan periode.
    final double monthlyIncomeEst =
        monthlyTypeIncome + (dailyTypeIncome / activeSpanDays) * 30.0;
    final double monthlyExpenseEst = dailyAvgExpense * 30.0;

    // Rasio tabungan realistis berbasis estimasi bulanan
    double currentSavingRate = 0.0;
    if (monthlyIncomeEst > 0) {
      currentSavingRate =
          ((monthlyIncomeEst - monthlyExpenseEst) / monthlyIncomeEst) * 100.0;
    }

    // Rekomendasi persentase tabungan ideal
    double recommendedSavingRate;
    if (monthlyIncomeEst <= 0) {
      recommendedSavingRate = 20.0;
    } else if (currentSavingRate >= 30) {
      recommendedSavingRate = math.min(35.0, currentSavingRate.roundToDouble());
    } else if (currentSavingRate >= 20) {
      recommendedSavingRate = 25.0;
    } else if (currentSavingRate >= 10) {
      recommendedSavingRate = 20.0;
    } else {
      recommendedSavingRate = 15.0;
    }

    // Breakdown kategori pengeluaran
    final categoryBreakdowns = catMap.entries.map((entry) {
      final pct = totalExpense > 0 ? (entry.value.total / totalExpense) * 100 : 0.0;
      return CategorySpendSummary(
        category: entry.key,
        totalAmount: entry.value.total,
        percentage: pct,
        count: entry.value.count,
      );
    }).toList()
      ..sort((a, b) => b.totalAmount.compareTo(a.totalAmount));

    // Deteksi pengeluaran yang tidak penting / bisa dikurangi
    final unnecessary = _detectUnnecessaryExpenses(
      expenses: sourceTx.where((t) => !t.isIncome).toList(),
      activeSpanDays: activeSpanDays,
    );

    final double rawExtraMonthlySavings = unnecessary.fold(
      0.0,
      (sum, item) => sum + item.potentialMonthlySaving,
    );
    // Penghematan dari pemangkasan pengeluaran tidak mungkin melebihi total pengeluaran bulanan
    final double potentialExtraMonthlySavings =
        math.min(rawExtraMonthlySavings, monthlyExpenseEst);

    final double currentMonthlyNet =
        math.max(0.0, monthlyIncomeEst - monthlyExpenseEst);

    final double recommendedMonthlySavings =
        monthlyIncomeEst > 0
            ? monthlyIncomeEst * (recommendedSavingRate / 100.0)
            : potentialExtraMonthlySavings;

    // Proyeksi total tabungan bulanan tidak boleh melebihi total pemasukan bulanan
    final double rawProjectedMonthly =
        currentMonthlyNet + potentialExtraMonthlySavings;
    final double projectedTotalMonthlySavings = monthlyIncomeEst > 0
        ? math.min(monthlyIncomeEst, rawProjectedMonthly)
        : rawProjectedMonthly;
    final double projectedYearlySavings = projectedTotalMonthlySavings * 12;

    // Skor kesehatan keuangan (0 - 100)
    int healthScore;
    String healthLabel;
    if (sourceTx.isEmpty) {
      healthScore = 50;
      healthLabel = 'Belum Ada Data';
    } else if (totalIncome == 0 && totalExpense > 0) {
      healthScore = 30;
      healthLabel = 'Perlu Pemasukan';
    } else if (currentSavingRate >= 25) {
      healthScore = 90;
      healthLabel = 'Sangat Sehat';
    } else if (currentSavingRate >= 15) {
      healthScore = 76;
      healthLabel = 'Cukup Baik';
    } else if (currentSavingRate >= 0) {
      healthScore = 58;
      healthLabel = 'Perlu Penyesuaian';
    } else {
      healthScore = 32;
      healthLabel = 'Defisit / Boros';
    }

    final fmt = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    final String headline;
    if (sourceTx.isEmpty) {
      headline =
          'Belum ada transaksi dalam $periodDays hari terakhir. Catat transaksi atau pilih rentang lain untuk melihat analisis.';
    } else if (currentSavingRate < 0) {
      headline =
          'Pengeluaranmu melebihi pemasukan. Dengan memangkas ${unnecessary.length} pos non-esensial, kamu berpotensi menabung ${fmt.format(potentialExtraMonthlySavings)}/bulan.';
    } else if (currentSavingRate < recommendedSavingRate) {
      headline =
          'Rasio tabunganmu saat ini ${currentSavingRate.toStringAsFixed(0)}%. Naikkan ke ${recommendedSavingRate.toStringAsFixed(0)}% dengan menghemat ${fmt.format(potentialExtraMonthlySavings)}/bulan dari belanja sekunder.';
    } else {
      headline =
          'Keuanganmu terjaga dengan rasio tabungan ${currentSavingRate.toStringAsFixed(0)}%. Kamu masih bisa menambah tabungan ${fmt.format(potentialExtraMonthlySavings)}/bulan dengan optimasi harian.';
    }

    final List<String> recommendations = _buildLocalRecommendations(
      sourceTx: sourceTx,
      dailyAvgExpense: dailyAvgExpense,
      recommendedSavingRate: recommendedSavingRate,
      potentialExtraMonthlySavings: potentialExtraMonthlySavings,
      unnecessary: unnecessary,
      categoryBreakdowns: categoryBreakdowns,
      fmt: fmt,
    );

    return FinancialAnalysisReport(
      generatedAt: now,
      analyzedDays: activeSpanDays,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      dailyAvgIncome: dailyAvgIncome,
      dailyAvgExpense: dailyAvgExpense,
      currentSavingRatePercent: currentSavingRate,
      recommendedSavingRatePercent: recommendedSavingRate,
      recommendedMonthlySavings: recommendedMonthlySavings,
      potentialExtraMonthlySavings: potentialExtraMonthlySavings,
      projectedTotalMonthlySavings: projectedTotalMonthlySavings,
      projectedYearlySavings: projectedYearlySavings,
      healthScore: healthScore,
      healthLabel: healthLabel,
      aiHeadline: headline,
      aiRecommendations: recommendations,
      categoryBreakdowns: categoryBreakdowns,
      unnecessaryExpenses: unnecessary,
      dailySeries: dailySeries,
      isAiPowered: false,
    );
  }

  List<UnnecessaryExpenseItem> _detectUnnecessaryExpenses({
    required List<TransactionModel> expenses,
    required int activeSpanDays,
  }) {
    if (expenses.isEmpty) return [];

    final double scaleToMonth = 30.0 / math.max(1, activeSpanDays);
    final List<UnnecessaryExpenseItem> results = [];

    // 1. Cari transaksi yang mengandung kata kunci konsumtif / impulsif
    final Map<String, List<TransactionModel>> keywordGroups = {};
    for (final tx in expenses) {
      final combined =
          '${tx.title} ${tx.subtitle} ${tx.note ?? ''}'.toLowerCase();
      final matched = _discretionaryKeywords.any((kw) => combined.contains(kw));
      if (matched) {
        final key = tx.title.trim().isEmpty ? tx.category.label : tx.title.trim();
        keywordGroups.putIfAbsent(key, () => []).add(tx);
      }
    }

    for (final entry in keywordGroups.entries) {
      final list = entry.value;
      final sum = list.fold(0.0, (s, t) => s + t.amount);
      final first = list.first;
      const cutPercent = 40;
      final monthlySaving = sum * scaleToMonth * (cutPercent / 100.0);
      final detailText = (first.note != null && first.note!.trim().isNotEmpty)
          ? first.note!.trim()
          : (first.subtitle.isNotEmpty ? first.subtitle : first.category.label);

      results.add(
        UnnecessaryExpenseItem(
          id: 'kw_${entry.key.hashCode}',
          title: entry.key,
          detail: detailText,
          category: first.category,
          totalSpent: sum,
          frequency: list.length,
          suggestedCutPercent: cutPercent,
          potentialMonthlySaving: monthlySaving,
          reason:
              'Terdeteksi sebagai pembelian konsumtif/sekunder (${list.length}x). Mengurangi $cutPercent% tidak mengganggu kebutuhan pokok.',
        ),
      );
    }

    // 2. Jika belum ada atau masih sedikit, evaluasi kategori diskresioner (belanja, makananMinuman, lainnya)
    final coveredIds = results.map((e) => e.category).toSet();
    final discretionaryCats = [
      TransactionCategory.belanja,
      TransactionCategory.makananMinuman,
      TransactionCategory.lainnya,
    ];

    for (final cat in discretionaryCats) {
      if (coveredIds.contains(cat) && results.length >= 3) continue;
      final catTx = expenses.where((t) => t.category == cat).toList();
      if (catTx.isEmpty) continue;

      final sum = catTx.fold(0.0, (s, t) => s + t.amount);
      final int cutPercent = cat == TransactionCategory.belanja
          ? 30
          : (cat == TransactionCategory.lainnya ? 35 : 20);
      final monthlySaving = sum * scaleToMonth * (cutPercent / 100.0);

      final sampleTitles = catTx.map((t) => t.title).toSet().take(3).join(', ');
      results.add(
        UnnecessaryExpenseItem(
          id: 'cat_${cat.name}',
          title: 'Pos ${cat.label}',
          detail: sampleTitles,
          category: cat,
          totalSpent: sum,
          frequency: catTx.length,
          suggestedCutPercent: cutPercent,
          potentialMonthlySaving: monthlySaving,
          reason: cat == TransactionCategory.makananMinuman
              ? 'Kurangi jajan/makan di luar dan prioritaskan masak atau bawa bekal.'
              : 'Batasi pembelian impulsif di kategori ${cat.label.toLowerCase()} sebesar $cutPercent%.',
        ),
      );
    }

    results.sort(
      (a, b) => b.potentialMonthlySaving.compareTo(a.potentialMonthlySaving),
    );
    return results.take(5).toList();
  }

  List<String> _buildLocalRecommendations({
    required List<TransactionModel> sourceTx,
    required double dailyAvgExpense,
    required double recommendedSavingRate,
    required double potentialExtraMonthlySavings,
    required List<UnnecessaryExpenseItem> unnecessary,
    required List<CategorySpendSummary> categoryBreakdowns,
    required NumberFormat fmt,
  }) {
    if (sourceTx.isEmpty) {
      return const [
        'Catat setiap pemasukan dan pengeluaran harian secara rutin.',
        'Sisihkan minimal 20% pemasukan di awal hari gajian ke Saldo Tabungan.',
        'Pisahkan kebutuhan pokok dan keinginan sebelum berbelanja.',
      ];
    }

    final tips = <String>[
      'Targetkan menabung ${recommendedSavingRate.toStringAsFixed(0)}% dari setiap pemasukan harian/bulanan sebelum dipakai belanja.',
    ];

    if (dailyAvgExpense > 0) {
      final targetDailyCap = dailyAvgExpense * 0.85;
      tips.add(
        'Batasi pengeluaran harian maksimal ${fmt.format(targetDailyCap)}/hari (turun 15% dari rata-rata saat ini ${fmt.format(dailyAvgExpense)}/hari).',
      );
    }

    if (unnecessary.isNotEmpty) {
      final top = unnecessary.first;
      tips.add(
        'Kurangi "${top.title}" sebesar ${top.suggestedCutPercent}% untuk menghemat sekitar ${fmt.format(top.potentialMonthlySaving)}/bulan.',
      );
    }

    if (categoryBreakdowns.isNotEmpty) {
      final topCat = categoryBreakdowns.first;
      tips.add(
        'Kategori terbesar adalah ${topCat.category.label} (${topCat.percentage.toStringAsFixed(0)}% dari total pengeluaran). Tinjau ulang item di pos ini.',
      );
    }

    if (potentialExtraMonthlySavings > 0) {
      tips.add(
        'Jika seluruh saran penghematan diterapkan, kamu bisa menambah tabungan ${fmt.format(potentialExtraMonthlySavings)} per bulan.',
      );
    }

    return tips;
  }

  Future<_GeminiInsightEnhancement?> _fetchGeminiInsights({
    required List<TransactionModel> transactions,
    required FinancialAnalysisReport baseline,
  }) async {
    final fmt = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    final recentSample = transactions.take(25).map((tx) {
      final typeStr = tx.isIncome ? 'MASUK' : 'KELUAR';
      final detail =
          (tx.note != null && tx.note!.isNotEmpty) ? tx.note : tx.subtitle;
      return '- [$typeStr] ${DateFormat('dd/MM HH:mm').format(tx.date)} | ${tx.category.label} | ${tx.title} ($detail) | ${fmt.format(tx.amount)}';
    }).join('\n');

    final prompt = '''
Kamu adalah AI Financial Analyst pribadi untuk aplikasi Go Finance berbahasa Indonesia.
Analisis ringkasan arus kas harian pengguna berikut dan berikan saran penyesuaian pengeluaran yang konkret, realistis, dan ramah.

Ringkasan ${baseline.analyzedDays} hari terakhir:
- Total Pemasukan: ${fmt.format(baseline.totalIncome)} (rata-rata ${fmt.format(baseline.dailyAvgIncome)}/hari)
- Total Pengeluaran: ${fmt.format(baseline.totalExpense)} (rata-rata ${fmt.format(baseline.dailyAvgExpense)}/hari)
- Rasio Tabungan Saat Ini: ${baseline.currentSavingRatePercent.toStringAsFixed(1)}%
- Estimasi Tambahan Tabungan jika Optimasi: ${fmt.format(baseline.potentialExtraMonthlySavings)}/bulan

Daftar Transaksi Terbaru:
$recentSample

Kembalikan HANYA JSON valid dengan format:
{
  "recommended_saving_percent": 25,
  "headline": "1-2 kalimat ringkasan evaluasi harian yang spesifik menyebut angka/kategori pengguna.",
  "recommendations": [
    "Saran 1 yang spesifik tentang item/kategori yang harus dikurangi",
    "Saran 2 tentang batas pengeluaran harian",
    "Saran 3 tentang strategi menabung"
  ]
}
''';

    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.25,
        'responseMimeType': 'application/json',
      },
    });

    for (final model in _geminiModels) {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${GeminiConfig.apiKey}',
      );
      try {
        final response = await http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: body,
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          final candidates = decoded['candidates'] as List<dynamic>?;
          if (candidates == null || candidates.isEmpty) continue;
          final parts =
              (candidates.first['content']?['parts'] as List<dynamic>?) ?? [];
          final rawText = parts.map((p) => p['text'] ?? '').join().trim();
          if (rawText.isEmpty) continue;

          final cleaned = rawText
              .replaceAll(RegExp(r'^```json\s*'), '')
              .replaceAll(RegExp(r'```$'), '')
              .trim();
          final jsonMap = jsonDecode(cleaned) as Map<String, dynamic>;

          final recPct =
              (jsonMap['recommended_saving_percent'] as num?)?.toDouble();
          final headline = jsonMap['headline'] as String?;
          final recs = (jsonMap['recommendations'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .where((e) => e.trim().isNotEmpty)
                  .toList() ??
              const <String>[];

          return _GeminiInsightEnhancement(
            recommendedSavingPercent: recPct?.clamp(10.0, 60.0),
            headline: headline,
            recommendations: recs,
          );
        }
      } catch (e) {
        debugPrint('[FinancialAiAnalyst] Model $model gagal: $e');
      }
    }
    return null;
  }
}

class _DayTotals {
  double income = 0;
  double expense = 0;
}

class _CategoryAccum {
  double total = 0;
  int count = 0;
}

class _GeminiInsightEnhancement {
  final double? recommendedSavingPercent;
  final String? headline;
  final List<String> recommendations;

  const _GeminiInsightEnhancement({
    required this.recommendedSavingPercent,
    required this.headline,
    required this.recommendations,
  });
}
