import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';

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
                  const Icon(Icons.system_update_rounded, size: 64, color: AppColors.primary),
                  const SizedBox(height: 24),
                  Text('يوجد تحديث جديد', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  const Text('يرجى تحديث التطبيق إلى آخر إصدار للمتابعة.', textAlign: TextAlign.center),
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
