import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/app_snackbar.dart';

/// Allows only HTTPS URLs with a non-empty host to be opened in-app.
bool isAllowedInAppUri(Uri? uri) =>
    uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;

/// Opens [url] inside the platform's native in-app browser sheet
/// (`SFSafariViewController` on iOS, Chrome Custom Tabs on Android), falling
/// back to an external browser if the in-app view is unavailable.
Future<void> openInAppUrl(
  BuildContext context,
  String url, {
  String errorMessage = 'تعذر فتح الصفحة، حاول مرة أخرى',
}) async {
  final uri = Uri.tryParse(url);
  if (!isAllowedInAppUri(uri)) {
    if (context.mounted) AppSnackbar.error(context, errorMessage);
    return;
  }
  final validUri = uri!;
  var opened = false;
  try {
    opened = await launchUrl(validUri, mode: LaunchMode.inAppBrowserView);
  } catch (_) {
    opened = false;
  }
  if (!opened) {
    try {
      opened = await launchUrl(validUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
  }
  if (!opened && context.mounted) {
    AppSnackbar.error(context, errorMessage);
  }
}
