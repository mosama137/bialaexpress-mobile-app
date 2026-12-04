import 'package:flutter/material.dart';

class WhatsNewItem {
  const WhatsNewItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

class WhatsNewRelease {
  const WhatsNewRelease({
    required this.id,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.items,
  });

  /// Bump this identifier whenever you ship a new customer-facing release so
  /// returning customers see the updated changelog once.
  final String id;
  final String badge;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final List<WhatsNewItem> items;
}

const kCurrentWhatsNewRelease = WhatsNewRelease(
  id: '2026-12-v1',
  badge: 'تحديث جديد',
  title: 'الجديد في ع السريع! ✨',
  subtitle: 'جهّزنالك تحسينات جديدة عشان طلباتك تكون أسرع وأسهل',
  ctaLabel: 'رائع، ابدأ التصفح',
  items: [
    WhatsNewItem(
      icon: Icons.local_fire_department_rounded,
      title: 'صفحة عروض عشانك',
      description:
          'تصفح كل العروض الحصرية في مكان واحد مع البحث، الفلترة بالأقسام، والترتيب حسب الأقل أو الأعلى سعرًا وأعلى خصم.',
    ),
    WhatsNewItem(
      icon: Icons.location_on_outlined,
      title: 'اختيار منطقة الخدمة',
      description:
          'حدّد منطقتك بسهولة لمعرفة الأسعار الخاصة بها، أو اقترح علينا منطقتك القادمة.',
    ),
    WhatsNewItem(
      icon: Icons.medical_services_outlined,
      title: 'إرفاق صورة الروشتة',
      description:
          'في قسم الصيدليات تقدر تصوّر الروشتة أو تختارها من المعرض مع إمكانية تكبيرها بوضوح.',
    ),
    WhatsNewItem(
      icon: Icons.bolt_rounded,
      title: 'أداء أسرع وتجربة أنعم',
      description:
          'فتح أسرع للشاشات، تحسين دقة تحديد الموقع داخل الأماكن المغلقة، وتحديث فوري لشارة الإشعارات.',
    ),
  ],
);
