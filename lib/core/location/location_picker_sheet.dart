import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/city_location.dart';
import '../feedback/app_confirmation.dart';
import '../prayer/timezone_helper.dart';
import '../theme/app_theme.dart';
import 'city_database.dart';
import 'location_controller.dart';

/// نافذة اختيار الموقع العالمية الموحدة:
/// 1) المواقع المحفوظة (مع الحذف بتأكيد).
/// 2) بحث سريع في قاعدة مدن GeoNames بالعربي والإنكليزي (Isolate).
/// 3) إدخال إحداثيات يدوية مع اختيار المنطقة الزمنية IANA.
class LocationPickerSheet extends StatefulWidget {
  const LocationPickerSheet({
    super.key,
    required this.controller,
    this.initialTab = 1,
  });

  final LocationController controller;
  final int initialTab;

  @override
  State<LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<LocationPickerSheet> {
  late int _tabIndex;

  // البحث في مدن العالم
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  CityDatabaseIndex? _dbIndex;
  CitySearchSession? _searchSession;
  bool _isLoadingDb = true;
  bool _isSearching = false;
  List<GeoCityRecord> _results = const <GeoCityRecord>[];
  int _searchSeq = 0;

  // الإدخال اليدوي
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lonController = TextEditingController();
  String? _selectedTimeZoneId;
  String? _manualError;

  @override
  void initState() {
    super.initState();
    final safeInitial = widget.initialTab.clamp(0, 2);
    _tabIndex = (safeInitial == 1 && widget.controller.savedLocations.isNotEmpty)
        ? 0
        : safeInitial;
    _loadCityDatabase();
  }

  Future<void> _loadCityDatabase() async {
    final index = await CityDatabase.load();
    if (!mounted) {
      return;
    }
    final session = await CityDatabase.openSearchSession(index);
    if (!mounted) {
      session.dispose();
      return;
    }
    setState(() {
      _dbIndex = index;
      _searchSession = session;
      _isLoadingDb = false;
      _results = index.records.take(60).toList(growable: false);
    });
  }

  void _onSearchChanged(String raw) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      _runSearch(raw);
    });
  }

  Future<void> _runSearch(String raw) async {
    final index = _dbIndex;
    final session = _searchSession;
    if (index == null || index.isEmpty) {
      return;
    }
    final seq = ++_searchSeq;
    setState(() => _isSearching = true);
    final matches = session != null
        ? await session.search(raw, limit: 60)
        : await CityDatabase.search(index, raw, limit: 60);
    if (!mounted || seq != _searchSeq) {
      return;
    }
    setState(() {
      _results = matches;
      _isSearching = false;
    });
  }

  String _normalizeNumericInput(String raw) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternIndic = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final ai = arabicIndic.indexOf(ch);
      if (ai >= 0) {
        buffer.write(ai);
        continue;
      }
      final ei = easternIndic.indexOf(ch);
      if (ei >= 0) {
        buffer.write(ei);
        continue;
      }
      if (ch == '،' || ch == ',') {
        buffer.write('.');
        continue;
      }
      if (ch == '−' || ch == '–') {
        buffer.write('-');
        continue;
      }
      buffer.write(ch);
    }
    return buffer.toString().trim();
  }

  Future<void> _onSelectCity(CityLocation loc) async {
    await widget.controller.selectLocation(loc);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _onDeleteSaved(CityLocation loc) async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.locationDeleteTitle,
      message: l10n.locationDeleteMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    await widget.controller.removeSavedLocation(loc.stableId);
  }

  Future<void> _onPickTimeZone() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _TimeZonePickerDialog(
        currentZoneId: _selectedTimeZoneId,
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _selectedTimeZoneId = picked.isEmpty ? null : picked;
    });
  }

  Future<void> _onSaveManual() async {
    final l10n = context.l10n;
    final name = _nameController.text.trim();
    final lat = double.tryParse(_normalizeNumericInput(_latController.text));
    final lon = double.tryParse(_normalizeNumericInput(_lonController.text));

    if (name.isEmpty ||
        lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < -90.0 ||
        lat > 90.0 ||
        lon < -180.0 ||
        lon > 180.0) {
      setState(() => _manualError = l10n.locationManualValidation);
      return;
    }

    final fallbackOffset = DateTime.now().timeZoneOffset.inMinutes / 60.0;
    final resolvedOffset = TimezoneHelper.offsetHoursForDate(
      timeZoneId: _selectedTimeZoneId,
      fallbackOffsetHours: fallbackOffset,
      date: DateTime.now(),
    );

    final manualLoc = CityLocation(
      id: 'manual_${(lat * 10000).round()}_${(lon * 10000).round()}',
      name: name,
      country: '',
      latitude: lat,
      longitude: lon,
      timezoneOffsetHours: resolvedOffset,
      timeZoneId: _selectedTimeZoneId,
      isGps: false,
      isManualCoords: true,
    );
    await _onSelectCity(manualLoc);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchSession?.dispose();
    _searchController.dispose();
    _nameController.dispose();
    _latController.dispose();
    _lonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: [
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    Text(
                      l10n.locationPickerTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: palette.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          _PickerTab(
                            label: l10n.locationTabSaved,
                            selected: _tabIndex == 0,
                            onTap: () => setState(() => _tabIndex = 0),
                          ),
                          _PickerTab(
                            label: l10n.locationTabCities,
                            selected: _tabIndex == 1,
                            onTap: () => setState(() => _tabIndex = 1),
                          ),
                          _PickerTab(
                            label: l10n.locationTabManual,
                            selected: _tabIndex == 2,
                            onTap: () => setState(() => _tabIndex = 2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _tabIndex == 0
                    ? _buildSavedTab(context)
                    : (_tabIndex == 1
                        ? _buildCitiesTab(context)
                        : _buildManualTab(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSavedTab(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final saved = widget.controller.savedLocations;
        final activeId = widget.controller.location?.stableId;
        if (saved.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                l10n.locationSavedEmpty,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          itemCount: saved.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (context, index) {
            final loc = saved[index];
            final isActive = loc.stableId == activeId;
            return ListTile(
              leading: Icon(
                loc.isGps
                    ? Icons.my_location_rounded
                    : (loc.isManualCoords
                        ? Icons.pin_drop_rounded
                        : Icons.location_city_rounded),
                color: isActive ? palette.primary : palette.textSecondary,
              ),
              title: Text(loc.displayLabel),
              subtitle: Text(
                loc.coordinatesLabel,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.start,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isActive)
                    Icon(Icons.check_circle_rounded,
                        color: palette.primary, size: 20),
                  IconButton(
                    tooltip: l10n.locationDeleteTitle,
                    onPressed: () => _onDeleteSaved(loc),
                    icon: Icon(Icons.delete_outline_rounded,
                        color: palette.danger),
                  ),
                ],
              ),
              onTap: () => _onSelectCity(loc),
            );
          },
        );
      },
    );
  }

  Widget _buildCitiesTab(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final index = _dbIndex;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: l10n.prayerSearchCity,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_searchController.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: _isLoadingDb
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        l10n.locationCitiesLoading,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                )
              : (index == null || index.isEmpty)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          l10n.locationCitiesDbEmpty,
                          style: Theme.of(context).textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _results.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: Text(
                              l10n.locationCitiesNoResults,
                              style: Theme.of(context).textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, i) {
                            final rec = _results[i];
                            final subtitleParts = <String>[
                              if (rec.displayCountry.isNotEmpty)
                                rec.displayCountry,
                              if (rec.nameAr.isNotEmpty &&
                                  rec.nameEn.isNotEmpty)
                                rec.nameEn,
                            ];
                            return ListTile(
                              leading: Icon(Icons.location_city_rounded,
                                  color: palette.primary),
                              title: Text(rec.displayName),
                              subtitle: subtitleParts.isEmpty
                                  ? null
                                  : Text(subtitleParts.join(' • ')),
                              onTap: () => _onSelectCity(rec.toCityLocation()),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildManualTab(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        TextField(
          controller: _nameController,
          decoration: InputDecoration(
            labelText: l10n.locationManualNameLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _latController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: l10n.locationManualLatLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TextField(
                controller: _lonController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: l10n.locationManualLonLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          onPressed: _onPickTimeZone,
          icon: const Icon(Icons.public_rounded, size: 18),
          label: Text(
            '${l10n.locationManualTzLabel}: '
            '${_selectedTimeZoneId ?? l10n.locationManualDeviceTz}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (_manualError != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            _manualError!,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: palette.danger),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton.icon(
          onPressed: _onSaveManual,
          icon: const Icon(Icons.check_rounded),
          label: Text(l10n.locationManualSave),
        ),
      ],
    );
  }
}

class _PickerTab extends StatelessWidget {
  const _PickerTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: Material(
        color: selected ? palette.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.sm - 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.sm - 2),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.sm + 2,
              horizontal: AppSpacing.xs,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? Colors.white : palette.textPrimary,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeZonePickerDialog extends StatefulWidget {
  const _TimeZonePickerDialog({this.currentZoneId});

  final String? currentZoneId;

  @override
  State<_TimeZonePickerDialog> createState() => _TimeZonePickerDialogState();
}

class _TimeZonePickerDialogState extends State<_TimeZonePickerDialog> {
  String _query = '';
  late final List<String> _allZones;

  @override
  void initState() {
    super.initState();
    _allZones = TimezoneHelper.availableTimeZoneIds();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _allZones
        : _allZones.where((z) => z.toLowerCase().contains(q)).toList();

    return AlertDialog(
      backgroundColor: palette.surface,
      title: Text(l10n.locationManualTzLabel),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(
          children: [
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: l10n.locationManualTzLabel,
                prefixIcon: const Icon(Icons.search_rounded),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              dense: true,
              title: Text(l10n.locationManualDeviceTz),
              trailing: widget.currentZoneId == null
                  ? Icon(Icons.check_rounded, color: palette.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(''),
            ),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final zone = filtered[i];
                  final selected = zone == widget.currentZoneId;
                  return ListTile(
                    dense: true,
                    title: Text(zone, textDirection: TextDirection.ltr),
                    trailing: selected
                        ? Icon(Icons.check_rounded, color: palette.primary)
                        : null,
                    onTap: () => Navigator.of(context).pop(zone),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tasbeehCancel),
        ),
      ],
    );
  }
}
