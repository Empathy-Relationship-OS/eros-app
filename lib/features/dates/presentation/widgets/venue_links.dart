import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';

/// Opens a venue in the phone's maps app: Apple Maps on iPhone, Google Maps elsewhere.
///
/// Searches for the name with the address, so the map lands on the venue and not just the street.
Future<void> openVenueInMaps(
  BuildContext context, {
  required String? name,
  required String address,
}) {
  final query = '${name ?? ''} $address'.trim();
  final url = defaultTargetPlatform == TargetPlatform.iOS
      ? Uri.https('maps.apple.com', '/', {'q': query})
      : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
  return _open(context, url, failed: DatesCopy.bookingMapsFailed);
}

/// Opens a venue's menu or website in the phone's browser.
Future<void> openVenueLink(BuildContext context, String link) =>
    _open(context, Uri.tryParse(link), failed: DatesCopy.venueLinkFailed);

/// Opens [url] outside the app, or says [failed].
///
/// Never asks canLaunchUrl first. On Android 11+ it only counts apps the manifest lets us see, and
/// for https that is Chrome and Google Maps, which the payments library happens to name. With
/// neither installed it says no, even though another browser would open the link.
Future<void> _open(BuildContext context, Uri? url, {required String failed}) async {
  final messenger = ScaffoldMessenger.of(context);

  var opened = false;
  if (url != null) {
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
  }

  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}
