import 'package:flutter/material.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/notification_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_content.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late List<AppNotification> _notifications;

  String _formatDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'م' : 'ص';
    return '${dt.year}/${two(dt.month)}/${two(dt.day)}  ${two(hour12)}:${two(dt.minute)} $period';
  }

  @override
  void initState() {
    super.initState();
    final store = getIt<NotificationStore>();
    _notifications = store.readAll();
    store.markAllRead();
  }

  Future<void> _deleteNotification(AppNotification notification) async {
    final store = getIt<NotificationStore>();
    final index = await store.remove(notification);
    setState(() => _notifications.remove(notification));
    if (!mounted || index == -1) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primaryDark,
          content: const Text(
            'تم حذف الإشعار',
            style: TextStyle(fontFamily: 'Cairo', color: AppColors.white),
          ),
          action: SnackBarAction(
            label: 'تراجع',
            textColor: AppColors.white,
            onPressed: () async {
              await store.insertAt(index, notification);
              if (!mounted) return;
              setState(() => _notifications.insert(index, notification));
            },
          ),
        ),
      );
  }

  Future<void> _clearAll() async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'مسح كل الإشعارات',
      message: 'هل أنت متأكد من مسح كل الإشعارات؟ لا يمكن التراجع عن هذا.',
      secondaryLabel: 'تراجع',
      primaryLabel: 'مسح الكل',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await getIt<NotificationStore>().clearAll();
    setState(() => _notifications = []);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          backgroundColor: AppColors.white,
          elevation: 0,
          title: const Text(
            'الإشعارات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          actions: [
            if (_notifications.isNotEmpty)
              TextButton(
                onPressed: _clearAll,
                child: const Text(
                  'مسح الكل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                ),
              ),
          ],
        ),
        body: AppContent(
          child: _notifications.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          size: 64,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'لا توجد إشعارات بعد',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  itemCount: _notifications.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final n = _notifications[index];
                    return Dismissible(
                      key: ValueKey(n.receivedAt.toIso8601String()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.white,
                        ),
                      ),
                      onDismissed: (_) => _deleteNotification(n),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (n.body.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    n.body,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              _formatDateTime(n.receivedAt),
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
