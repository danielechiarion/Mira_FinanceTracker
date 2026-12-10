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
      'mira_financial_model_import_',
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
      dbName: 'financial_model_import',
      password: '',
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE TimeDepositModel(
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL UNIQUE,
            provider INTEGER,
            providerType INTEGER NOT NULL,
            payoutFrequency INTEGER NOT NULL,
            description TEXT,
            duration TEXT NOT NULL,
            taxRate REAL NOT NULL,
            interestRate REAL NOT NULL,
            earlyWithdrawalInterestRate REAL NOT NULL,
            isCashable INTEGER NOT NULL
          )
        ''');
        await database.execute('''
          CREATE TABLE TimeDeposit(
            id INTEGER PRIMARY KEY,
            instrumentUsed TEXT,
            FOREIGN KEY (instrumentUsed) REFERENCES TimeDepositModel(name)
              ON DELETE RESTRICT
              ON UPDATE CASCADE
          )
        ''');
        await database.execute('''
          CREATE TABLE BondModel(
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL UNIQUE,
            provider INTEGER,
            providerType INTEGER NOT NULL,
            payoutFrequency INTEGER NOT NULL,
            description TEXT,
            duration TEXT NOT NULL,
            taxRate REAL NOT NULL,
            interestType INTEGER NOT NULL
          )
        ''');
        await database.execute('''
          CREATE TABLE Bond(
            id INTEGER PRIMARY KEY,
            name TEXT,
            provider INTEGER,
            providerType INTEGER,
            instrumentUsed TEXT,
            initialValue REAL,
            currentValue REAL,
            taxRate REAL,
            status INTEGER,
            purchasePrice REAL,
            interestType INTEGER,
            minimumDenomination REAL,
            startingDate TEXT,
            includeStart INTEGER,
            timeFrequency INTEGER,
            dayOfMonth INTEGER,
            monthOfYear INTEGER,
            lastDateActivity TEXT,
            endingDate TEXT,
            includeEnd INTEGER,
            bankAccount INTEGER,
            FOREIGN KEY (instrumentUsed) REFERENCES BondModel(name)
              ON DELETE RESTRICT
              ON UPDATE CASCADE
          )
        ''');
        await database.execute('''
          CREATE TABLE StepInterest(
            position INTEGER,
            bond INTEGER,
            interestRate REAL NOT NULL,
            duration TEXT NOT NULL,
            PRIMARY KEY (position, bond),
            FOREIGN KEY (bond) REFERENCES Bond(id) ON DELETE CASCADE
          )
        ''');
        await database.execute('''
          CREATE TABLE StepInterestModel(
            position INTEGER,
            bond INTEGER,
            interestRate REAL NOT NULL,
            duration TEXT NOT NULL,
            PRIMARY KEY (position, bond),
            FOREIGN KEY (bond) REFERENCES BondModel(id) ON DELETE CASCADE
          )
        ''');
        await database.insert('TimeDepositModel', {
          'id': 1,
          'name': 'Deposito 6 mesi',
          'providerType': 0,
          'payoutFrequency': 10,
          'duration': '0y 6m 0d',
          'taxRate': 26.0,
          'interestRate': 1.0,
          'earlyWithdrawalInterestRate': 0.0,
          'isCashable': 1,
        });
        await database.insert('TimeDeposit', {
          'id': 1,
          'instrumentUsed': 'Deposito 6 mesi',
        });
        await database.insert('BondModel', {
          'id': 2,
          'name': 'Buono 6 mesi',
          'providerType': 0,
          'payoutFrequency': 10,
          'duration': '0y 6m 0d',
          'taxRate': 26.0,
          'interestType': 0,
        });
        await database.insert('Bond', {
          'id': 2,
          'name': 'Investimento',
          'instrumentUsed': 'Buono 6 mesi',
        });
        await database.insert('StepInterest', {
          'position': 1,
          'bond': 2,
          'interestRate': 1.5,
          'duration': '0y 6m 0d',
        });
        await database.insert('StepInterestModel', {
          'position': 1,
          'bond': 2,
          'interestRate': 1.5,
          'duration': '0y 6m 0d',
        });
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
    'updates referenced financial instrument models without deleting them',
    () async {
      await userDatabase.importTimeDepositModels({
        'content': [
          {
            'id': 1,
            'name': 'Deposito 6 mesi',
            'provider': null,
            'providerType': 0,
            'payoutFrequency': 10,
            'description': 'Aggiornato',
            'duration': '0y 6m 0d',
            'taxRate': 26.0,
            'interestRate': 1.5,
            'earlyWithdrawalInterestRate': 0.0,
            'isCashable': 1,
          },
        ],
      });
      await userDatabase.importBondModels({
        'content': [
          {
            'id': 2,
            'name': 'Buono 6 mesi',
            'provider': null,
            'providerType': 0,
            'payoutFrequency': 10,
            'description': 'Aggiornato',
            'duration': '0y 6m 0d',
            'taxRate': 26.0,
            'interestType': 0,
          },
        ],
      });
      await userDatabase.importBonds({
        'content': [
          {
            'id': 2,
            'name': 'Investimento aggiornato',
            'provider': null,
            'providerType': 0,
            'instrumentUsed': 'Buono 6 mesi',
            'initialValue': 100.0,
            'currentValue': 100.0,
            'taxRate': 26.0,
            'status': 0,
            'purchasePrice': 100.0,
            'interestType': 0,
            'minimumDenomination': 10.0,
            'startingDate': '2026-01-01',
            'includeStart': 1,
            'timeFrequency': 0,
            'dayOfMonth': 1,
            'monthOfYear': null,
            'lastDateActivity': null,
            'endingDate': null,
            'includeEnd': 0,
            'bankAccount': 1,
          },
        ],
      });

      final timeDepositModels =
          await encryptedDatabase.query(
                sql: 'SELECT description FROM TimeDepositModel WHERE id = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;
      final timeDeposits =
          await encryptedDatabase.query(
                sql: 'SELECT instrumentUsed FROM TimeDeposit WHERE id = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;
      final bondModels =
          await encryptedDatabase.query(
                sql: 'SELECT description FROM BondModel WHERE id = ?',
                arguments: [2],
              )
              as List<Map<String, Object?>>;
      final bonds =
          await encryptedDatabase.query(
                sql: 'SELECT instrumentUsed FROM Bond WHERE id = ?',
                arguments: [2],
              )
              as List<Map<String, Object?>>;
      final stepInterests =
          await encryptedDatabase.query(
                sql: 'SELECT bond FROM StepInterestModel WHERE position = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;
      final bondStepInterests =
          await encryptedDatabase.query(
                sql: 'SELECT bond FROM StepInterest WHERE position = ?',
                arguments: [1],
              )
              as List<Map<String, Object?>>;
      final importedBonds =
          await encryptedDatabase.query(
                sql: 'SELECT name FROM Bond WHERE id = ?',
                arguments: [2],
              )
              as List<Map<String, Object?>>;

      expect(timeDepositModels.single['description'], 'Aggiornato');
      expect(timeDeposits.single['instrumentUsed'], 'Deposito 6 mesi');
      expect(bondModels.single['description'], 'Aggiornato');
      expect(bonds.single['instrumentUsed'], 'Buono 6 mesi');
      expect(stepInterests.single['bond'], 2);
      expect(bondStepInterests.single['bond'], 2);
      expect(importedBonds.single['name'], 'Investimento aggiornato');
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
