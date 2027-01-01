import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// نتيجة فحص ملف النسخة الاحتياطية قبل أي استبدال لبيانات المستخدم.
class BackupValidationResult {
  const BackupValidationResult({
    required this.isValid,
    this.data = const <String, dynamic>{},
    this.keyCount = 0,
  });

  final bool isValid;
  final Map<String, dynamic> data;
  final int keyCount;
}

/// خدمة النسخ الاحتياطي المحلي (تصدير واستيراد JSON مع فحص صارم قبل الاستبدال).
class BackupService {
  const BackupService();

  static const String appTag = 'dawhat_alwilayah_backup';
  static const int schemaVersion = 1;
  static const int maxBackupBytes = 2 * 1024 * 1024;

  static const List<String> _allowedPrefixes = <String>[
    'theme_mode',
    'font_scale',
    'loc_',
    'prayer_adj_',
    'notif_',
    'hijri_',
    'tracker_',
    'khatmah_',
    'tasbeeh_',
    'reader_',
    'banner_',
    'onboarding_',
  ];

  static bool isAllowedKey(String key) {
    for (final prefix in _allowedPrefixes) {
      if (key == prefix || key.startsWith(prefix)) {
        return true;
      }
    }
    return false;
  }

  static const Set<String> _doubleKeys = <String>{
    'font_scale',
    'reader_font_scale',
    'loc_lat',
    'loc_lon',
    'loc_tz',
    'loc_accuracy',
  };

  static bool _isDoubleKey(String key) {
    return _doubleKeys.contains(key) || key.startsWith('reader_last_offset_');
  }

  Future<String> buildBackupJson() async {
    final prefs = await SharedPreferences.getInstance();
    final entries = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      if (!isAllowedKey(key)) {
        continue;
      }
      final val = prefs.get(key);
      if (val is double && !val.isFinite) {
        continue;
      }
      if (val is String ||
          val is int ||
          val is double ||
          val is bool ||
          val is List<String>) {
        entries[key] = val;
      }
    }
    final payload = <String, dynamic>{
      'app': appTag,
      'version': schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'data': entries,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// فحص نقي وصارم لملف JSON المستورد قبل عرض تأكيد الاستبدال.
  static BackupValidationResult validateJson(String raw) {
    if (raw.trim().isEmpty || utf8.encode(raw).length > maxBackupBytes) {
      return const BackupValidationResult(isValid: false);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const BackupValidationResult(isValid: false);
      }
      if (decoded['app'] != appTag) {
        return const BackupValidationResult(isValid: false);
      }
      final version = decoded['version'];
      if (version is! int || version < 1 || version > schemaVersion) {
        return const BackupValidationResult(isValid: false);
      }
      final rawData = decoded['data'];
      if (rawData is! Map<String, dynamic>) {
        return const BackupValidationResult(isValid: false);
      }
      final safeData = <String, dynamic>{};
      for (final entry in rawData.entries) {
        if (!isAllowedKey(entry.key)) {
          continue;
        }
        final v = entry.value;
        if (v is double) {
          if (!v.isFinite) {
            return const BackupValidationResult(isValid: false);
          }
          safeData[entry.key] = v;
        } else if (v is int) {
          safeData[entry.key] =
              _isDoubleKey(entry.key) ? v.toDouble() : v;
        } else if (v is String || v is bool) {
          safeData[entry.key] = v;
        } else if (v is List<dynamic> && v.every((e) => e is String)) {
          safeData[entry.key] = List<String>.from(v);
        } else {
          return const BackupValidationResult(isValid: false);
        }
      }
      return BackupValidationResult(
        isValid: true,
        data: safeData,
        keyCount: safeData.length,
      );
    } catch (_) {
      return const BackupValidationResult(isValid: false);
    }
  }

  Future<bool> applyValidatedData(Map<String, dynamic> data) async {
    SharedPreferences? prefs;
    final previous = <String, Object?>{};
    try {
      prefs = await SharedPreferences.getInstance();
      final existingKeys = prefs.getKeys().where(isAllowedKey).toList();
      for (final k in existingKeys) {
        previous[k] = prefs.get(k);
      }
      for (final k in existingKeys) {
        await prefs.remove(k);
      }
      for (final entry in data.entries) {
        await _writeValue(prefs, entry.key, entry.value);
      }
      return true;
    } catch (_) {
      if (prefs != null && previous.isNotEmpty) {
        try {
          for (final k in prefs.getKeys().where(isAllowedKey).toList()) {
            await prefs.remove(k);
          }
          for (final entry in previous.entries) {
            await _writeValue(prefs, entry.key, entry.value);
          }
        } catch (_) {
          // تعذّر التراجع عن النسخة السابقة.
        }
      }
      return false;
    }
  }

  static Future<void> _writeValue(
    SharedPreferences prefs,
    String key,
    Object? value,
  ) async {
    if (value is String) {
      await prefs.setString(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    } else if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is List<String>) {
      await prefs.setStringList(key, value);
    }
  }

  /// تصدير النسخة الاحتياطية كملف JSON عبر منتقي النظام.
  Future<bool> exportToFile({required String dialogTitle}) async {
    try {
      final jsonStr = await buildBackupJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: 'dawhat_alwilayah_backup_$stamp.json',
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
        bytes: bytes,
      );
      return savedPath != null && savedPath.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// اختيار ملف JSON وفحصه دون تغيير أي بيانات قبل تأكيد المستخدم.
  Future<BackupValidationResult?> pickAndValidateFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return null;
      }
      final file = result.files.first;
      if (file.size > maxBackupBytes) {
        return const BackupValidationResult(isValid: false);
      }
      String? raw;
      if (file.bytes != null) {
        if (file.bytes!.length > maxBackupBytes) {
          return const BackupValidationResult(isValid: false);
        }
        raw = utf8.decode(file.bytes!, allowMalformed: false);
      } else if (file.path != null && file.path!.isNotEmpty) {
        final ioFile = File(file.path!);
        if (await ioFile.length() > maxBackupBytes) {
          return const BackupValidationResult(isValid: false);
        }
        raw = await ioFile.readAsString(encoding: utf8);
      }
      if (raw == null) {
        return const BackupValidationResult(isValid: false);
      }
      return validateJson(raw);
    } catch (_) {
      return const BackupValidationResult(isValid: false);
    }
  }
}
