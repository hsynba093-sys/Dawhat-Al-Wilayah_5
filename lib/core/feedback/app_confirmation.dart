import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// نظام التأكيد الموحد في التطبيق:
/// 1) حوار "نعم / لا" قبل الإجراءات الخطرة فقط.
/// 2) رسالة "تراجع" للإجراءات البسيطة القابلة للرجوع.
/// 3) التنقل والقراءة بدون أي تأكيد.
abstract final class AppConfirmation {
  /// يعرض حوار تأكيد واضح (نعم / لا) قبل تنفيذ إجراء خطر مثل إعادة ضبط الإعدادات.
  static Future<bool> confirmDangerousAction(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
  }) async {
    final palette = context.palette;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(color: palette.border),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: palette.danger),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(dialogContext).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: Theme.of(dialogContext).textTheme.bodyMedium,
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancelLabel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  /// يعرض رسالة سفلية بسيطة مع زر "تراجع" بعد تنفيذ إجراء بسيط.
  static void showUndoBanner(
    BuildContext context, {
    required String message,
    required String undoLabel,
    required VoidCallback onUndo,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: AppDurations.snackBar,
        content: Text(message),
        action: SnackBarAction(
          label: undoLabel,
          onPressed: onUndo,
        ),
      ),
    );
  }
}
