import 'package:bg_remover/services/pro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('restore with no store reports an error instead of throwing', () async {
    final pro = ProService();
    pro.error.value = null;
    await pro.restore(); // no store plugin in tests = "offline"
    expect(pro.error.value, "The store isn't available right now. Try again later.");
  });
}
