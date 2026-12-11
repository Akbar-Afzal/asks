import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;

/// Expense categories from paper Requirement 14 (stored value -> label).
const expenseCategories = {
  'rent': 'Rent',
  'electricity': 'Electricity',
  'transport': 'Transport',
  'wages': 'Employee wages',
  'maintenance': 'Maintenance',
  'other': 'Other',
};

String expenseCategoryLabel(String category) =>
    expenseCategories[category] ?? category;

/// One row of table EXPENSE. Amount in paisa.
class Expense {
  final String id;
  final String category;
  final int amountPaisa;
  final String? note;
  final DateTime time;

  const Expense({
    required this.id,
    required this.category,
    required this.amountPaisa,
    required this.note,
    required this.time,
  });

  factory Expense.fromMap(Map<String, Object?> map) {
    final note = map['note'] as String?;
    return Expense(
      id: map['expense_id'] as String,
      category: map['category'] as String,
      amountPaisa: (map['amount'] as num).toInt(),
      note: (note == null || note.trim().isEmpty) ? null : note.trim(),
      time: parseDbTimestamp(map['timestamp'] as String),
    );
  }

  String get categoryLabel => expenseCategoryLabel(category);
}

/// This month's expenses with today's and the month's totals.
class ExpenseSummary {
  final int todayPaisa;
  final int monthPaisa;
  final List<Expense> monthExpenses;

  const ExpenseSummary({
    required this.todayPaisa,
    required this.monthPaisa,
    required this.monthExpenses,
  });
}
