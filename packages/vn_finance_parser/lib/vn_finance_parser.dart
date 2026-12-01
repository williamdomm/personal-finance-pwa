/// Offline parsers for Vietnamese bank / e-wallet messages and quick-add notes.
library;

export 'src/bank_parser.dart' show parseBankMessage, guessBankCategory, merchantKey, toNumber;
export 'src/models.dart';
export 'src/quick_parser.dart' show parseQuickAdd, amountOf;
export 'src/text.dart' show fold, nfc, isoDate;
