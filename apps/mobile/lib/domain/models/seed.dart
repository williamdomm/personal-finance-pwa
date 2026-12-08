import 'package:vn_finance_parser/vn_finance_parser.dart';

import 'records.dart';

/// Default categories and wallets. Fixed ids so several devices seeding at once never
/// create duplicates (NFR-020). Names are stored in English and shown localised.
const seedCategories = <(String id, EntryType type, String icon, String color, String name)>[
  ('c_food', EntryType.expense, '🍜', '#ef4444', 'Food & Drinks'),
  ('c_transport', EntryType.expense, '🚗', '#f97316', 'Transport'),
  ('c_housing', EntryType.expense, '🏠', '#a855f7', 'Housing'),
  ('c_bills', EntryType.expense, '💡', '#eab308', 'Bills'),
  ('c_shopping', EntryType.expense, '🛍️', '#ec4899', 'Shopping'),
  ('c_entertainment', EntryType.expense, '🎮', '#8b5cf6', 'Entertainment'),
  ('c_health', EntryType.expense, '💊', '#14b8a6', 'Health'),
  ('c_education', EntryType.expense, '📚', '#3b82f6', 'Education'),
  ('c_family', EntryType.expense, '👪', '#f43f5e', 'Family'),
  ('c_other_expense', EntryType.expense, '📦', '#64748b', 'Other expense'),
  ('c_salary', EntryType.income, '💼', '#16a34a', 'Salary'),
  ('c_bonus', EntryType.income, '🎁', '#22c55e', 'Bonus'),
  ('c_business', EntryType.income, '📈', '#0d9488', 'Business'),
  ('c_interest', EntryType.income, '🏦', '#0284c7', 'Interest'),
  ('c_other_income', EntryType.income, '💰', '#65a30d', 'Other income'),
];

const seedWallets = <(String id, String icon, String name)>[
  ('w_cash', '💵', 'Cash'),
  ('w_bank', '🏦', 'Bank'),
];

/// English names of the seed records, keyed by id.
final seedEnglishNames = {
  for (final c in seedCategories) c.$1: c.$5,
  for (final w in seedWallets) w.$1: w.$3,
};

/// Records created on first launch (dirty so they reach the Sheet; `updatedAt: 1` so any
/// edit on any device wins over them).
List<Category> seedCategoryRecords() => [
      for (final (id, type, icon, color, name) in seedCategories)
        Category(id: id, name: name, type: type, icon: icon, color: color, updatedAt: 1, dirty: true),
    ];

List<Wallet> seedWalletRecords() => [
      for (final (id, icon, name) in seedWallets) Wallet(id: id, name: name, icon: icon, updatedAt: 1, dirty: true),
    ];

/// The wallet used when nothing else is chosen.
const defaultWalletId = 'w_bank';
