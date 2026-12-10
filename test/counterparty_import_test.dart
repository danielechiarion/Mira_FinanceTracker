import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mira_finance_tracker/backend/service/database/EncryptedDatabase.dart';
import 'package:mira_finance_tracker/backend/service/database/UserDatabaseWrapper.dart';
import 'package:mira_finance_tracker/classes/account/User.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as sqldesktop;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temporaryDirectory;
  late EncryptedDatabase encryptedDatabase;
  late _ImportTestDatabaseWrapper userDatabase;

  setUpAll(sqldesktop.sqfliteFfiInit);

  setUp(() async {
    temporaryDirectory = Directory.systemTemp.createTempSync(
      'mira_counterparty_import_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return temporaryDirectory.path;
          }
          return null;
        });

    encryptedDatabase = EncryptedDatabase();
    await encryptedDatabase.openAppDatabase(
      dbName: 'counterparty_import',
      password: '',
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE CounterParty(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            IBAN TEXT
          )
        ''');
        await database.execute('''
          CREATE TABLE Income(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            counterParty INTEGER,
            FOREIGN KEY (counterParty) REFERENCES CounterParty(id)
              ON DELETE RESTRICT
          )
        ''');
        await database.insert('CounterParty', {
          'id': 1,
          'name': 'Aruba S.P.A.',
          'IBAN': 'IT55C0538771335000042125809',
        });
        await database.insert('Income', {'id': 1, 'counterParty': 1});
      },
    );
    userDatabase = _ImportTestDatabaseWrapper(encryptedDatabase);
  });

  tearDown(() async {
    await encryptedDatabase.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (temporaryDirectory.existsSync()) {
      temporaryDirectory.deleteSync(recursive: true);
    }
  });

  test(
    'updates referenced counterparties without violating foreign keys',
    () async {
      await userDatabase.importCounterparties({
        'content': [
          {
            'id': 1,
            'name': 'Aruba S.P.A.',
            'IBAN': 'IT55C0538771335000042125809',
          },
        ],
      });

      final counterparties =
          await encryptedDatabase.query(
                sql: 'SELECT id, name, IBAN FROM CounterParty WHERE id = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;
      final incomes =
          await encryptedDatabase.query(
                sql: 'SELECT counterParty FROM Income WHERE id = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;

      expect(counterparties.single['name'], 'Aruba S.P.A.');
      expect(counterparties.single['IBAN'], 'IT55C0538771335000042125809');
      expect(incomes.single['counterParty'], 1);
    },
  );
}

class _ImportTestDatabaseWrapper extends UserDatabaseWrapper {
  _ImportTestDatabaseWrapper(this._testDatabase)
    : super(User('import-test', '', 'Test'));

  final EncryptedDatabase _testDatabase;

  @override
  EncryptedDatabase get appDatabase => _testDatabase;
}
