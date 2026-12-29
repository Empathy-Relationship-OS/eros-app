import 'package:eros_app/core/config/support_config.dart';

/// Links to Muse's support mailbox, whose address is [SupportConfig.supportEmail].
class SupportContact {
  SupportContact._();

  static String get email => SupportConfig.supportEmail;

  /// A `mailto:` link to [email] with [subject]. Nothing personal goes in it: the user adds what
  /// they want to say.
  static Uri mailto({String? subject}) => Uri(
        scheme: 'mailto',
        path: email,
        // `Uri.queryParameters` writes spaces as `+`, which mail apps show literally.
        query: subject == null ? null : 'subject=${Uri.encodeComponent(subject)}',
      );
}
