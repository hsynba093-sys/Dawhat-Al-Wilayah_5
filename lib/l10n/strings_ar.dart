import 'app_localizations.dart';

/// نصوص الواجهة باللغة العربية (من اليمين لليسار).
/// ملاحظة: لا توجد آيات أو أحاديث أو أدعية مؤلَّفة، وتُستخدم نصوص تجريبية في البنر.
class StringsAr implements AppStrings {
  const StringsAr();

  @override
  String get appName => 'دوحة الولاية';

  @override
  String get splashTagline => 'الهيكل الأساسي للتطبيق';

  @override
  String get bannerLabel => 'بطاقة تجريبية';

  @override
  String get sectionsTitle => 'الأقسام الرئيسية';

  @override
  String get sectionQuran => 'القرآن';

  @override
  String get sectionDuas => 'الأدعية';

  @override
  String get sectionZiyarat => 'الزيارات';

  @override
  String get sectionAdhkar => 'الأذكار';

  @override
  String get sectionTasbeeh => 'التسبيح';

  @override
  String get sectionPrayerTimes => 'أوقات الصلاة';

  @override
  String get sectionQiblaAndShrine => 'القبلة والضريح المقدس';

  @override
  String get sectionQiblaAndShrineSubtitle =>
      'اتجاه الكعبة المشرفة وضريح الإمام الحسين عليه السلام';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get appearanceSection => 'المظهر';

  @override
  String get lightMode => 'فاتح';

  @override
  String get darkMode => 'داكن';

  @override
  String get fontSizeSection => 'حجم الخط';

  @override
  String get fontSmall => 'صغير';

  @override
  String get fontNormal => 'عادي';

  @override
  String get fontLarge => 'كبير';

  @override
  String get fontExtraLarge => 'كبير جداً';

  @override
  String get fontPreviewLabel => 'معاينة: نص تجريبي';

  @override
  String get languageSection => 'اللغة';

  @override
  String get languageCurrentValue => 'العربية';

  @override
  String get languageFutureNote => 'تم تجهيز البنية لإضافة الإنكليزية لاحقاً.';

  @override
  String get resetSection => 'إدارة الإعدادات';

  @override
  String get resetSettingsButton => 'إعادة ضبط الإعدادات';

  @override
  String get resetDialogTitle => 'تأكيد إعادة الضبط';

  @override
  String get resetDialogMessage =>
      'هل تريد إعادة المظهر وحجم الخط إلى الوضع الافتراضي؟';

  @override
  String get confirmYes => 'نعم';

  @override
  String get confirmNo => 'لا';

  @override
  String get undoAction => 'تراجع';

  @override
  String get themeChangedMessage => 'تم تغيير المظهر.';

  @override
  String get fontSizeChangedMessage => 'تم تغيير حجم الخط.';

  @override
  String get settingsResetMessage => 'تمت إعادة ضبط الإعدادات.';

  // البنر
  @override
  String get bannerCopy => 'نسخ';

  @override
  String get bannerCopied => 'تم النسخ إلى الحافظة.';

  @override
  String get bannerSave => 'حفظ';

  @override
  String get bannerSaved => 'تم حفظ البطاقة.';

  @override
  String get bannerRemoved => 'تمت إزالة البطاقة من المحفوظات.';

  @override
  String get bannerPaused => 'متوقف';

  @override
  String get bannerPlaying => 'تلقائي';

  // التسبيح
  @override
  String get tasbeehModeZahra => 'تسبيحة الزهراء';

  @override
  String get tasbeehModeOpen => 'مفتوح';

  @override
  String get tasbeehModeCustom => 'مخصص';

  @override
  String get dhikrAllahuAkbar => 'الله أكبر';

  @override
  String get dhikrAlhamdulillah => 'الحمد لله';

  @override
  String get dhikrSubhanallah => 'سبحان الله';

  @override
  String get tasbeehCompleted => 'اكتملت التسبيحة';

  @override
  String get tasbeehTapToCount => 'اضغط للتسبيح';

  @override
  String get tasbeehTapToRestart => 'اضغط لإعادة البدء';

  @override
  String get tasbeehTotalLabel => 'المجموع';

  @override
  String get tasbeehVibration => 'الاهتزاز';

  @override
  String get tasbeehSound => 'الصوت الخفيف';

  @override
  String get tasbeehResetButton => 'تصفير العداد';

  @override
  String get tasbeehResetTitle => 'تأكيد التصفير';

  @override
  String get tasbeehResetMessage => 'هل تريد تصفير العداد الحالي؟';

  @override
  String get tasbeehResetDone => 'تم تصفير العداد.';

  @override
  String get tasbeehCustomTitle => 'تعديل التسبيح المخصص';

  @override
  String get tasbeehCustomPhraseLabel => 'الذكر';

  @override
  String get tasbeehCustomTargetLabel => 'العدد المطلوب';

  @override
  String get tasbeehCustomEdit => 'تعديل';

  @override
  String get tasbeehSave => 'حفظ';

  @override
  String get tasbeehCancel => 'إلغاء';

  @override
  String get tasbeehCustomDefaultPhrase => 'ذكر مخصص';

  @override
  String get tasbeehCustomValidation => 'أدخل ذكراً وعدداً صحيحاً أكبر من صفر.';

  // أوقات الصلاة
  @override
  String get prayerMethodNote => 'الطريقة الجعفرية (معهد ليفا، قم) - بدون إنترنت';

  @override
  String get prayerNextLabel => 'الصلاة القادمة';

  @override
  String get prayerFajr => 'الفجر';

  @override
  String get prayerSunrise => 'الشروق';

  @override
  String get prayerDhuhr => 'الظهر';

  @override
  String get prayerAsr => 'العصر';

  @override
  String get prayerMaghrib => 'المغرب';

  @override
  String get prayerIsha => 'العشاء';

  @override
  String get prayerMidnight => 'منتصف الليل الشرعي';

  @override
  String get prayerUseGps => 'تحديد بالـ GPS';

  @override
  String get prayerChooseCity => 'اختيار المدينة';

  @override
  String get prayerLocationCurrent => 'الموقع عبر GPS';

  @override
  String get prayerGpsLoading => 'جاري تحديد الموقع...';

  @override
  String get prayerGpsDisabled => 'خدمة الموقع (GPS) متوقفة. فعّلها ثم أعد المحاولة.';

  @override
  String get prayerGpsDenied => 'تم رفض صلاحية الموقع.';

  @override
  String get prayerGpsDeniedForever =>
      'صلاحية الموقع مرفوضة بشكل دائم. فعّلها من إعدادات الهاتف.';

  @override
  String get prayerGpsError => 'تعذر تحديد الموقع. يمكنك اختيار المدينة يدوياً.';

  @override
  String get prayerAdjustTitle => 'تعديل الوقت بالدقائق';

  @override
  String get prayerAdjustHint => 'يمكنك زيادة أو إنقاص الوقت بين -30 و +30 دقيقة.';

  @override
  String get prayerMinutesUnit => 'دقيقة';

  @override
  String get prayerResetAdjustments => 'تصفير التعديلات';

  @override
  String get prayerResetAdjustmentsTitle => 'تأكيد تصفير التعديلات';

  @override
  String get prayerResetAdjustmentsMessage =>
      'هل تريد إعادة جميع تعديلات الدقائق إلى الصفر؟';

  @override
  String get prayerAdjustmentsResetDone => 'تمت إعادة جميع الأوقات للوضع الأصلي.';

  @override
  String get prayerAdjustmentChanged => 'تم تعديل الوقت.';

  @override
  String get prayerSearchCity => 'ابحث عن مدينة...';

  @override
  String get prayerTomorrowSuffix => '(غداً)';

  // الموقع العالمي
  @override
  String get locationRequiredTitle => 'لم يتم تحديد موقع بعد';

  @override
  String get locationRequiredMessage =>
      'يرجى تحديد موقعك بالـ GPS أو اختيار مدينة أو إدخال إحداثياتك يدوياً لحساب أوقات الصلاة واتجاه القبلة.';

  @override
  String get locationPickerTitle => 'اختيار الموقع';

  @override
  String get locationTabSaved => 'المحفوظة';

  @override
  String get locationTabCities => 'مدن العالم';

  @override
  String get locationTabManual => 'يدوي';

  @override
  String get locationSavedEmpty => 'لا توجد مواقع محفوظة بعد.';

  @override
  String get locationDeleteTitle => 'حذف الموقع المحفوظ';

  @override
  String get locationDeleteMessage =>
      'هل تريد حذف هذا الموقع من قائمتك المحفوظة؟';

  @override
  String get locationCitiesDbEmpty =>
      'قاعدة مدن العالم غير مبنية في هذه النسخة بعد. يمكنك استخدام GPS أو الإدخال اليدوي.';

  @override
  String get locationCitiesNoResults => 'لا توجد مدن مطابقة لبحثك.';

  @override
  String get locationCitiesLoading => 'جاري تحميل قاعدة المدن...';

  @override
  String get locationManualNameLabel => 'اسم الموقع';

  @override
  String get locationManualLatLabel => 'خط العرض (-90 إلى 90)';

  @override
  String get locationManualLonLabel => 'خط الطول (-180 إلى 180)';

  @override
  String get locationManualTzLabel => 'المنطقة الزمنية';

  @override
  String get locationManualDeviceTz => 'منطقة الجهاز المحلية';

  @override
  String get locationManualValidation =>
      'أدخل اسماً وإحداثيات صحيحة (خط العرض بين -90 و90، وخط الطول بين -180 و180).';

  @override
  String get locationManualSave => 'حفظ واختيار';

  @override
  String get locationOpenSettings => 'الإعدادات';

  @override
  String get gpsRationaleTitle => 'السماح بالوصول إلى الموقع';

  @override
  String get gpsRationaleMessage =>
      'نحتاج إلى موقعك لحساب أوقات الصلاة واتجاه القبلة وضريح الإمام الحسين عليه السلام بدقة بدون إنترنت. تبقى إحداثياتك داخل جهازك فقط.';

  @override
  String get gpsRationaleContinue => 'متابعة';

  @override
  String get gpsRationaleLater => 'ليس الآن';

  @override
  String get gpsWeakSignal =>
      'إشارة GPS ضعيفة أو انتهت المهلة. جرّب في مكان مفتوح أو اختر مدينة يدوياً.';

  @override
  String get gpsWeakSignalWarning =>
      'تنبيه: دقة إشارة GPS منخفضة حالياً، قد تختلف الأوقات أو الزاوية قليلاً.';

  @override
  String get prayerHighLatSeventhRule =>
      'خط عرض مرتفع: تم حساب الفجر والعشاء بقاعدة سُبع الليل لعدم تحقق الزاوية الفلكية في هذا التاريخ.';

  @override
  String get prayerHighLatPolarRule =>
      'منطقة قطبية: تم استخدام قاعدة العرض القطبي التقديرية (مرجع 48°) لعدم شروق أو غروب الشمس فلكياً في هذا التاريخ؛ يُنصح بمراجعة المسجد المحلي أو التعديل اليدوي.';

  // القبلة وضريح الإمام الحسين عليه السلام
  @override
  String get qiblaTabKaaba => 'القبلة';

  @override
  String get qiblaTabShrine => 'ضريح الإمام الحسين';

  @override
  String get qiblaKaabaName => 'الكعبة المشرفة';

  @override
  String get qiblaShrineName => 'ضريح الإمام الحسين عليه السلام';

  @override
  String get qiblaHeadingLabel => 'اتجاه الهاتف';

  @override
  String get qiblaTargetBearingLabel => 'الزاوية المطلوبة';

  @override
  String get qiblaDistanceLabel => 'المسافة التقريبية';

  @override
  String get qiblaKmUnit => 'كم';

  @override
  String get qiblaAligned => 'أنت باتجاه الهدف';

  @override
  String get qiblaTurnRight => 'أدر الهاتف نحو اليمين';

  @override
  String get qiblaTurnLeft => 'أدر الهاتف نحو اليسار';

  @override
  String get qiblaCalibrationTip =>
      'للمعايرة: حرّك الهاتف بشكل رقم 8 في الهواء بعيداً عن المعادن والمغناطيس.';

  @override
  String get qiblaCalibrationWarning =>
      'تنبيه: قد يوجد تشويش مغناطيسي قريب. يُنصح بمعايرة البوصلة الآن.';

  @override
  String get qiblaNoSensorTitle => 'الهاتف بدون حساس بوصلة';

  @override
  String get qiblaNoSensorMessage =>
      'لم يتم العثور على حساس مغناطيسي في هذا الجهاز، لذلك لا يمكن تدوير الإبرة تلقائياً. يمكنك الاعتماد على الزاوية الرقمية أعلاه.';

  @override
  String get qiblaWaitingSensor => 'جاري قراءة حساس البوصلة...';

  @override
  String get qiblaDegreeLabel => '°';

  @override
  String get qiblaAccuracyLabel => 'دقة البوصلة';

  @override
  String get qiblaAccuracyHigh => 'عالية';

  @override
  String get qiblaAccuracyMedium => 'متوسطة';

  @override
  String get qiblaAccuracyLow => 'منخفضة — حرّك الهاتف بشكل 8';

  @override
  String get qiblaDeclinationLabel => 'الانحراف المغناطيسي';

  @override
  String get qiblaChangeLocation => 'تغيير الموقع';

  // حول التطبيق
  @override
  String get aboutSection => 'حول التطبيق';

  @override
  String get aboutDescription =>
      'تطبيق دوحة الولاية يعمل بدون إنترنت لحساب أوقات الصلاة واتجاه القبلة والأقسام النصية.';

  @override
  String get aboutGeoNamesAttribution =>
      'بيانات مدن العالم وأسماؤها العربية ومناطقها الزمنية مأخوذة من GeoNames (geonames.org) بموجب رخصة المشاع الإبداعي CC BY 4.0.';

  // القارئ الموحد (القرآن، الأدعية، الزيارات، الأذكار)
  @override
  String get readerSearchHint => 'ابحث في العنوان أو النص أو المصدر...';

  @override
  String get readerFilterAll => 'الكل';

  @override
  String get readerFilterFavorites => 'المفضلة';

  @override
  String get readerContinueReading => 'متابعة آخر قراءة';

  @override
  String get readerEmptySearch => 'لا توجد نتائج مطابقة للبحث.';

  @override
  String get readerEmptyFavorites => 'لا توجد عناصر محفوظة في المفضلة بعد.';

  @override
  String get readerFontSize => 'حجم خط القارئ';

  @override
  String get readerZoomIn => 'تكبير الخط';

  @override
  String get readerZoomOut => 'تصغير الخط';

  @override
  String get readerCopy => 'نسخ';

  @override
  String get readerCopied => 'تم نسخ النص إلى الحافظة.';

  @override
  String get readerFavorite => 'مفضلة';

  @override
  String get readerFavoriteAdded => 'تمت الإضافة إلى المفضلة.';

  @override
  String get readerFavoriteRemoved => 'تمت الإزالة من المفضلة.';

  @override
  String get readerSourceLabel => 'المصدر';

  @override
  String get readerReviewStatusLabel => 'حالة التدقيق';

  @override
  String get reviewStatusDraft => 'مسودة';

  @override
  String get reviewStatusPending => 'قيد المراجعة';

  @override
  String get reviewStatusVerified => 'مدقق';

  // المرحلة الخامسة: الأدوات الإضافية
  @override
  String get sectionTaqeebat => 'التعقيبات';

  @override
  String get toolsSectionTitle => 'الأدوات والمتابعة';

  // المرحلة السابعة: أقسام المحتوى الإضافية
  @override
  String get librarySectionTitle => 'المكتبة والأدلة';

  @override
  String get sectionNarrations => 'الروايات';

  @override
  String get sectionDeeds => 'الأعمال';

  @override
  String get sectionRakaat => 'عدد الركعات';

  @override
  String get sectionGuide => 'الدليل';

  // تنبيهات الصلاة
  @override
  String get notifTitle => 'تنبيهات الصلاة';

  @override
  String get notifRationaleTitle => 'السماح بتنبيهات الصلاة';

  @override
  String get notifRationaleMessage =>
      'نحتاج إذن الإشعارات والمنبّه لتذكيرك بأوقات الصلاة محلياً بدون إنترنت حتى بعد إعادة تشغيل الهاتف.';

  @override
  String get notifPermissionDenied =>
      'لم يتم منح إذن الإشعارات. يمكنك تفعيله من إعدادات الهاتف.';

  @override
  String get notifSavedMessage => 'تم تحديث جدولة تنبيهات الصلاة.';

  @override
  String get notifNoLocationWarning =>
      'لم يتم تحديد موقع بعد؛ اختر موقعك أولاً لتعمل تنبيهات الصلاة بدقة.';

  @override
  String get notifReminderLabel => 'التذكير قبل الوقت';

  @override
  String get notifReminderOff => 'بدون تذكير';

  @override
  String get notifNote =>
      'تُجدول التنبيهات لـ 7 أيام قادمة وتُحدّث تلقائياً عند فتح التطبيق أو تغيير الموقع أو المنطقة الزمنية.';

  @override
  String get notifExactBody => 'حان الوقت';

  @override
  String get notifReminderBody => 'اقترب الوقت';

  // التقويم الهجري
  @override
  String get hijriTitle => 'التقويم الهجري';

  @override
  String get hijriTodayLabel => 'التاريخ اليوم';

  @override
  String get hijriAdjustLabel => 'تعديل التاريخ الهجري يدوياً (أيام)';

  @override
  String get hijriEventsTitle => 'المناسبات';

  @override
  String get hijriEventsEmpty => 'لا توجد مناسبات مضافة بعد.';

  // متابعة الصلوات والقضاء
  @override
  String get trackerTitle => 'متابعة الصلوات والقضاء';

  @override
  String get trackerStatsTitle => 'إحصائية الأداء';

  @override
  String get trackerLast7Days => 'آخر 7 أيام';

  @override
  String get trackerLast30Days => 'آخر 30 يوماً';

  @override
  String get trackerTodayTitle => 'صلوات اليوم';

  @override
  String get trackerQadaTitle => 'عداد القضاء';

  @override
  String get trackerResetQadaButton => 'تصفير القضاء';

  @override
  String get trackerResetQadaTitle => 'تأكيد تصفير القضاء';

  @override
  String get trackerResetQadaMessage =>
      'هل تريد إعادة جميع عدادات القضاء إلى الصفر؟';

  // الختمات
  @override
  String get khatmahTitle => 'التعقيبات والختمات';

  @override
  String get khatmahProgressTitle => 'تقدم الختمة';

  @override
  String get khatmahCompletedMessage => 'تم إتمام جميع الأجزاء.';

  @override
  String get khatmahResetButton => 'بدء ختمة جديدة';

  @override
  String get khatmahResetTitle => 'تأكيد إعادة الضبط';

  @override
  String get khatmahResetMessage => 'هل تريد مسح تقدم الختمة الحالي والبدء من جديد؟';

  // البحث الشامل والمفضلة الموحدة
  @override
  String get globalSearchTitle => 'البحث الشامل والمفضلة';

  @override
  String get globalSearchHint => 'ابحث في جميع الأقسام...';

  @override
  String get unifiedFavoritesTab => 'المفضلة الموحدة';

  // النسخ الاحتياطي
  @override
  String get backupSection => 'النسخ الاحتياطي';

  @override
  String get backupExportButton => 'تصدير ملف';

  @override
  String get backupImportButton => 'استيراد ملف';

  @override
  String get backupExportDone => 'تم تصدير النسخة الاحتياطية بنجاح.';

  @override
  String get backupExportCancelled => 'لم يتم حفظ الملف.';

  @override
  String get backupInvalidFile =>
      'الملف المختار غير صالح أو تالف. لم يتم تغيير بياناتك.';

  @override
  String get backupImportConfirmTitle => 'تأكيد الاستيراد والاستبدال';

  @override
  String get backupImportConfirmMessage =>
      'تم فحص الملف بنجاح. هل تريد استبدال بياناتك الحالية بالبيانات المستوردة؟';

  @override
  String get backupImportDone => 'تم استيراد النسخة الاحتياطية بنجاح.';

  // شاشة الترحيب
  @override
  String get welcomeSkip => 'تخطي';

  @override
  String get welcomeNext => 'التالي';

  @override
  String get welcomeStart => 'ابدأ';

  @override
  String get welcomeReplayButton => 'عرض شاشة الترحيب';

  @override
  String get welcomeSlide1Title => 'أوقات الصلاة والقبلة بدقة';

  @override
  String get welcomeSlide1Body =>
      'يعمل التطبيق بدون إنترنت لحساب أوقات الصلاة واتجاه القبلة وضريح الإمام الحسين عليه السلام.';

  @override
  String get welcomeSlide2Title => 'قارئ موحد وأدوات متابعة';

  @override
  String get welcomeSlide2Body =>
      'بحث عربي ذكي، مفضلة موحدة، متابعة الصلوات والقضاء، وتتبع الختمات والتقويم الهجري.';

  @override
  String get welcomeSlide3Title => 'خصوصيتك داخل جهازك';

  @override
  String get welcomeSlide3Body =>
      'تبقى جميع بياناتك وموقعك وإعداداتك محفوظة محلياً على هاتفك مع إمكانية النسخ الاحتياطي.';

  // القرآن الكريم (مشروع تنزيل)
  @override
  String get quranSearchHint => 'ابحث باسم السورة أو رقمها أو نص الآيات...';

  @override
  String get quranAyahSearchHint => 'ابحث داخل آيات السورة...';

  @override
  String get quranAyahCountLabel => 'آية';

  @override
  String get quranMatchesLabel => 'نتيجة مطابقة';

  @override
  String get quranSurahEmptyFavorites => 'لا توجد سور محفوظة في المفضلة بعد.';

  @override
  String get quranFileMissingMessage =>
      'ملف القرآن (assets/data/quran-uthmani.txt) غير متوفر حالياً في هذه النسخة.';

  @override
  String get quranCopyAyah => 'نسخ الآية';

  @override
  String get quranTanzilLinkCopied => 'تم نسخ رابط تنزيل إلى الحافظة.';

  @override
  String get aboutSourcesTitle => 'المصادر';

  @override
  String get aboutQuranSourceShort => 'نص القرآن: tanzil.net';

  @override
  String get aboutSurahNamesFontAttribution =>
      'خط أسماء السور: خط الغريب، الخطاط علي مشرف، تطوير عبودي عمار (للاستخدام غير التجاري).';

  @override
  String get aboutVersionLabel => 'الإصدار';

  @override
  String get aboutLicensesButton => 'تراخيص الخطوط والمكتبات';

  @override
  String get quranTabSurahs => 'السور';

  @override
  String get quranTabJuz => 'الأجزاء';

  @override
  String get quranTabFavorites => 'المفضلة';

  @override
  String get quranJuzLabel => 'الجزء';

  @override
  String get quranMakki => 'مكية';

  @override
  String get quranMadani => 'مدنية';

  @override
  String get quranMetadataMissing =>
      'لعرض الأجزاء ومكان النزول أضف ملف تنزيل (assets/data/quran-data.xml).';

  @override
  String get quranPreviousSurah => 'السورة السابقة';

  @override
  String get quranNextSurah => 'السورة التالية';

  @override
  String get quranContinueReading => 'تابع القراءة';

  @override
  String get quranBookmarkAyah => 'حفظ الآية';

  @override
  String get quranBookmarkAdded => 'تم حفظ الآية في المفضلة.';

  @override
  String get quranBookmarkRemoved => 'تمت إزالة الآية من المفضلة.';

  @override
  String get quranAyahEmptyFavorites => 'لا توجد آيات محفوظة في المفضلة بعد.';

  @override
  String get quranAyahLabel => 'آية';

  @override
  String get quranSearchResultsLabel => 'نتائج البحث في الآيات';

  @override
  String get quranHizbLabel => 'الحزب';

  @override
  String get quranPageLabel => 'ص';

  @override
  String get quranSajdaObligatory => 'سجدة واجبة';

  @override
  String get quranSajdaRecommended => 'سجدة مستحبة';

  @override
  String get quranSajdaObligatoryAlert => 'آية سجدة واجبة';

  @override
  String get quranPrayerPairNote =>
      'تنبيه: في الصلاة الواجبة، الضحى والشرح سورة واحدة، وكذلك الفيل وقريش.';

  @override
  String get quranTabHizbs => 'الأحزاب';

  @override
  String get quranJumpToPage => 'الانتقال إلى صفحة';

  @override
  String get quranJumpToAyah => 'الانتقال إلى آية';

  @override
  String get quranJumpButton => 'انتقال';

  @override
  String get quranPageNumberHint => 'رقم الصفحة (1 - 604)';

  @override
  String get quranInvalidPage => 'أدخل رقم صفحة صحيحاً.';

  @override
  String get quranInvalidAyah => 'أدخل رقم آية صحيحاً ضمن هذه السورة.';

  @override
  String get quranShareAyah => 'مشاركة الآية';

  @override
  String get quranAyahCopiedWithRef => 'تم نسخ الآية مع اسم السورة ورقمها.';

  @override
  String get quranAyahReadyToShare =>
      'تم نسخ الآية مع اسم السورة ورقمها للمشاركة.';

  @override
  String get quranNightMode => 'الوضع الليلي';

  @override
  String get quranKhatmahLabel => 'الختمة';

  @override
  String get quranDisplaySettings => 'إعدادات القراءة';

  @override
  String get quranReadingModeLabel => 'وضع القراءة';

  @override
  String get quranModeAyahByAyah => 'آية آية';

  @override
  String get quranModeContinuousPages => 'صفحات متصلة';

  @override
  String get quranBackgroundLabel => 'لون الخلفية';

  @override
  String get quranBgLight => 'فاتح';

  @override
  String get quranBgDark => 'داكن';

  @override
  String get quranBgSepia => 'ورقي';

  @override
  String get quranLineSpacingLabel => 'تباعد الأسطر';

  @override
  String get quranPageWord => 'صفحة';

  @override
  String get quranPersonalNote => 'ملاحظة شخصية';

  @override
  String get quranNoteHint => 'اكتب ملاحظتك الخاصة على هذه الآية...';

  @override
  String get quranNoteSaved => 'تم حفظ الملاحظة.';

  @override
  String get quranNoteDeleted => 'تم حذف الملاحظة.';

  @override
  String get quranDeleteNote => 'حذف';

  @override
  String get quranAutoScroll => 'تمرير تلقائي';

  @override
  String get quranAutoScrollStart => 'تشغيل التمرير التلقائي';

  @override
  String get quranAutoScrollPause => 'إيقاف مؤقت';

  @override
  String get quranAutoScrollSpeed => 'السرعة';

  @override
  String get quranWirdAndStats => 'الورد اليومي والإحصائيات';

  @override
  String get quranDailyWird => 'الورد اليومي';

  @override
  String get quranDailyGoalPages => 'الهدف اليومي';

  @override
  String get quranPagesUnit => 'صفحة';

  @override
  String get quranWirdReminder => 'تذكير يومي بالورد';

  @override
  String get quranWirdReminderTime => 'وقت التذكير';

  @override
  String get quranWirdReminderBody => 'حان موعد وردك اليومي من القرآن الكريم';

  @override
  String get quranStatsTitle => 'إحصائيات القراءة';

  @override
  String get quranStatsTodayPages => 'صفحات اليوم';

  @override
  String get quranStatsTotalPages => 'إجمالي الصفحات';

  @override
  String get quranStatsTotalTime => 'مدة القراءة';

  @override
  String get quranStatsStreakDays => 'أيام متتالية';

  @override
  String get quranStatsSavedNotes => 'الملاحظات الشخصية';

  @override
  String get quranStatsLast7Days => 'آخر 7 أيام';

  @override
  String get quranStatsMinutesShort => 'د';

  @override
  String get quranStatsHoursShort => 'س';

  @override
  String get quranStatsDaysUnit => 'يوم';

  @override
  String get quranDailyAyah => 'آية اليوم';

  @override
  String get quranShareAyahImage => 'مشاركة الآية كصورة';

  @override
  String get quranQuickJumpTitle => 'الانتقال السريع';

  @override
  String get quranJumpModePage => 'صفحة';

  @override
  String get quranJumpModeSurahAyah => 'سورة وآية';

  @override
  String get quranJumpModeJuz => 'جزء';

  @override
  String get quranJumpModeHizb => 'حزب';

  @override
  String get quranSurahNumberHint => 'رقم السورة (1–114)';

  @override
  String get quranAyahNumberOptionalHint => 'رقم الآية (اختياري، الافتراضي 1)';

  @override
  String get quranJuzNumberHint => 'رقم الجزء (1–30)';

  @override
  String get quranHizbNumberHint => 'رقم الحزب (1–60)';

  @override
  String get quranInvalidSurah => 'أدخل رقم سورة صحيحاً من 1 إلى 114.';

  @override
  String get quranInvalidJuz => 'أدخل رقم جزء صحيحاً من 1 إلى 30.';

  @override
  String get quranInvalidHizb => 'أدخل رقم حزب صحيحاً من 1 إلى 60.';

  @override
  String get quranFoldersAll => 'الكل';

  @override
  String get quranFoldersUnfiled => 'غير مصنف';

  @override
  String get quranFolderNew => 'مجلد جديد';

  @override
  String get quranFolderNameHint => 'اسم المجلد';

  @override
  String get quranFolderDelete => 'حذف المجلد';

  @override
  String get quranFolderAssign => 'تنظيم في مجلدات';

  @override
  String get quranFolderEmpty => 'لا توجد عناصر في هذا المجلد.';

  @override
  String get quranFolderCreate => 'إنشاء';

  @override
  String get quranFolderDeleteHint => 'سيُحذف المجلد فقط وتبقى المفضلة محفوظة.';

  @override
  String get quranAyahMenuSelectMultiple => 'تحديد عدة آيات';

  @override
  String get quranAyahMenuRemoveBookmark => 'إزالة العلامة المرجعية';

  @override
  String get quranAyahMenuCustomize => 'تخصيص';

  @override
  String get quranAyahMenuCustomizeTitle => 'تخصيص قائمة الآية';

  @override
  String get quranAyahMenuKeepOneHint => 'اختر خياراً واحداً على الأقل.';

  @override
  String get quranSelectedAyahsLabel => 'المحدد';

  @override
  String get quranCopySelected => 'نسخ المحدد';

  @override
  String get quranShareSelected => 'مشاركة المحدد';

  @override
  String get quranMemoMode => 'وضع الحفظ';

  @override
  String get quranMemoHideAyahs => 'إخفاء الآيات للمراجعة';

  @override
  String get quranMemoTapToReveal => 'اضغط لكشف الآية';

  @override
  String get quranMemoRevealAll => 'كشف الكل';

  @override
  String get quranMemoHideAll => 'إخفاء الكل';

  @override
  String get quranMemoRepeatLabel => 'التكرار';

  @override
  String get quranMemoCompleteRound => 'إتمام دورة';

  @override
  String get quranMemoRoundDone => 'اكتمل عدد مرات المراجعة المحدد.';

  @override
  String get quranMemoResetRounds => 'إعادة العداد';

  @override
  String get quranMarkJuzRead => 'تحديد الجزء مقروءاً';

  @override
  String get quranMemoExit => 'إغلاق وضع الحفظ';

  @override
  String get khatmahDefaultName => 'الختمة الأساسية';

  @override
  String get khatmahNew => 'ختمة جديدة';

  @override
  String get khatmahRename => 'تعديل الختمة';

  @override
  String get khatmahDelete => 'حذف الختمة';

  @override
  String get khatmahDeleteTitle => 'حذف هذه الختمة؟';

  @override
  String get khatmahDeleteMessage =>
      'سيُحذف تقدم هذه الختمة فقط دون التأثير على باقي الختمات.';

  @override
  String get khatmahNameHint => 'اسم الختمة';

  @override
  String get khatmahTargetDaysLabel => 'الهدف (أيام)';

  @override
  String get khatmahSave => 'حفظ';

  @override
  String get khatmahCreate => 'إنشاء';

  @override
  String get quranStatsPeriodWeekly => 'أسبوعي';

  @override
  String get quranStatsPeriodMonthly => 'شهري';

  @override
  String get quranStatsPeriodAllTime => 'كلي';

  @override
  String get quranStatsAyahsLabel => 'آيات مقروءة';

  @override
  String get quranStatsActiveDays => 'أيام نشطة';

  @override
  String get quranStatsCompletedSurahs => 'السور المكتملة';

  @override
  String get quranStatsNoCompletedSurahs => 'لم تكتمل سورة بعد.';

  @override
  String get aboutRecitationAttribution =>
      'التلاوة: محمد صديق المنشاوي (مرتل)، عبد الباسط عبد الصمد (مرتل) - المصدر: Quran Foundation';

  @override
  String get quranRecitationTitle => 'التلاوة الصوتية';

  @override
  String get quranRecitationPlay => 'تشغيل';

  @override
  String get quranRecitationPause => 'إيقاف مؤقت';

  @override
  String get quranRecitationPrevSurah => 'السورة السابقة';

  @override
  String get quranRecitationNextSurah => 'السورة التالية';

  @override
  String get quranRecitationRetry => 'إعادة المحاولة';

  @override
  String get quranRecitationLoading => 'جاري تحميل التلاوة...';

  @override
  String get quranRecitationNoSource => 'غير مفعّل (لا يوجد مصدر مرخّص)';

  @override
  String get quranRecitationDisabledMessage =>
      'التلاوة غير مفعّلة حالياً حتى تتم إضافة مصدر صوتي مرخّص ومعتمد.';

  @override
  String get quranRecitationErrorNoSource =>
      'تعذّر جلب رابط التلاوة لهذه السورة حالياً.';

  @override
  String get quranRecitationErrorNetwork =>
      'لا يوجد اتصال بالإنترنت أو تعذّر الوصول إلى خدمة التلاوة. تحقق من الاتصال ثم أعد المحاولة.';

  @override
  String get quranRecitationErrorInvalidUrl =>
      'رابط الصوت المستلم غير صالح أو غير آمن.';

  @override
  String get quranRecitationErrorUnknown =>
      'تعذّر تشغيل التلاوة حالياً. حاول مرة أخرى.';

  @override
  String get quranRecitationReciterLabel => 'القارئ';

  @override
  String get quranRecitationReciterAbdulBasit => 'عبد الباسط';

  @override
  String get quranRecitationReciterMinshawi => 'المنشاوي';
}
