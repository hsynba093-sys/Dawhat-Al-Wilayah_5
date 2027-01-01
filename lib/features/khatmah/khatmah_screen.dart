import 'package:flutter/material.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/section_item.dart';
import '../quran/quran_service.dart';
import '../reader/reader_list_screen.dart';
import 'khatmah_service.dart';

/// شاشة تتبع تقدم الختمة (تدعم أكثر من ختمة بنفس الوقت باسم وتقدم مستقلين)
/// مع زر مباشر لفتح قسم التعقيبات عبر القارئ الموحد.
class KhatmahScreen extends StatefulWidget {
  const KhatmahScreen({
    super.key,
    this.service,
  });

  final KhatmahService? service;

  @override
  State<KhatmahScreen> createState() => _KhatmahScreenState();
}

class _KhatmahScreenState extends State<KhatmahScreen> {
  late final KhatmahService _service;
  List<KhatmahEntry> _entries = const <KhatmahEntry>[
    KhatmahEntry(
      id: KhatmahService.defaultId,
      name: KhatmahService.defaultName,
      state: KhatmahState.defaults,
    ),
  ];
  String _activeId = KhatmahService.defaultId;
  bool _isLoading = true;

  KhatmahEntry get _activeEntry {
    for (final e in _entries) {
      if (e.id == _activeId) {
        return e;
      }
    }
    return _entries.first;
  }

  KhatmahState get _state => _activeEntry.state;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const KhatmahService();
    _load();
  }

  Future<void> _load() async {
    final loaded = await _service.loadAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = loaded.entries;
      _activeId = loaded.activeId;
      _isLoading = false;
    });
  }

  Future<void> _selectKhatmah(String id) async {
    if (id == _activeId) {
      return;
    }
    final next = await _service.selectActive(id);
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = next.entries;
      _activeId = next.activeId;
    });
  }

  Future<void> _togglePart(int part) async {
    final current = _activeEntry;
    final updated = Set<int>.from(current.state.completedParts);
    if (!updated.remove(part)) {
      updated.add(part);
    }
    final nextState = KhatmahState(
      completedParts: updated,
      targetDays: current.state.targetDays,
    );
    final optimistic = _entries
        .map((e) => e.id == current.id ? e.copyWith(state: nextState) : e)
        .toList(growable: false);
    setState(() => _entries = optimistic);
    await _service.save(nextState);
  }

  Future<void> _showKhatmahEditorDialog({KhatmahEntry? editing}) async {
    final result = await showDialog<({String name, int targetDays})>(
      context: context,
      builder: (_) => _KhatmahEditorDialog(editing: editing),
    );
    if (result == null || !mounted) {
      return;
    }
    final next = editing == null
        ? await _service.createKhatmah(
            result.name,
            targetDays: result.targetDays,
          )
        : await _service.updateKhatmah(
            editing.id,
            name: result.name,
            targetDays: result.targetDays,
          );
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = next.entries;
      _activeId = next.activeId;
    });
  }

  Future<void> _deleteActiveKhatmah() async {
    if (_entries.length <= 1) {
      return;
    }
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.khatmahDeleteTitle,
      message: l10n.khatmahDeleteMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final next = await _service.deleteKhatmah(_activeEntry.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = next.entries;
      _activeId = next.activeId;
    });
  }

  Future<void> _resetKhatmah() async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.khatmahResetTitle,
      message: l10n.khatmahResetMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final current = _activeEntry;
    final nextState = KhatmahState(
      completedParts: const <int>{},
      targetDays: current.state.targetDays,
    );
    final optimistic = _entries
        .map((e) => e.id == current.id ? e.copyWith(state: nextState) : e)
        .toList(growable: false);
    setState(() => _entries = optimistic);
    await _service.save(nextState);
  }

  void _openTaqeebat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ReaderListScreen(
          section: SectionItem(
            id: AppSectionId.taqeebat,
            icon: Icons.format_list_bulleted_rounded,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final active = _activeEntry;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.khatmahTitle),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      // رابط مباشر للتعقيبات عبر القارئ الموحد
                      OutlinedButton.icon(
                        onPressed: _openTaqeebat,
                        icon: const Icon(Icons.menu_book_rounded),
                        label: Text(l10n.sectionTaqeebat),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // شريط الختمات المتعددة (كل ختمة باسم وتقدم مستقلين)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in _entries) ...[
                              ChoiceChip(
                                label: Text(
                                  '${entry.name} (${entry.state.percent}%)',
                                ),
                                selected: entry.id == active.id,
                                onSelected: (_) => _selectKhatmah(entry.id),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            ActionChip(
                              avatar: const Icon(Icons.add_rounded, size: 18),
                              label: Text(l10n.khatmahNew),
                              onPressed: _entries.length <
                                      KhatmahService.maxKhatmahCount
                                  ? () => _showKhatmahEditorDialog()
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // بطاقة نسبة الإنجاز للختمة النشطة
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        active.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        '${l10n.khatmahProgressTitle} • '
                                        '${l10n.khatmahTargetDaysLabel}: '
                                        '${_state.targetDays}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: palette.textSecondary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: l10n.khatmahRename,
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  onPressed: () => _showKhatmahEditorDialog(
                                    editing: active,
                                  ),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                if (_entries.length > 1)
                                  IconButton(
                                    tooltip: l10n.khatmahDelete,
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    onPressed: _deleteActiveKhatmah,
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: palette.danger,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(
                                '${_state.completedCount}/${KhatmahState.totalParts} (${_state.percent}%)',
                                textDirection: TextDirection.ltr,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            LinearProgressIndicator(
                              value: _state.progress,
                              minHeight: 10,
                              borderRadius: BorderRadius.circular(5),
                              backgroundColor: palette.surfaceMuted,
                              color: palette.primary,
                            ),
                            if (_state.isCompleted) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.khatmahCompletedMessage,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: palette.primary),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // شبكة الأجزاء (1..30) بدون Scrollable متداخل لضمان عمل التمرير التلقائي بسلاسة
                      Column(
                        children: [
                          for (int row = 0; row < 6; row++) ...[
                            if (row > 0) const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: [
                                for (int col = 0; col < 5; col++) ...[
                                  if (col > 0)
                                    const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: AspectRatio(
                                      aspectRatio: 1.25,
                                      child: Builder(
                                        builder: (context) {
                                          final part = row * 5 + col + 1;
                                          final done = _state.completedParts
                                              .contains(part);
                                          return Semantics(
                                            button: true,
                                            toggled: done,
                                            label:
                                                '${l10n.quranJuzLabel} $part',
                                            child: Material(
                                              color: done
                                                  ? palette.primary
                                                  : palette.surface,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AppRadii.sm,
                                              ),
                                              child: InkWell(
                                                key: ValueKey<String>(
                                                  'khatmah_part_$part',
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  AppRadii.sm,
                                                ),
                                                onTap: () => _togglePart(part),
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      AppRadii.sm,
                                                    ),
                                                    border: Border.all(
                                                      color: done
                                                          ? palette.primary
                                                          : palette.border,
                                                    ),
                                                  ),
                                                  child: Center(
                                                    child: Text(
                                                      '$part',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                            color: done
                                                                ? Colors.white
                                                                : palette
                                                                    .textPrimary,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                      if (_state.completedCount > 0) ...[
                        const SizedBox(height: AppSpacing.lg),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.danger,
                            side: BorderSide(color: palette.danger),
                          ),
                          onPressed: _resetKhatmah,
                          icon: const Icon(Icons.restore_rounded),
                          label: Text(l10n.khatmahResetButton),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _KhatmahEditorDialog extends StatefulWidget {
  const _KhatmahEditorDialog({this.editing});

  final KhatmahEntry? editing;

  @override
  State<_KhatmahEditorDialog> createState() => _KhatmahEditorDialogState();
}

class _KhatmahEditorDialogState extends State<_KhatmahEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _daysController;
  String? _nameError;
  String? _daysError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.editing?.name ?? '');
    _daysController = TextEditingController(
      text: '${widget.editing?.state.targetDays ?? 30}',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _daysController.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final name = _nameController.text.trim();
    final parsedDays = QuranService.parseArabicOrAsciiInt(_daysController.text);
    if (name.isEmpty) {
      setState(() => _nameError = l10n.khatmahNameHint);
      return;
    }
    if (parsedDays == null || parsedDays < 1 || parsedDays > 365) {
      setState(() => _daysError = l10n.khatmahTargetDaysLabel);
      return;
    }
    Navigator.of(context).pop((name: name, targetDays: parsedDays));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isNew = widget.editing == null;
    return AlertDialog(
      title: Text(isNew ? l10n.khatmahNew : l10n.khatmahRename),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey<String>('khatmah_name_field'),
              controller: _nameController,
              autofocus: true,
              maxLength: KhatmahService.maxNameLength,
              onChanged: (_) {
                if (_nameError != null) {
                  setState(() => _nameError = null);
                }
              },
              decoration: InputDecoration(
                hintText: l10n.khatmahNameHint,
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const ValueKey<String>('khatmah_days_field'),
              controller: _daysController,
              keyboardType: TextInputType.number,
              onChanged: (_) {
                if (_daysError != null) {
                  setState(() => _daysError = null);
                }
              },
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.khatmahTargetDaysLabel,
                errorText: _daysError,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tasbeehCancel),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(isNew ? l10n.khatmahCreate : l10n.khatmahSave),
        ),
      ],
    );
  }
}
