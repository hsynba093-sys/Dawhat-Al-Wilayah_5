import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'global_location_service.dart';
import 'location_controller.dart';
import 'location_picker_sheet.dart';

/// أدوات واجهة موحدة لطلب إذن GPS وعرض رسائل الأخطاء وفتح نافذة اختيار الموقع
/// بدون تكرار بين شاشات أوقات الصلاة والقبلة والضريح.
abstract final class GpsUiHelper {
  /// حوار شرح واضح قبل طلب إذن الموقع من النظام.
  static Future<bool> showPermissionRationale(BuildContext context) async {
    final l10n = context.l10n;
    final palette = context.palette;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(color: palette.border),
          ),
          title: Row(
            children: [
              Icon(Icons.location_on_rounded, color: palette.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.gpsRationaleTitle,
                  style: Theme.of(dialogContext).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          content: Text(
            l10n.gpsRationaleMessage,
            style: Theme.of(dialogContext).textTheme.bodyMedium,
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.gpsRationaleLater),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.gpsRationaleContinue),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  /// ينفذ طلب GPS مع شرح الإذن ويعرض الرسالة المناسبة عند الفشل أو ضعف الإشارة.
  static Future<GpsResult> requestGpsWithFeedback(
    BuildContext context,
    LocationController controller, {
    bool isInitial = false,
  }) async {
    final l10n = context.l10n;
    Future<bool> rationale() async {
      if (!context.mounted) {
        return false;
      }
      return showPermissionRationale(context);
    }

    final result = isInitial
        ? await controller.tryInitialGpsIfNeeded(
            gpsLabel: l10n.prayerLocationCurrent,
            onBeforeRequestPermission: rationale,
          )
        : await controller.updateFromGps(
            gpsLabel: l10n.prayerLocationCurrent,
            onBeforeRequestPermission: rationale,
          );

    if (result == null || !context.mounted) {
      return result ?? const GpsResult(status: GpsStatus.cancelled);
    }

    if (result.status == GpsStatus.success) {
      if (result.isWeakSignal) {
        showSimpleMessage(context, l10n.gpsWeakSignalWarning);
      }
      return result;
    }

    showGpsError(context, controller.service, result.status);
    return result;
  }

  static void showGpsError(
    BuildContext context,
    GlobalLocationService service,
    GpsStatus status,
  ) {
    final l10n = context.l10n;
    final message = GlobalLocationService.errorMessage(l10n, status);
    if (message == null || !context.mounted) {
      return;
    }

    SnackBarAction? action;
    if (status == GpsStatus.serviceDisabled) {
      action = SnackBarAction(
        label: l10n.locationOpenSettings,
        onPressed: service.openLocationSettings,
      );
    } else if (status == GpsStatus.permissionDeniedForever) {
      action = SnackBarAction(
        label: l10n.locationOpenSettings,
        onPressed: service.openAppSettings,
      );
    }

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: AppDurations.snackBar,
        content: Text(message),
        action: action,
      ),
    );
  }

  static void showSimpleMessage(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(message),
        ),
      );
  }

  /// يفتح نافذة اختيار الموقع الموحدة (المحفوظة / مدن العالم / إحداثيات يدوية).
  static Future<void> openPicker(
    BuildContext context,
    LocationController controller, {
    int initialTab = 1,
  }) async {
    final palette = context.palette;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
      ),
      builder: (_) => LocationPickerSheet(
        controller: controller,
        initialTab: initialTab,
      ),
    );
  }
}

/// بطاقة موحدة تُعرض في أوقات الصلاة والقبلة والضريح عند عدم تحديد موقع بعد.
class LocationRequiredCard extends StatelessWidget {
  const LocationRequiredCard({
    super.key,
    required this.isLoadingGps,
    required this.onGpsPressed,
    required this.onChooseCity,
  });

  final bool isLoadingGps;
  final VoidCallback onGpsPressed;
  final VoidCallback onChooseCity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Icon(Icons.location_searching_rounded,
              size: 48, color: palette.primary),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.locationRequiredTitle,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.locationRequiredMessage,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isLoadingGps ? null : onGpsPressed,
                  icon: isLoadingGps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    isLoadingGps ? l10n.prayerGpsLoading : l10n.prayerUseGps,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onChooseCity,
                  icon: const Icon(Icons.location_city_rounded, size: 18),
                  label: Text(
                    l10n.prayerChooseCity,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
