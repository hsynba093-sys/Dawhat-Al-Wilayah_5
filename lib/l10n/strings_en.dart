import 'app_localizations.dart';

/// قالب جاهز للغة الإنكليزية لإضافتها مستقبلاً دون تعديل الشاشات.
class StringsEn implements AppStrings {
  const StringsEn();

  @override
  String get appName => 'Dawhat Al-Wilayah';

  @override
  String get splashTagline => 'Core app foundation';

  @override
  String get bannerLabel => 'Sample Card';

  @override
  String get sectionsTitle => 'Main Sections';

  @override
  String get sectionQuran => 'Quran';

  @override
  String get sectionDuas => 'Duas';

  @override
  String get sectionZiyarat => 'Ziyarat';

  @override
  String get sectionAdhkar => 'Adhkar';

  @override
  String get sectionTasbeeh => 'Tasbeeh';

  @override
  String get sectionPrayerTimes => 'Prayer Times';

  @override
  String get sectionQiblaAndShrine => 'Qibla & Sacred Shrine';

  @override
  String get sectionQiblaAndShrineSubtitle =>
      'Direction to the Kaaba and Shrine of Imam Hussain (AS)';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get appearanceSection => 'Appearance';

  @override
  String get lightMode => 'Light';

  @override
  String get darkMode => 'Dark';

  @override
  String get fontSizeSection => 'Font Size';

  @override
  String get fontSmall => 'Small';

  @override
  String get fontNormal => 'Normal';

  @override
  String get fontLarge => 'Large';

  @override
  String get fontExtraLarge => 'Extra Large';

  @override
  String get fontPreviewLabel => 'Preview: Sample text';

  @override
  String get languageSection => 'Language';

  @override
  String get languageCurrentValue => 'English';

  @override
  String get languageFutureNote => 'Prepared for future language switching.';

  @override
  String get resetSection => 'Manage Settings';

  @override
  String get resetSettingsButton => 'Reset Settings';

  @override
  String get resetDialogTitle => 'Confirm Reset';

  @override
  String get resetDialogMessage =>
      'Do you want to reset appearance and font size to defaults?';

  @override
  String get confirmYes => 'Yes';

  @override
  String get confirmNo => 'No';

  @override
  String get undoAction => 'Undo';

  @override
  String get themeChangedMessage => 'Appearance updated.';

  @override
  String get fontSizeChangedMessage => 'Font size updated.';

  @override
  String get settingsResetMessage => 'Settings reset to defaults.';

  // Banner
  @override
  String get bannerCopy => 'Copy';

  @override
  String get bannerCopied => 'Copied to clipboard.';

  @override
  String get bannerSave => 'Save';

  @override
  String get bannerSaved => 'Card saved.';

  @override
  String get bannerRemoved => 'Card removed from saved items.';

  @override
  String get bannerPaused => 'Paused';

  @override
  String get bannerPlaying => 'Auto';

  // Tasbeeh
  @override
  String get tasbeehModeZahra => 'Tasbih al-Zahra';

  @override
  String get tasbeehModeOpen => 'Open';

  @override
  String get tasbeehModeCustom => 'Custom';

  @override
  String get dhikrAllahuAkbar => 'Allahu Akbar';

  @override
  String get dhikrAlhamdulillah => 'Alhamdulillah';

  @override
  String get dhikrSubhanallah => 'Subhanallah';

  @override
  String get tasbeehCompleted => 'Completed';

  @override
  String get tasbeehTapToCount => 'Tap to count';

  @override
  String get tasbeehTapToRestart => 'Tap to restart';

  @override
  String get tasbeehTotalLabel => 'Total';

  @override
  String get tasbeehVibration => 'Vibration';

  @override
  String get tasbeehSound => 'Soft Sound';

  @override
  String get tasbeehResetButton => 'Reset Counter';

  @override
  String get tasbeehResetTitle => 'Confirm Reset';

  @override
  String get tasbeehResetMessage => 'Reset the current counter to zero?';

  @override
  String get tasbeehResetDone => 'Counter reset.';

  @override
  String get tasbeehCustomTitle => 'Edit Custom Tasbeeh';

  @override
  String get tasbeehCustomPhraseLabel => 'Phrase';

  @override
  String get tasbeehCustomTargetLabel => 'Target Count';

  @override
  String get tasbeehCustomEdit => 'Edit';

  @override
  String get tasbeehSave => 'Save';

  @override
  String get tasbeehCancel => 'Cancel';

  @override
  String get tasbeehCustomDefaultPhrase => 'Custom Dhikr';

  @override
  String get tasbeehCustomValidation =>
      'Enter a phrase and a count greater than zero.';

  // Prayer Times
  @override
  String get prayerMethodNote => 'Jafari (Leva Institute, Qum) - Offline';

  @override
  String get prayerNextLabel => 'Next Prayer';

  @override
  String get prayerFajr => 'Fajr';

  @override
  String get prayerSunrise => 'Sunrise';

  @override
  String get prayerDhuhr => 'Dhuhr';

  @override
  String get prayerAsr => 'Asr';

  @override
  String get prayerMaghrib => 'Maghrib';

  @override
  String get prayerIsha => 'Isha';

  @override
  String get prayerMidnight => 'Islamic Midnight';

  @override
  String get prayerUseGps => 'Use GPS';

  @override
  String get prayerChooseCity => 'Choose City';

  @override
  String get prayerLocationCurrent => 'GPS Location';

  @override
  String get prayerGpsLoading => 'Getting location...';

  @override
  String get prayerGpsDisabled => 'Location services (GPS) are disabled.';

  @override
  String get prayerGpsDenied => 'Location permission was denied.';

  @override
  String get prayerGpsDeniedForever =>
      'Location permission is permanently denied. Enable it in settings.';

  @override
  String get prayerGpsError => 'Could not get location. Select a city manually.';

  @override
  String get prayerAdjustTitle => 'Adjust Time (Minutes)';

  @override
  String get prayerAdjustHint => 'Adjust between -30 and +30 minutes.';

  @override
  String get prayerMinutesUnit => 'min';

  @override
  String get prayerResetAdjustments => 'Reset Adjustments';

  @override
  String get prayerResetAdjustmentsTitle => 'Confirm Reset';

  @override
  String get prayerResetAdjustmentsMessage =>
      'Reset all minute adjustments back to zero?';

  @override
  String get prayerAdjustmentsResetDone => 'All times restored to calculated values.';

  @override
  String get prayerAdjustmentChanged => 'Time adjustment saved.';

  @override
  String get prayerSearchCity => 'Search city...';

  @override
  String get prayerTomorrowSuffix => '(tomorrow)';

  // Global Location
  @override
  String get locationRequiredTitle => 'No location selected';

  @override
  String get locationRequiredMessage =>
      'Please use GPS, choose a city, or enter coordinates manually to calculate prayer times and Qibla direction.';

  @override
  String get locationPickerTitle => 'Choose Location';

  @override
  String get locationTabSaved => 'Saved';

  @override
  String get locationTabCities => 'World Cities';

  @override
  String get locationTabManual => 'Manual';

  @override
  String get locationSavedEmpty => 'No saved locations yet.';

  @override
  String get locationDeleteTitle => 'Delete Saved Location';

  @override
  String get locationDeleteMessage =>
      'Remove this location from your saved list?';

  @override
  String get locationCitiesDbEmpty =>
      'The world cities database is not built yet in this build. Use GPS or manual coordinates.';

  @override
  String get locationCitiesNoResults => 'No cities match your search.';

  @override
  String get locationCitiesLoading => 'Loading cities database...';

  @override
  String get locationManualNameLabel => 'Location Name';

  @override
  String get locationManualLatLabel => 'Latitude (-90 to 90)';

  @override
  String get locationManualLonLabel => 'Longitude (-180 to 180)';

  @override
  String get locationManualTzLabel => 'Time Zone';

  @override
  String get locationManualDeviceTz => 'Device local time zone';

  @override
  String get locationManualValidation =>
      'Enter a name and valid coordinates (lat -90..90, lon -180..180).';

  @override
  String get locationManualSave => 'Save & Select';

  @override
  String get locationOpenSettings => 'Settings';

  @override
  String get gpsRationaleTitle => 'Allow Location Access';

  @override
  String get gpsRationaleMessage =>
      'We use your location offline to calculate prayer times, Qibla, and Imam Hussain Shrine direction accurately. Your coordinates stay on your device.';

  @override
  String get gpsRationaleContinue => 'Continue';

  @override
  String get gpsRationaleLater => 'Not Now';

  @override
  String get gpsWeakSignal =>
      'Weak GPS signal or timed out. Try outdoors or choose a city manually.';

  @override
  String get gpsWeakSignalWarning =>
      'Warning: GPS accuracy is currently low; times or angle may vary slightly.';

  @override
  String get prayerHighLatSeventhRule =>
      'High latitude: Fajr and Isha use the seventh-of-the-night rule because the astronomical angle does not occur on this date.';

  @override
  String get prayerHighLatPolarRule =>
      'Polar region: Using approximate 48° reference latitude because sunrise or sunset does not occur astronomically on this date. Please verify locally or adjust manually.';

  // Qibla & Shrine
  @override
  String get qiblaTabKaaba => 'Qibla';

  @override
  String get qiblaTabShrine => 'Imam Hussain Shrine';

  @override
  String get qiblaKaabaName => 'Holy Kaaba';

  @override
  String get qiblaShrineName => 'Shrine of Imam Hussain (AS)';

  @override
  String get qiblaHeadingLabel => 'Device Heading';

  @override
  String get qiblaTargetBearingLabel => 'Target Angle';

  @override
  String get qiblaDistanceLabel => 'Approx. Distance';

  @override
  String get qiblaKmUnit => 'km';

  @override
  String get qiblaAligned => 'Aligned with target';

  @override
  String get qiblaTurnRight => 'Turn right';

  @override
  String get qiblaTurnLeft => 'Turn left';

  @override
  String get qiblaCalibrationTip =>
      'To calibrate: move your phone in a figure-8 away from metal or magnets.';

  @override
  String get qiblaCalibrationWarning =>
      'Warning: possible magnetic interference nearby. Please calibrate.';

  @override
  String get qiblaNoSensorTitle => 'No compass sensor';

  @override
  String get qiblaNoSensorMessage =>
      'This device does not have a magnetometer sensor. Use the numeric bearing angle above.';

  @override
  String get qiblaWaitingSensor => 'Reading compass sensor...';

  @override
  String get qiblaDegreeLabel => '°';

  @override
  String get qiblaAccuracyLabel => 'Compass Accuracy';

  @override
  String get qiblaAccuracyHigh => 'High';

  @override
  String get qiblaAccuracyMedium => 'Medium';

  @override
  String get qiblaAccuracyLow => 'Low — move phone in a figure-8';

  @override
  String get qiblaDeclinationLabel => 'Magnetic Declination';

  @override
  String get qiblaChangeLocation => 'Change Location';

  // About
  @override
  String get aboutSection => 'About App';

  @override
  String get aboutDescription =>
      'Dawhat Al-Wilayah works offline for prayer times, Qibla direction, and local text sections.';

  @override
  String get aboutGeoNamesAttribution =>
      'World city names (including Arabic), coordinates, and time zones are sourced from GeoNames (geonames.org) under CC BY 4.0.';

  // Unified Reader
  @override
  String get readerSearchHint => 'Search title, text, or source...';

  @override
  String get readerFilterAll => 'All';

  @override
  String get readerFilterFavorites => 'Favorites';

  @override
  String get readerContinueReading => 'Continue reading';

  @override
  String get readerEmptySearch => 'No matching results found.';

  @override
  String get readerEmptyFavorites => 'No favorite items saved yet.';

  @override
  String get readerFontSize => 'Reader font size';

  @override
  String get readerZoomIn => 'Increase font size';

  @override
  String get readerZoomOut => 'Decrease font size';

  @override
  String get readerCopy => 'Copy';

  @override
  String get readerCopied => 'Text copied to clipboard.';

  @override
  String get readerFavorite => 'Favorite';

  @override
  String get readerFavoriteAdded => 'Added to favorites.';

  @override
  String get readerFavoriteRemoved => 'Removed from favorites.';

  @override
  String get readerSourceLabel => 'Source';

  @override
  String get readerReviewStatusLabel => 'Review status';

  @override
  String get reviewStatusDraft => 'Draft';

  @override
  String get reviewStatusPending => 'Pending review';

  @override
  String get reviewStatusVerified => 'Verified';

  // Phase 5: Additional Tools
  @override
  String get sectionTaqeebat => 'Taqeebat';

  @override
  String get toolsSectionTitle => 'Tools & Tracking';

  // Phase 7: Additional Content Sections
  @override
  String get librarySectionTitle => 'Library & Guides';

  @override
  String get sectionNarrations => 'Narrations';

  @override
  String get sectionDeeds => 'Deeds';

  @override
  String get sectionRakaat => 'Rakaat Count';

  @override
  String get sectionGuide => 'Guide';

  // Prayer Notifications
  @override
  String get notifTitle => 'Prayer Alerts';

  @override
  String get notifRationaleTitle => 'Allow Prayer Alerts';

  @override
  String get notifRationaleMessage =>
      'We need notification and alarm permission to remind you of prayer times offline, even after restarting your phone.';

  @override
  String get notifPermissionDenied =>
      'Notification permission was denied. You can enable it in system settings.';

  @override
  String get notifSavedMessage => 'Prayer alert schedule updated.';

  @override
  String get notifNoLocationWarning =>
      'No location selected yet. Choose your location first for accurate alerts.';

  @override
  String get notifReminderLabel => 'Remind Before';

  @override
  String get notifReminderOff => 'No reminder';

  @override
  String get notifNote =>
      'Alerts are scheduled for the next 7 days and refreshed automatically when you open the app or change location/time zone.';

  @override
  String get notifExactBody => 'It is time';

  @override
  String get notifReminderBody => 'Coming up soon';

  // Hijri Calendar
  @override
  String get hijriTitle => 'Hijri Calendar';

  @override
  String get hijriTodayLabel => 'Today';

  @override
  String get hijriAdjustLabel => 'Manual Hijri date adjustment (days)';

  @override
  String get hijriEventsTitle => 'Events';

  @override
  String get hijriEventsEmpty => 'No events added yet.';

  // Prayer & Qada Tracker
  @override
  String get trackerTitle => 'Prayer & Qada Tracker';

  @override
  String get trackerStatsTitle => 'Completion Stats';

  @override
  String get trackerLast7Days => 'Last 7 days';

  @override
  String get trackerLast30Days => 'Last 30 days';

  @override
  String get trackerTodayTitle => 'Today\'s Prayers';

  @override
  String get trackerQadaTitle => 'Qada Counter';

  @override
  String get trackerResetQadaButton => 'Reset Qada';

  @override
  String get trackerResetQadaTitle => 'Confirm Qada Reset';

  @override
  String get trackerResetQadaMessage =>
      'Reset all qada counters back to zero?';

  // Khatmah
  @override
  String get khatmahTitle => 'Taqeebat & Khatmah';

  @override
  String get khatmahProgressTitle => 'Khatmah Progress';

  @override
  String get khatmahCompletedMessage => 'All 30 parts completed.';

  @override
  String get khatmahResetButton => 'Start New Khatmah';

  @override
  String get khatmahResetTitle => 'Confirm Reset';

  @override
  String get khatmahResetMessage =>
      'Clear current khatmah progress and start over?';

  // Global Search & Unified Favorites
  @override
  String get globalSearchTitle => 'Global Search & Favorites';

  @override
  String get globalSearchHint => 'Search across all sections...';

  @override
  String get unifiedFavoritesTab => 'All Favorites';

  // Backup
  @override
  String get backupSection => 'Backup & Restore';

  @override
  String get backupExportButton => 'Export File';

  @override
  String get backupImportButton => 'Import File';

  @override
  String get backupExportDone => 'Backup exported successfully.';

  @override
  String get backupExportCancelled => 'Export was cancelled.';

  @override
  String get backupInvalidFile =>
      'The selected file is invalid or corrupted. Your data was not changed.';

  @override
  String get backupImportConfirmTitle => 'Confirm Restore & Replace';

  @override
  String get backupImportConfirmMessage =>
      'Backup verified. Replace your current app data with this file?';

  @override
  String get backupImportDone => 'Backup restored successfully.';

  // Welcome
  @override
  String get welcomeSkip => 'Skip';

  @override
  String get welcomeNext => 'Next';

  @override
  String get welcomeStart => 'Get Started';

  @override
  String get welcomeReplayButton => 'Show Welcome Screen';

  @override
  String get welcomeSlide1Title => 'Accurate Prayer Times & Qibla';

  @override
  String get welcomeSlide1Body =>
      'Works completely offline for prayer times, Qibla, and Imam Hussain Shrine direction.';

  @override
  String get welcomeSlide2Title => 'Unified Reader & Trackers';

  @override
  String get welcomeSlide2Body =>
      'Smart Arabic search, unified favorites, prayer/qada tracking, khatmah progress, and Hijri calendar.';

  @override
  String get welcomeSlide3Title => 'Your Data Stays Private';

  @override
  String get welcomeSlide3Body =>
      'All preferences, location, and records remain local on your device with file backup support.';

  // Quran (Tanzil Project)
  @override
  String get quranSearchHint => 'Search surah name, number, or ayah text...';

  @override
  String get quranAyahSearchHint => 'Search within this surah...';

  @override
  String get quranAyahCountLabel => 'ayahs';

  @override
  String get quranMatchesLabel => 'matching ayahs';

  @override
  String get quranSurahEmptyFavorites => 'No favorite surahs saved yet.';

  @override
  String get quranFileMissingMessage =>
      'Quran file (assets/data/quran-uthmani.txt) is not available in this build yet.';

  @override
  String get quranCopyAyah => 'Copy ayah';

  @override
  String get quranTanzilLinkCopied => 'Tanzil link copied to clipboard.';

  @override
  String get aboutSourcesTitle => 'Sources';

  @override
  String get aboutQuranSourceShort => 'Quran text: tanzil.net';

  @override
  String get aboutSurahNamesFontAttribution =>
      'Surah names font: Elgharib, calligrapher Ali Moshref, developed by Abody Ammar (for non-commercial use).';

  @override
  String get aboutVersionLabel => 'Version';

  @override
  String get aboutLicensesButton => 'Font & Library Licenses';

  @override
  String get quranTabSurahs => 'Surahs';

  @override
  String get quranTabJuz => 'Juz';

  @override
  String get quranTabFavorites => 'Favorites';

  @override
  String get quranJuzLabel => 'Juz';

  @override
  String get quranMakki => 'Meccan';

  @override
  String get quranMadani => 'Medinan';

  @override
  String get quranMetadataMissing =>
      'Add Tanzil metadata file (assets/data/quran-data.xml) to show Juz and revelation type.';

  @override
  String get quranPreviousSurah => 'Previous Surah';

  @override
  String get quranNextSurah => 'Next Surah';

  @override
  String get quranContinueReading => 'Continue reading';

  @override
  String get quranBookmarkAyah => 'Bookmark ayah';

  @override
  String get quranBookmarkAdded => 'Ayah bookmarked.';

  @override
  String get quranBookmarkRemoved => 'Ayah bookmark removed.';

  @override
  String get quranAyahEmptyFavorites => 'No bookmarked ayahs yet.';

  @override
  String get quranAyahLabel => 'Ayah';

  @override
  String get quranSearchResultsLabel => 'Matching ayahs';

  @override
  String get quranHizbLabel => 'Hizb';

  @override
  String get quranPageLabel => 'p.';

  @override
  String get quranSajdaObligatory => 'Obligatory prostration';

  @override
  String get quranSajdaRecommended => 'Recommended prostration';

  @override
  String get quranSajdaObligatoryAlert => 'Obligatory prostration ayah';

  @override
  String get quranPrayerPairNote =>
      'Note: In obligatory prayer, Ad-Duha and Ash-Sharh are one surah, and likewise Al-Fil and Quraysh.';

  @override
  String get quranTabHizbs => 'Hizbs';

  @override
  String get quranJumpToPage => 'Jump to page';

  @override
  String get quranJumpToAyah => 'Jump to ayah';

  @override
  String get quranJumpButton => 'Go';

  @override
  String get quranPageNumberHint => 'Page number (1 - 604)';

  @override
  String get quranInvalidPage => 'Enter a valid page number.';

  @override
  String get quranInvalidAyah => 'Enter a valid ayah number in this surah.';

  @override
  String get quranShareAyah => 'Share ayah';

  @override
  String get quranAyahCopiedWithRef =>
      'Ayah copied with surah name and number.';

  @override
  String get quranAyahReadyToShare =>
      'Ayah copied with surah name and number for sharing.';

  @override
  String get quranNightMode => 'Night mode';

  @override
  String get quranKhatmahLabel => 'Khatmah';

  @override
  String get quranDisplaySettings => 'Reading settings';

  @override
  String get quranReadingModeLabel => 'Reading mode';

  @override
  String get quranModeAyahByAyah => 'Ayah by ayah';

  @override
  String get quranModeContinuousPages => 'Continuous pages';

  @override
  String get quranBackgroundLabel => 'Background color';

  @override
  String get quranBgLight => 'Light';

  @override
  String get quranBgDark => 'Dark';

  @override
  String get quranBgSepia => 'Paper';

  @override
  String get quranLineSpacingLabel => 'Line spacing';

  @override
  String get quranPageWord => 'Page';

  @override
  String get quranPersonalNote => 'Personal note';

  @override
  String get quranNoteHint => 'Write your personal note for this ayah...';

  @override
  String get quranNoteSaved => 'Note saved.';

  @override
  String get quranNoteDeleted => 'Note deleted.';

  @override
  String get quranDeleteNote => 'Delete';

  @override
  String get quranAutoScroll => 'Auto-scroll';

  @override
  String get quranAutoScrollStart => 'Start auto-scroll';

  @override
  String get quranAutoScrollPause => 'Pause';

  @override
  String get quranAutoScrollSpeed => 'Speed';

  @override
  String get quranWirdAndStats => 'Daily Wird & Stats';

  @override
  String get quranDailyWird => 'Daily Wird';

  @override
  String get quranDailyGoalPages => 'Daily goal';

  @override
  String get quranPagesUnit => 'pages';

  @override
  String get quranWirdReminder => 'Daily wird reminder';

  @override
  String get quranWirdReminderTime => 'Reminder time';

  @override
  String get quranWirdReminderBody => 'Time for your daily Quran reading';

  @override
  String get quranStatsTitle => 'Reading statistics';

  @override
  String get quranStatsTodayPages => 'Pages today';

  @override
  String get quranStatsTotalPages => 'Total pages';

  @override
  String get quranStatsTotalTime => 'Reading time';

  @override
  String get quranStatsStreakDays => 'Streak days';

  @override
  String get quranStatsSavedNotes => 'Personal notes';

  @override
  String get quranStatsLast7Days => 'Last 7 days';

  @override
  String get quranStatsMinutesShort => 'm';

  @override
  String get quranStatsHoursShort => 'h';

  @override
  String get quranStatsDaysUnit => 'days';

  @override
  String get quranDailyAyah => 'Ayah of the Day';

  @override
  String get quranShareAyahImage => 'Share ayah as image';

  @override
  String get quranQuickJumpTitle => 'Quick jump';

  @override
  String get quranJumpModePage => 'Page';

  @override
  String get quranJumpModeSurahAyah => 'Surah & Ayah';

  @override
  String get quranJumpModeJuz => 'Juz';

  @override
  String get quranJumpModeHizb => 'Hizb';

  @override
  String get quranSurahNumberHint => 'Surah number (1–114)';

  @override
  String get quranAyahNumberOptionalHint => 'Ayah number (optional, default 1)';

  @override
  String get quranJuzNumberHint => 'Juz number (1–30)';

  @override
  String get quranHizbNumberHint => 'Hizb number (1–60)';

  @override
  String get quranInvalidSurah => 'Enter a valid surah number from 1 to 114.';

  @override
  String get quranInvalidJuz => 'Enter a valid juz number from 1 to 30.';

  @override
  String get quranInvalidHizb => 'Enter a valid hizb number from 1 to 60.';

  @override
  String get quranFoldersAll => 'All';

  @override
  String get quranFoldersUnfiled => 'Unfiled';

  @override
  String get quranFolderNew => 'New folder';

  @override
  String get quranFolderNameHint => 'Folder name';

  @override
  String get quranFolderDelete => 'Delete folder';

  @override
  String get quranFolderAssign => 'Organize in folders';

  @override
  String get quranFolderEmpty => 'No items in this folder.';

  @override
  String get quranFolderCreate => 'Create';

  @override
  String get quranFolderDeleteHint =>
      'Only the folder will be deleted; favorites remain saved.';

  @override
  String get quranAyahMenuSelectMultiple => 'Select multiple ayahs';

  @override
  String get quranAyahMenuRemoveBookmark => 'Remove bookmark';

  @override
  String get quranAyahMenuCustomize => 'Customize';

  @override
  String get quranAyahMenuCustomizeTitle => 'Customize ayah menu';

  @override
  String get quranAyahMenuKeepOneHint => 'Keep at least one action visible.';

  @override
  String get quranSelectedAyahsLabel => 'Selected';

  @override
  String get quranCopySelected => 'Copy selected';

  @override
  String get quranShareSelected => 'Share selected';

  @override
  String get quranMemoMode => 'Memorization mode';

  @override
  String get quranMemoHideAyahs => 'Hide ayahs for review';

  @override
  String get quranMemoTapToReveal => 'Tap to reveal ayah';

  @override
  String get quranMemoRevealAll => 'Reveal all';

  @override
  String get quranMemoHideAll => 'Hide all';

  @override
  String get quranMemoRepeatLabel => 'Repeats';

  @override
  String get quranMemoCompleteRound => 'Complete round';

  @override
  String get quranMemoRoundDone => 'Target review repeats completed.';

  @override
  String get quranMemoResetRounds => 'Reset count';

  @override
  String get quranMarkJuzRead => 'Mark juz as read';

  @override
  String get quranMemoExit => 'Exit memorization mode';

  @override
  String get khatmahDefaultName => 'Main Khatmah';

  @override
  String get khatmahNew => 'New Khatmah';

  @override
  String get khatmahRename => 'Edit Khatmah';

  @override
  String get khatmahDelete => 'Delete Khatmah';

  @override
  String get khatmahDeleteTitle => 'Delete this Khatmah?';

  @override
  String get khatmahDeleteMessage =>
      'Only this Khatmah progress will be deleted. Others remain intact.';

  @override
  String get khatmahNameHint => 'Khatmah name';

  @override
  String get khatmahTargetDaysLabel => 'Target (days)';

  @override
  String get khatmahSave => 'Save';

  @override
  String get khatmahCreate => 'Create';

  @override
  String get quranStatsPeriodWeekly => 'Weekly';

  @override
  String get quranStatsPeriodMonthly => 'Monthly';

  @override
  String get quranStatsPeriodAllTime => 'All time';

  @override
  String get quranStatsAyahsLabel => 'Ayahs read';

  @override
  String get quranStatsActiveDays => 'Active days';

  @override
  String get quranStatsCompletedSurahs => 'Completed surahs';

  @override
  String get quranStatsNoCompletedSurahs => 'No completed surahs yet.';

  @override
  String get aboutRecitationAttribution =>
      'Recitation: محمد صديق المنشاوي (مرتل), عبد الباسط عبد الصمد (مرتل) - المصدر: Quran Foundation';

  @override
  String get quranRecitationTitle => 'Recitation';

  @override
  String get quranRecitationPlay => 'Play';

  @override
  String get quranRecitationPause => 'Pause';

  @override
  String get quranRecitationPrevSurah => 'Previous surah';

  @override
  String get quranRecitationNextSurah => 'Next surah';

  @override
  String get quranRecitationRetry => 'Retry';

  @override
  String get quranRecitationLoading => 'Loading recitation...';

  @override
  String get quranRecitationNoSource => 'Disabled (no licensed source)';

  @override
  String get quranRecitationDisabledMessage =>
      'Recitation is currently disabled until a licensed audio source is added.';

  @override
  String get quranRecitationErrorNoSource =>
      'Could not fetch the recitation link for this surah right now.';

  @override
  String get quranRecitationErrorNetwork =>
      'No internet connection or unable to reach the recitation service. Check your connection and retry.';

  @override
  String get quranRecitationErrorInvalidUrl =>
      'The received audio URL is invalid or insecure.';

  @override
  String get quranRecitationErrorUnknown =>
      'Could not play the recitation right now. Please try again.';

  @override
  String get quranRecitationReciterLabel => 'Reciter';

  @override
  String get quranRecitationReciterAbdulBasit => 'Abdul Basit';

  @override
  String get quranRecitationReciterMinshawi => 'Al-Minshawi';
}
