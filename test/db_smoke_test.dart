import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ffi database opens quickly', () async {
    sqfliteFfiInit();
    final sw = Stopwatch()..start();
    final db = await databaseFactoryFfi
        .openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, v) => db.execute('CREATE TABLE t (a INTEGER)'),
      ),
    )
        .timeout(const Duration(seconds: 10));
    sw.stop();
    expect(db.isOpen, isTrue);
    // ignore: avoid_print
    print('opened in ${sw.elapsedMilliseconds}ms');
    await db.close();
  }, timeout: const Timeout(Duration(seconds: 30)));
}
