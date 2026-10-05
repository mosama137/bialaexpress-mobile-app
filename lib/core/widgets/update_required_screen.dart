import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_logo.dart';

class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key});

  Future<void> _openStore(BuildContext context) async {
    const packageId = 'com.express.biala';
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final webUrl = ios
        ? 'https://apps.apple.com/eg/app/id6808827771'
        : 'https://play.google.com/store/apps/details?id=$packageId';
    try {
      if (!ios && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          if (await launchUrl(Uri.parse('market://details?id=$packageId'), mode: LaunchMode.externalApplication)) {
            return;
          }
        } catch (_) {
          // Devices without Google Play can still open the web listing.
        }
      }
      if (await launchUrl(Uri.parse(webUrl), mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Keep the update gate visible if the store cannot be opened.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح المتجر. افتح متجر التطبيقات لتحديث التطبيق.')));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(),
                  const SizedBox(height: 24),
                  Text('يوجد تحديث جديد', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  const Text(
                    'نسخة جديدة لتجربة أفضل!\n'
                    'حدّث التطبيق الآن للاستمتاع بأحدث التحسينات ومتابعة استخدام خدماتنا.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: () => _openStore(context), child: const Text('تحديث الآن')),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
