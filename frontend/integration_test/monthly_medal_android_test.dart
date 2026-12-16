import 'package:integration_test/integration_test.dart';
import '../test/monthly_walk_medal_test.dart' as medals;
import '../test/walk_screen_test.dart' as walk;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  medals.main();
  walk.main();
}
