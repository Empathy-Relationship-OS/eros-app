import 'package:eros_app/core/config/support_config.dart';
import 'package:eros_app/core/constants/support_contact.dart';
import 'package:eros_app/core/network/api_config.dart';
import 'package:eros_app/features/verification/presentation/verification_links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each environment has its own server, and beta shares the dev one', () {
    expect(ApiConfig.baseUrlFor(Environment.local), 'http://localhost:8940');
    expect(ApiConfig.baseUrlFor(Environment.develop), 'https://api.dev.meetmymuse.com');
    expect(ApiConfig.baseUrlFor(Environment.beta), 'https://api.dev.meetmymuse.com');
    expect(ApiConfig.baseUrlFor(Environment.production), 'https://api.meetmymuse.com');
  });

  test('a build uses the server of the environment it was built for', () {
    const env = String.fromEnvironment('ENV', defaultValue: 'local');
    expect(ApiConfig.baseUrl, ApiConfig.baseUrlFor(Environment.values.byName(env)));
  });

  // muse.app belongs to someone else, so nothing may be sent there.
  test('verification writes to the support mailbox and opens the notice every other screen does',
      () {
    expect(SupportContact.mailto(subject: 'Age check').path, SupportConfig.supportEmail);
    expect(SupportConfig.placeholderEmail, 'support@meetmymuse.com');
    expect(VerificationLinks.privacyPolicy, Uri.parse('https://meetmymuse.com/privacy'));
  });
}
