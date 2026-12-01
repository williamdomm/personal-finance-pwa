# vn_finance_parser

Pure Dart, offline parsers used by the app (ported from the v1 JavaScript parsers, same test cases):

- `parseBankMessage(text, received:)` – bank / e-wallet notification or SMS → `BankMessage` (type, amount, note, date, balance) or `null`.
- `parseQuickAdd(text, QuickContext)` – "hôm qua phở 45k tiền mặt, cafe 30k" → `QuickResult` (items + confidence).
- `guessBankCategory`, `merchantKey`, `fold` (diacritics removal keeping string length).

```bash
dart test
```
