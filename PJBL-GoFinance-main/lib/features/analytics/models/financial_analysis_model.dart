import 'package:go_finance/features/transactions/models/transaction_model.dart';

/// Ringkasan arus kas untuk satu hari tertentu.
class DailyCashflowPoint {
  final DateTime date;
  final double income;
  final double expense;

  const DailyCashflowPoint({
    required this.date,
    required this.income,
    required this.expense,
  });

  double get net => income - expense;
}

/// Ringkasan pengeluaran per kategori.
class CategorySpendSummary {
  final TransactionCategory category;
  final double totalAmount;
  final double percentage;
  final int count;

  const CategorySpendSummary({
    required this.category,
    required this.totalAmount,
    required this.percentage,
    required this.count,
  });
}

/// Item atau pola pengeluaran yang dinilai dapat dikurangi / dioptimalkan.
class UnnecessaryExpenseItem {
  final String id;
  final String title;
  final String detail;
  final TransactionCategory category;
  final double totalSpent;
  final int frequency;
  final int suggestedCutPercent;
  final double potentialMonthlySaving;
  final String reason;

  const UnnecessaryExpenseItem({
    required this.id,
    required this.title,
    required this.detail,
    required this.category,
    required this.totalSpent,
    required this.frequency,
    required this.suggestedCutPercent,
    required this.potentialMonthlySaving,
    required this.reason,
  });
}

/// Laporan lengkap hasil analisis pengeluaran & pemasukan harian.
class FinancialAnalysisReport {
  final DateTime generatedAt;
  final int analyzedDays;
  final double totalIncome;
  final double totalExpense;
  final double dailyAvgIncome;
  final double dailyAvgExpense;
  final double currentSavingRatePercent;
  final double recommendedSavingRatePercent;
  final double recommendedMonthlySavings;
  final double potentialExtraMonthlySavings;
  final double projectedTotalMonthlySavings;
  final double projectedYearlySavings;
  final int healthScore;
  final String healthLabel;
  final String aiHeadline;
  final List<String> aiRecommendations;
  final List<CategorySpendSummary> categoryBreakdowns;
  final List<UnnecessaryExpenseItem> unnecessaryExpenses;
  final List<DailyCashflowPoint> dailySeries;
  final bool isAiPowered;

  const FinancialAnalysisReport({
    required this.generatedAt,
    required this.analyzedDays,
    required this.totalIncome,
    required this.totalExpense,
    required this.dailyAvgIncome,
    required this.dailyAvgExpense,
    required this.currentSavingRatePercent,
    required this.recommendedSavingRatePercent,
    required this.recommendedMonthlySavings,
    required this.potentialExtraMonthlySavings,
    required this.projectedTotalMonthlySavings,
    required this.projectedYearlySavings,
    required this.healthScore,
    required this.healthLabel,
    required this.aiHeadline,
    required this.aiRecommendations,
    required this.categoryBreakdowns,
    required this.unnecessaryExpenses,
    required this.dailySeries,
    required this.isAiPowered,
  });

  double get netCashflow => totalIncome - totalExpense;
}
