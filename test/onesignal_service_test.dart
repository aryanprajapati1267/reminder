import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/onesignal_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
  });

  group('OneSignalService Unit Tests', () {
    test('App ID matches the required project OneSignal configuration', () {
      expect(OneSignalService.appId, '8eaf2597-8ab0-4cc4-9a2b-ac8040d1a021');
    });

    test('isServerAssignedId accurately identifies real vs placeholder or invalid IDs', () {
      // Invalid IDs
      expect(OneSignalService.isServerAssignedId(null), isFalse);
      expect(OneSignalService.isServerAssignedId(''), isFalse);
      expect(OneSignalService.isServerAssignedId('   '), isFalse);
      expect(OneSignalService.isServerAssignedId('local-'), isFalse);
      expect(OneSignalService.isServerAssignedId('local-test-guid-1234'), isFalse);

      // Real server-assigned subscription IDs
      expect(OneSignalService.isServerAssignedId('b4657158-bda4-43cb-b09e-7fa25e6561f0'), isTrue);
      expect(OneSignalService.isServerAssignedId('12345678-abcd-ef01-2345-6789abcdef01'), isTrue);
      expect(OneSignalService.isServerAssignedId('onesignal_sub_id_real_server'), isTrue);
    });

    test('Verification dialog shown flag persists properly in PrefService', () async {
      expect(PrefService.isOneSignalVerificationShown(), isFalse);

      await PrefService.setOneSignalVerificationShown(true);
      expect(PrefService.isOneSignalVerificationShown(), isTrue);

      await PrefService.setOneSignalVerificationShown(false);
      expect(PrefService.isOneSignalVerificationShown(), isFalse);
    });

    test('Safe no-op behavior when uninitialized in test environment', () async {
      expect(() async => await OneSignalService.login('test_user'), returnsNormally);
      expect(() async => await OneSignalService.logout(), returnsNormally);
    });
  });
}
