import 'package:flutter/material.dart';

import '../../core/location/location_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/section_item.dart';
import '../calendar/hijri_calendar_screen.dart';
import '../khatmah/khatmah_screen.dart';
import '../prayer/prayer_times_screen.dart';
import '../qibla/qibla_screen.dart';
import '../quran/quran_surah_list_screen.dart';
import '../reader/reader_list_screen.dart';
import '../search/global_search_screen.dart';
import '../settings/settings_controller.dart';
import '../settings/settings_screen.dart';
import '../tasbeeh/tasbeeh_screen.dart';
import '../tracker/prayer_tracker_screen.dart';
import 'widgets/banner_card.dart';
import 'widgets/section_tile.dart';

/// الشاشة الرئيسية: بنر تجريبي متجدد وشبكة الأقسام الرئيسية الستة + القبلة والضريح.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.settingsController,
    this.locationController,
  });

  final SettingsController settingsController;
  final LocationController? locationController;

  void _openSection(BuildContext context, SectionItem section) {
    // التنقل بدون أي حوار تأكيد حسب قواعد التطبيق.
    final Widget destination;
    switch (section.id) {
      case AppSectionId.tasbeeh:
        destination = const TasbeehScreen();
        break;
      case AppSectionId.prayerTimes:
        destination = PrayerTimesScreen(
          locationController: locationController,
        );
        break;
      case AppSectionId.quran:
        destination = QuranSurahListScreen(
          settingsController: settingsController,
        );
        break;
      case AppSectionId.duas:
      case AppSectionId.ziyarat:
      case AppSectionId.adhkar:
      case AppSectionId.taqeebat:
      case AppSectionId.narrations:
      case AppSectionId.deeds:
      case AppSectionId.rakaat:
      case AppSectionId.guide:
        destination = ReaderListScreen(section: section);
        break;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => destination),
    );
  }

  void _openQibla(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QiblaScreen(locationController: locationController),
      ),
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          controller: settingsController,
          locationController: locationController,
        ),
      ),
    );
  }

  void _openPage(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double tileHeight =
        134 + (textScale > 1.0 ? (textScale - 1.0) * 56 : 0);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          IconButton(
            tooltip: l10n.globalSearchTitle,
            onPressed: () => _openPage(context, const GlobalSearchScreen()),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: () => _openSettings(context),
            icon: const Icon(Icons.settings_rounded),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final int columns = constraints.maxWidth >= 600 ? 3 : 2;
            final double horizontalPadding =
                constraints.maxWidth < 360 ? AppSpacing.md : AppSpacing.lg;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        AppSpacing.sm,
                        horizontalPadding,
                        AppSpacing.lg,
                      ),
                      sliver: const SliverToBoxAdapter(
                        child: BannerCard(),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          l10n.sectionsTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        AppSpacing.md,
                        horizontalPadding,
                        AppSpacing.md,
                      ),
                      sliver: SliverGrid(
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: AppSpacing.md,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisExtent: tileHeight,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final section = SectionItem.mainSections[index];
                            return SectionTile(
                              section: section,
                              onTap: () => _openSection(context, section),
                            );
                          },
                          childCount: SectionItem.mainSections.length,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        0,
                        horizontalPadding,
                        AppSpacing.xl,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            onTap: () => _openQibla(context),
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.md),
                                border: Border.all(color: palette.border),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: palette.accentSoft,
                                      borderRadius:
                                          BorderRadius.circular(AppRadii.sm),
                                    ),
                                    child: Icon(
                                      Icons.explore_rounded,
                                      color: palette.accent,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n.sectionQiblaAndShrine,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          l10n.sectionQiblaAndShrineSubtitle,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 16,
                                    color: palette.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          l10n.librarySectionTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        AppSpacing.md,
                        horizontalPadding,
                        AppSpacing.xl,
                      ),
                      sliver: SliverGrid(
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: AppSpacing.md,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisExtent: tileHeight,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final section = SectionItem.librarySections[index];
                            return SectionTile(
                              section: section,
                              onTap: () => _openSection(context, section),
                            );
                          },
                          childCount: SectionItem.librarySections.length,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        0,
                        horizontalPadding,
                        AppSpacing.xl,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.toolsSectionTitle,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Material(
                              color: palette.surface,
                              clipBehavior: Clip.antiAlias,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.md),
                                side: BorderSide(color: palette.border),
                              ),
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: Icon(
                                      Icons.calendar_month_rounded,
                                      color: palette.primary,
                                    ),
                                    title: Text(l10n.hijriTitle),
                                    trailing: Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: palette.textSecondary,
                                    ),
                                    onTap: () => _openPage(
                                      context,
                                      const HijriCalendarScreen(),
                                    ),
                                  ),
                                  const Divider(),
                                  ListTile(
                                    leading: Icon(
                                      Icons.check_circle_outline_rounded,
                                      color: palette.primary,
                                    ),
                                    title: Text(l10n.trackerTitle),
                                    trailing: Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: palette.textSecondary,
                                    ),
                                    onTap: () => _openPage(
                                      context,
                                      const PrayerTrackerScreen(),
                                    ),
                                  ),
                                  const Divider(),
                                  ListTile(
                                    leading: Icon(
                                      Icons.bookmarks_outlined,
                                      color: palette.primary,
                                    ),
                                    title: Text(l10n.khatmahTitle),
                                    trailing: Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: palette.textSecondary,
                                    ),
                                    onTap: () => _openPage(
                                      context,
                                      const KhatmahScreen(),
                                    ),
                                  ),
                                  const Divider(),
                                  ListTile(
                                    leading: Icon(
                                      Icons.bookmark_rounded,
                                      color: palette.accent,
                                    ),
                                    title: Text(l10n.unifiedFavoritesTab),
                                    trailing: Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: palette.textSecondary,
                                    ),
                                    onTap: () => _openPage(
                                      context,
                                      const GlobalSearchScreen(
                                        initialFavoritesOnly: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
