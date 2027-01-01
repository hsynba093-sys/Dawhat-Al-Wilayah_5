import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// معرفات أقسام التطبيق في الصفحة الرئيسية والقارئ الموحد.
enum AppSectionId {
  quran,
  duas,
  ziyarat,
  adhkar,
  tasbeeh,
  prayerTimes,
  taqeebat,
  narrations,
  deeds,
  rakaat,
  guide,
}

/// نموذج خفيف وثابت لتمثيل زر كل قسم.
class SectionItem {
  const SectionItem({
    required this.id,
    required this.icon,
  });

  final AppSectionId id;
  final IconData icon;

  String title(AppStrings l10n) {
    switch (id) {
      case AppSectionId.quran:
        return l10n.sectionQuran;
      case AppSectionId.duas:
        return l10n.sectionDuas;
      case AppSectionId.ziyarat:
        return l10n.sectionZiyarat;
      case AppSectionId.adhkar:
        return l10n.sectionAdhkar;
      case AppSectionId.tasbeeh:
        return l10n.sectionTasbeeh;
      case AppSectionId.prayerTimes:
        return l10n.sectionPrayerTimes;
      case AppSectionId.taqeebat:
        return l10n.sectionTaqeebat;
      case AppSectionId.narrations:
        return l10n.sectionNarrations;
      case AppSectionId.deeds:
        return l10n.sectionDeeds;
      case AppSectionId.rakaat:
        return l10n.sectionRakaat;
      case AppSectionId.guide:
        return l10n.sectionGuide;
    }
  }

  static const List<SectionItem> mainSections = <SectionItem>[
    SectionItem(id: AppSectionId.quran, icon: Icons.menu_book_rounded),
    SectionItem(id: AppSectionId.duas, icon: Icons.volunteer_activism_rounded),
    SectionItem(id: AppSectionId.ziyarat, icon: Icons.mosque_rounded),
    SectionItem(id: AppSectionId.adhkar, icon: Icons.auto_awesome_rounded),
    SectionItem(id: AppSectionId.tasbeeh, icon: Icons.grain_rounded),
    SectionItem(id: AppSectionId.prayerTimes, icon: Icons.schedule_rounded),
  ];

  static const List<SectionItem> librarySections = <SectionItem>[
    SectionItem(id: AppSectionId.narrations, icon: Icons.format_quote_rounded),
    SectionItem(id: AppSectionId.deeds, icon: Icons.fact_check_outlined),
    SectionItem(
      id: AppSectionId.rakaat,
      icon: Icons.format_list_numbered_rounded,
    ),
    SectionItem(id: AppSectionId.guide, icon: Icons.menu_book_outlined),
  ];
}
