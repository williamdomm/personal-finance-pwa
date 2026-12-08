import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance/data/repositories/ledger_repository.dart';
import 'package:personal_finance/data/services/database/app_database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)));
  tearDown(() => db.close());

  test('new installs get the car icon for Transport', () async {
    final repo = LedgerRepository(db);
    await repo.load();
    expect(repo.ledger.category('c_transport')!.icon, '🚗');
  });

  test('the old motorbike default becomes a car once; a custom icon stays', () async {
    final repo = LedgerRepository(db);
    await repo.load();
    final c = repo.ledger.category('c_transport')!;
    await repo.saveCategory(c.copyWith(icon: '🛵'));
    await db.deleteMeta('transportCar');

    final again = LedgerRepository(db);
    await again.load();
    final migrated = again.ledger.category('c_transport')!;
    expect(migrated.icon, '🚗');
    expect(migrated.dirty, isTrue);

    await again.saveCategory(migrated.copyWith(icon: '🚲'));
    await db.deleteMeta('transportCar');
    final third = LedgerRepository(db);
    await third.load();
    expect(third.ledger.category('c_transport')!.icon, '🚲');
  });
}
