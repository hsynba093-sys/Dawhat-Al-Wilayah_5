import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'strings_ar.dart';
import 'strings_en.dart';

/// عقد الترجمة الموحد لجميع نصوص واجهة التطبيق.
/// لإضافة اللغة الإنكليزية لاحقاً: أكمل ملف strings_en.dart ثم أضف Locale('en') هنا.
abstract class AppStrings {
  String get appName;
  String get splashTagline;
  String get bannerLabel;
  String get sectionsTitle;

  String get sectionQuran;
  String get sectionDuas;
  String get sectionZiyarat;
  String get sectionAdhkar;
  String get sectionTasbeeh;
  String get sectionPrayerTimes;
  String get sectionQiblaAndShrine;
  String get sectionQiblaAndShrineSubtitle;

  String get settingsTitle;
  String get appearanceSection;
  String get lightMode;
  String get darkMode;
  String get fontSizeSection;
  String get fontSmall;
  String get fontNormal;
  String get fontLarge;
  String get fontExtraLarge;
  String get fontPreviewLabel;

  String get languageSection;
  String get languageCurrentValue;
  String get languageFutureNote;

  String get resetSection;
  String get resetSettingsButton;
  String get resetDialogTitle;
  String get resetDialogMessage;
  String get confirmYes;
  String get confirmNo;

  String get undoAction;
  String get themeChangedMessage;
  String get fontSizeChangedMessage;
  String get settingsResetMessage;

  // البنر
  String get bannerCopy;
  String get bannerCopied;
  String get bannerSave;
  String get bannerSaved;
  String get bannerRemoved;
  String get bannerPaused;
  String get bannerPlaying;

  // التسبيح
  String get tasbeehModeZahra;
  String get tasbeehModeOpen;
  String get tasbeehModeCustom;
  String get dhikrAllahuAkbar;
  String get dhikrAlhamdulillah;
  String get dhikrSubhanallah;
  String get tasbeehCompleted;
  String get tasbeehTapToCount;
  String get tasbeehTapToRestart;
  String get tasbeehTotalLabel;
  String get tasbeehVibration;
  String get tasbeehSound;
  String get tasbeehResetButton;
  String get tasbeehResetTitle;
  String get tasbeehResetMessage;
  String get tasbeehResetDone;
  String get tasbeehCustomTitle;
  String get tasbeehCustomPhraseLabel;
  String get tasbeehCustomTargetLabel;
  String get tasbeehCustomEdit;
  String get tasbeehSave;
  String get tasbeehCancel;
  String get tasbeehCustomDefaultPhrase;
  String get tasbeehCustomValidation;

  // أوقات الصلاة
  String get prayerMethodNote;
  String get prayerNextLabel;
  String get prayerFajr;
  String get prayerSunrise;
  String get prayerDhuhr;
  String get prayerAsr;
  String get prayerMaghrib;
  String get prayerIsha;
  String get prayerMidnight;
  String get prayerUseGps;
  String get prayerChooseCity;
  String get prayerLocationCurrent;
  String get prayerGpsLoading;
  String get prayerGpsDisabled;
  String get prayerGpsDenied;
  String get prayerGpsDeniedForever;
  String get prayerGpsError;
  String get prayerAdjustTitle;
  String get prayerAdjustHint;
  String get prayerMinutesUnit;
  String get prayerResetAdjustments;
  String get prayerResetAdjustmentsTitle;
  String get prayerResetAdjustmentsMessage;
  String get prayerAdjustmentsResetDone;
  String get prayerAdjustmentChanged;
  String get prayerSearchCity;
  String get prayerTomorrowSuffix;

  // الموقع العالمي
  String get locationRequiredTitle;
  String get locationRequiredMessage;
  String get locationPickerTitle;
  String get locationTabSaved;
  String get locationTabCities;
  String get locationTabManual;
  String get locationSavedEmpty;
  String get locationDeleteTitle;
  String get locationDeleteMessage;
  String get locationCitiesDbEmpty;
  String get locationCitiesNoResults;
  String get locationCitiesLoading;
  String get locationManualNameLabel;
  String get locationManualLatLabel;
  String get locationManualLonLabel;
  String get locationManualTzLabel;
  String get locationManualDeviceTz;
  String get locationManualValidation;
  String get locationManualSave;
  String get locationOpenSettings;
  String get gpsRationaleTitle;
  String get gpsRationaleMessage;
  String get gpsRationaleContinue;
  String get gpsRationaleLater;
  String get gpsWeakSignal;
  String get gpsWeakSignalWarning;
  String get prayerHighLatSeventhRule;
  String get prayerHighLatPolarRule;

  // القبلة وضريح الإمام الحسين عليه السلام
  String get qiblaTabKaaba;
  String get qiblaTabShrine;
  String get qiblaKaabaName;
  String get qiblaShrineName;
  String get qiblaHeadingLabel;
  String get qiblaTargetBearingLabel;
  String get qiblaDistanceLabel;
  String get qiblaKmUnit;
  String get qiblaAligned;
  String get qiblaTurnRight;
  String get qiblaTurnLeft;
  String get qiblaCalibrationTip;
  String get qiblaCalibrationWarning;
  String get qiblaNoSensorTitle;
  String get qiblaNoSensorMessage;
  String get qiblaWaitingSensor;
  String get qiblaDegreeLabel;
  String get qiblaAccuracyLabel;
  String get qiblaAccuracyHigh;
  String get qiblaAccuracyMedium;
  String get qiblaAccuracyLow;
  String get qiblaDeclinationLabel;
  String get qiblaChangeLocation;

  // حول التطبيق
  String get aboutSection;
  String get aboutDescription;
  String get aboutGeoNamesAttribution;

  // القارئ الموحد (القرآن، الأدعية، الزيارات، الأذكار)
  String get readerSearchHint;
  String get readerFilterAll;
  String get readerFilterFavorites;
  String get readerContinueReading;
  String get readerEmptySearch;
  String get readerEmptyFavorites;
  String get readerFontSize;
  String get readerZoomIn;
  String get readerZoomOut;
  String get readerCopy;
  String get readerCopied;
  String get readerFavorite;
  String get readerFavoriteAdded;
  String get readerFavoriteRemoved;
  String get readerSourceLabel;
  String get readerReviewStatusLabel;
  String get reviewStatusDraft;
  String get reviewStatusPending;
  String get reviewStatusVerified;

  // المرحلة الخامسة: الأدوات الإضافية
  String get sectionTaqeebat;
  String get toolsSectionTitle;

  // المرحلة السابعة: أقسام المحتوى الإضافية
  String get librarySectionTitle;
  String get sectionNarrations;
  String get sectionDeeds;
  String get sectionRakaat;
  String get sectionGuide;

  // تنبيهات الصلاة
  String get notifTitle;
  String get notifRationaleTitle;
  String get notifRationaleMessage;
  String get notifPermissionDenied;
  String get notifSavedMessage;
  String get notifNoLocationWarning;
  String get notifReminderLabel;
  String get notifReminderOff;
  String get notifNote;
  String get notifExactBody;
  String get notifReminderBody;

  // التقويم الهجري
  String get hijriTitle;
  String get hijriTodayLabel;
  String get hijriAdjustLabel;
  String get hijriEventsTitle;
  String get hijriEventsEmpty;

  // متابعة الصلوات والقضاء
  String get trackerTitle;
  String get trackerStatsTitle;
  String get trackerLast7Days;
  String get trackerLast30Days;
  String get trackerTodayTitle;
  String get trackerQadaTitle;
  String get trackerResetQadaButton;
  String get trackerResetQadaTitle;
  String get trackerResetQadaMessage;

  // الختمات
  String get khatmahTitle;
  String get khatmahProgressTitle;
  String get khatmahCompletedMessage;
  String get khatmahResetButton;
  String get khatmahResetTitle;
  String get khatmahResetMessage;

  // البحث الشامل والمفضلة الموحدة
  String get globalSearchTitle;
  String get globalSearchHint;
  String get unifiedFavoritesTab;

  // النسخ الاحتياطي
  String get backupSection;
  String get backupExportButton;
  String get backupImportButton;
  String get backupExportDone;
  String get backupExportCancelled;
  String get backupInvalidFile;
  String get backupImportConfirmTitle;
  String get backupImportConfirmMessage;
  String get backupImportDone;

  // شاشة الترحيب
  String get welcomeSkip;
  String get welcomeNext;
  String get welcomeStart;
  String get welcomeReplayButton;
  String get welcomeSlide1Title;
  String get welcomeSlide1Body;
  String get welcomeSlide2Title;
  String get welcomeSlide2Body;
  String get welcomeSlide3Title;
  String get welcomeSlide3Body;

  // القرآن الكريم (مشروع تنزيل)
  String get quranSearchHint;
  String get quranAyahSearchHint;
  String get quranAyahCountLabel;
  String get quranMatchesLabel;
  String get quranSurahEmptyFavorites;
  String get quranFileMissingMessage;
  String get quranCopyAyah;
  String get quranTanzilLinkCopied;
  String get aboutSourcesTitle;
  String get aboutQuranSourceShort;
  String get aboutSurahNamesFontAttribution;
  String get aboutVersionLabel;
  String get aboutLicensesButton;
  String get quranTabSurahs;
  String get quranTabJuz;
  String get quranTabFavorites;
  String get quranJuzLabel;
  String get quranMakki;
  String get quranMadani;
  String get quranMetadataMissing;
  String get quranPreviousSurah;
  String get quranNextSurah;
  String get quranContinueReading;
  String get quranBookmarkAyah;
  String get quranBookmarkAdded;
  String get quranBookmarkRemoved;
  String get quranAyahEmptyFavorites;
  String get quranAyahLabel;
  String get quranSearchResultsLabel;
  String get quranHizbLabel;
  String get quranPageLabel;
  String get quranSajdaObligatory;
  String get quranSajdaRecommended;
  String get quranSajdaObligatoryAlert;
  String get quranPrayerPairNote;
  String get quranTabHizbs;
  String get quranJumpToPage;
  String get quranJumpToAyah;
  String get quranJumpButton;
  String get quranPageNumberHint;
  String get quranInvalidPage;
  String get quranInvalidAyah;
  String get quranShareAyah;
  String get quranAyahCopiedWithRef;
  String get quranAyahReadyToShare;
  String get quranNightMode;
  String get quranKhatmahLabel;
  String get quranDisplaySettings;
  String get quranReadingModeLabel;
  String get quranModeAyahByAyah;
  String get quranModeContinuousPages;
  String get quranBackgroundLabel;
  String get quranBgLight;
  String get quranBgDark;
  String get quranBgSepia;
  String get quranLineSpacingLabel;
  String get quranPageWord;
  String get quranPersonalNote;
  String get quranNoteHint;
  String get quranNoteSaved;
  String get quranNoteDeleted;
  String get quranDeleteNote;
  String get quranAutoScroll;
  String get quranAutoScrollStart;
  String get quranAutoScrollPause;
  String get quranAutoScrollSpeed;
  String get quranWirdAndStats;
  String get quranDailyWird;
  String get quranDailyGoalPages;
  String get quranPagesUnit;
  String get quranWirdReminder;
  String get quranWirdReminderTime;
  String get quranWirdReminderBody;
  String get quranStatsTitle;
  String get quranStatsTodayPages;
  String get quranStatsTotalPages;
  String get quranStatsTotalTime;
  String get quranStatsStreakDays;
  String get quranStatsSavedNotes;
  String get quranStatsLast7Days;
  String get quranStatsMinutesShort;
  String get quranStatsHoursShort;
  String get quranStatsDaysUnit;
  String get quranDailyAyah;
  String get quranShareAyahImage;
  String get quranQuickJumpTitle;
  String get quranJumpModePage;
  String get quranJumpModeSurahAyah;
  String get quranJumpModeJuz;
  String get quranJumpModeHizb;
  String get quranSurahNumberHint;
  String get quranAyahNumberOptionalHint;
  String get quranJuzNumberHint;
  String get quranHizbNumberHint;
  String get quranInvalidSurah;
  String get quranInvalidJuz;
  String get quranInvalidHizb;
  String get quranFoldersAll;
  String get quranFoldersUnfiled;
  String get quranFolderNew;
  String get quranFolderNameHint;
  String get quranFolderDelete;
  String get quranFolderAssign;
  String get quranFolderEmpty;
  String get quranFolderCreate;
  String get quranFolderDeleteHint;
  String get quranAyahMenuSelectMultiple;
  String get quranAyahMenuRemoveBookmark;
  String get quranAyahMenuCustomize;
  String get quranAyahMenuCustomizeTitle;
  String get quranAyahMenuKeepOneHint;
  String get quranSelectedAyahsLabel;
  String get quranCopySelected;
  String get quranShareSelected;
  String get quranMemoMode;
  String get quranMemoHideAyahs;
  String get quranMemoTapToReveal;
  String get quranMemoRevealAll;
  String get quranMemoHideAll;
  String get quranMemoRepeatLabel;
  String get quranMemoCompleteRound;
  String get quranMemoRoundDone;
  String get quranMemoResetRounds;
  String get quranMarkJuzRead;
  String get quranMemoExit;
  String get khatmahDefaultName;
  String get khatmahNew;
  String get khatmahRename;
  String get khatmahDelete;
  String get khatmahDeleteTitle;
  String get khatmahDeleteMessage;
  String get khatmahNameHint;
  String get khatmahTargetDaysLabel;
  String get khatmahSave;
  String get khatmahCreate;
  String get quranStatsPeriodWeekly;
  String get quranStatsPeriodMonthly;
  String get quranStatsPeriodAllTime;
  String get quranStatsAyahsLabel;
  String get quranStatsActiveDays;
  String get quranStatsCompletedSurahs;
  String get quranStatsNoCompletedSurahs;
  String get aboutRecitationAttribution;
  String get quranRecitationTitle;
  String get quranRecitationPlay;
  String get quranRecitationPause;
  String get quranRecitationPrevSurah;
  String get quranRecitationNextSurah;
  String get quranRecitationRetry;
  String get quranRecitationLoading;
  String get quranRecitationNoSource;
  String get quranRecitationDisabledMessage;
  String get quranRecitationErrorNoSource;
  String get quranRecitationErrorNetwork;
  String get quranRecitationErrorInvalidUrl;
  String get quranRecitationErrorUnknown;
  String get quranRecitationReciterLabel;
  String get quranRecitationReciterAbdulBasit;
  String get quranRecitationReciterMinshawi;
}

class AppLocalizations {
  const AppLocalizations._();

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppLocalizationsDelegate();

  /// اللغات المفعلة حالياً (العربية فقط من اليمين إلى اليسار).
  /// عند تجهيز الإنكليزية مستقبلاً غيّر القائمة إلى:
  /// [Locale('ar'), Locale('en')]
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
  ];

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings) ??
        const StringsAr();
  }
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return locale.languageCode == 'ar' || locale.languageCode == 'en';
  }

  @override
  Future<AppStrings> load(Locale locale) {
    switch (locale.languageCode) {
      case 'en':
        return SynchronousFuture<AppStrings>(const StringsEn());
      case 'ar':
      default:
        return SynchronousFuture<AppStrings>(const StringsAr());
    }
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppStrings> old) => false;
}

extension AppStringsContext on BuildContext {
  AppStrings get l10n => AppLocalizations.of(this);
}
