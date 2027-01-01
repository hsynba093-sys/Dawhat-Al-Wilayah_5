import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'quran_service.dart';

/// حوار مشترك لإنشاء مجلد مفضلة جديد في قسم القرآن.
Future<({String createdName, Map<String, Set<String>> folders})?>
    showQuranCreateFolderDialog({
  required BuildContext context,
  required QuranService service,
}) async {
  final l10n = context.l10n;
  String rawName = '';
  final created = await showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(l10n.quranFolderNew),
        content: TextField(
          autofocus: true,
          maxLength: QuranService.maxFolderNameLength,
          onChanged: (v) => rawName = v,
          onSubmitted: (v) {
            final trimmed = v.trim();
            if (trimmed.isNotEmpty) {
              Navigator.of(dialogContext).pop(trimmed);
            }
          },
          decoration: InputDecoration(hintText: l10n.quranFolderNameHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.tasbeehCancel),
          ),
          ElevatedButton(
            onPressed: () {
              final trimmed = rawName.trim();
              if (trimmed.isEmpty) {
                return;
              }
              Navigator.of(dialogContext).pop(trimmed);
            },
            child: Text(l10n.quranFolderCreate),
          ),
        ],
      );
    },
  );
  if (created == null || created.isEmpty || !context.mounted) {
    return null;
  }
  await service.createFavoriteFolder(created);
  final folders = await service.loadFavoriteFolders();
  if (!folders.containsKey(created)) {
    return null;
  }
  return (createdName: created, folders: folders);
}

/// حوار مشترك لإضافة سورة أو آية إلى مجلدات المفضلة (أو إنشاء مجلد جديد وإضافتها إليه).
Future<void> showQuranAssignFolderDialog({
  required BuildContext context,
  required QuranService service,
  required Map<String, Set<String>> initialFolders,
  required String itemKey,
  ValueChanged<Map<String, Set<String>>>? onFoldersChanged,
  ValueChanged<String>? onFolderCreated,
}) async {
  final l10n = context.l10n;
  var folders = Map<String, Set<String>>.from(initialFolders);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final folderNames = folders.keys.toList()..sort();
          return AlertDialog(
            title: Text(l10n.quranFolderAssign),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (folderNames.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        l10n.quranFolderEmpty,
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ),
                  for (final name in folderNames)
                    Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(name),
                        value: folders[name]?.contains(itemKey) ?? false,
                        onChanged: (_) async {
                          await service.toggleItemInFolder(name, itemKey);
                          final refreshed = await service.loadFavoriteFolders();
                          folders = refreshed;
                          onFoldersChanged?.call(refreshed);
                          if (!ctx.mounted) {
                            return;
                          }
                          setDialogState(() {});
                        },
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () async {
                        Navigator.of(dialogContext).pop();
                        if (!context.mounted) {
                          return;
                        }
                        final created = await showQuranCreateFolderDialog(
                          context: context,
                          service: service,
                        );
                        if (created == null || !context.mounted) {
                          return;
                        }
                        onFolderCreated?.call(created.createdName);
                        await service.toggleItemInFolder(
                          created.createdName,
                          itemKey,
                        );
                        final refreshed = await service.loadFavoriteFolders();
                        onFoldersChanged?.call(refreshed);
                      },
                      icon: const Icon(Icons.create_new_folder_outlined),
                      label: Text(l10n.quranFolderNew),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.tasbeehCancel),
              ),
            ],
          );
        },
      );
    },
  );
}
