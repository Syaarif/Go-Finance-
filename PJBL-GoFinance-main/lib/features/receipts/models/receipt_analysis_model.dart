import 'package:go_finance/features/transactions/models/transaction_model.dart';

class ReceiptItem {
  final String name;
  final TransactionCategory category;
  final int qty;
  final double? price;

  const ReceiptItem({
    required this.name,
    required this.category,
    this.qty = 1,
    this.price,
  });
}

class ReceiptAnalysisModel {
  final String merchant;
  final double amount;
  final DateTime date;
  final TransactionCategory category;
  final TransactionType type;
  final String? summary;
  final List<ReceiptItem> items;

  const ReceiptAnalysisModel({
    required this.merchant,
    required this.amount,
    required this.date,
    required this.category,
    this.type = TransactionType.pengeluaran,
    this.summary,
    this.items = const [],
  });
}
