import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisa_pulse/data/database_helper.dart';
import 'package:paisa_pulse/main.dart';
import 'package:paisa_pulse/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('renders Paisa Pulse home screen smoke test', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: DatabaseHelper.createSchema,
      ),
    );
    final controller = AppController(db: DatabaseHelper(database: db));
    addTearDown(controller.dispose);

    await tester.pumpWidget(PaisaPulseApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Paisa Pulse'), findsOneWidget);
    expect(find.text('Load Demo SMS'), findsOneWidget);
    expect(find.text('Insights'), findsWidgets);
    expect(find.text('SMS Hub'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await controller.db.close();
  });
}
