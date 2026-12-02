import 'package:flutter/widgets.dart';

import '../../../domain/models/records.dart';
import '../../../domain/models/seed.dart';
import '../../../utils/format.dart';
import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);
  Fmt get fmt => Fmt(Localizations.localeOf(this).languageCode);
}

extension SeedNames on AppLocalizations {
  /// Localised name of a seed record (by id), or null for user-created ids.
  String? seedName(String id) => switch (id) {
        'c_food' => seedCFood,
        'c_transport' => seedCTransport,
        'c_housing' => seedCHousing,
        'c_bills' => seedCBills,
        'c_shopping' => seedCShopping,
        'c_entertainment' => seedCEntertainment,
        'c_health' => seedCHealth,
        'c_education' => seedCEducation,
        'c_family' => seedCFamily,
        'c_other_expense' => seedCOtherExpense,
        'c_salary' => seedCSalary,
        'c_bonus' => seedCBonus,
        'c_business' => seedCBusiness,
        'c_interest' => seedCInterest,
        'c_other_income' => seedCOtherIncome,
        'w_cash' => seedWCash,
        'w_bank' => seedWBank,
        _ => null,
      };

  /// Seed records keep their English name in the data; while unchanged, show it localised.
  String nameOf(String id, String storedName) =>
      seedEnglishNames[id] == storedName ? (seedName(id) ?? storedName) : storedName;

  String walletName(Wallet? w) => w == null ? unknown : nameOf(w.id, w.name);
  String categoryName(Category? c) => c == null ? unknown : nameOf(c.id, c.name);
}
