import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisa_pulse/data/database_helper.dart';
import 'package:paisa_pulse/main.dart';
import 'package:paisa_pulse/models/merchant_rule.dart';
import 'package:paisa_pulse/models/raw_sms.dart';
import 'package:paisa_pulse/models/transaction.dart';
import 'package:paisa_pulse/models/user_account.dart';
import 'package:paisa_pulse/services/sms_bridge.dart';
import 'package:paisa_pulse/services/transaction_pipeline.dart';
import 'package:paisa_pulse/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDatabaseHelper extends DatabaseHelper {
  @override
  Future<Set<String>> getExistingFingerprints() async => {};

  @override
  Future<List<ExpenseTransaction>> getAllTransactions() async => const [];

  @override
  Future<List<UserAccount>> getUserAccounts() async => const [];

  @override
  Future<List<MerchantRule>> getMerchantRules() async => const [];

  @override
  Future<void> close() async {}
}

class _FakeSmsBridge extends SmsBridge {
  @override
  bool get supportsDirectSmsRead => false;

  @override
  Future<bool> hasSmsPermission() async => false;

  @override
  Future<RawSmsMessage?> getInitialDeepLinkSms() async => null;

  @override
  Stream<RawSmsMessage> liveSmsStream() => const Stream.empty();

  @override
  Stream<RawSmsMessage> deepLinkSmsStream() => const Stream.empty();
}

void main() {
  testWidgets('renders Paisa Pulse home screen smoke test', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController(
      db: _FakeDatabaseHelper(),
      smsBridge: _FakeSmsBridge(),
      pipeline: const TransactionPipeline(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(PaisaPulseApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Paisa Pulse'), findsOneWidget);
    expect(find.text('Load Demo SMS'), findsOneWidget);
    expect(find.text('Insights'), findsWidgets);
    expect(find.text('SMS Hub'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
