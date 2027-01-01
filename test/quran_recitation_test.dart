import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_background.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_contracts.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_controller.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_sheet.dart';
import 'package:dawhat_alwilayah/features/settings/settings_controller.dart';
import 'package:dawhat_alwilayah/features/settings/settings_screen.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, String> values = <String, String>{};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = value.toString();
  }

  @override
  String? value(String name) => values[name.toLowerCase()];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse({
    required this.statusCode,
    required this.body,
  });

  @override
  final int statusCode;

  final String body;
  bool drained = false;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(utf8.encode(body)).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Future<E> drain<E>([E? futureValue]) async {
    drained = true;
    return futureValue as E;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest(this._responseBuilder);

  final Future<HttpClientResponse> Function(_FakeHttpClientRequest request)
      _responseBuilder;

  @override
  final _FakeHttpHeaders headers = _FakeHttpHeaders();

  @override
  int contentLength = -1;

  final List<int> writtenBytes = <int>[];

  @override
  void add(List<int> data) {
    writtenBytes.addAll(data);
  }

  @override
  Future<HttpClientResponse> close() => _responseBuilder(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this._handler);

  final Future<HttpClientResponse> Function(
    Uri uri,
    _FakeHttpClientRequest request,
  ) _handler;

  @override
  Duration? connectionTimeout;

  bool closed = false;
  Uri? lastUri;
  _FakeHttpClientRequest? lastRequest;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    lastUri = url;
    final req = _FakeHttpClientRequest((r) => _handler(url, r));
    lastRequest = req;
    return req;
  }

  @override
  void close({bool force = false}) {
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRecitationSource implements QuranRecitationSource {
  _FakeRecitationSource({
    this.urlForSurah,
  });

  final Future<String> Function(int surahNumber)? urlForSurah;
  RecitationException? get errorOnResolve => null;
  final bool enabled = true;
  int resolveCalls = 0;

  @override
  RecitationSourceInfo get info => RecitationSourceInfo(
        id: 'fake_source',
        name: QuranFoundationRecitationSource.attributionText,
        isEnabled: enabled,
      );

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    resolveCalls++;
    final error = errorOnResolve;
    if (error != null) {
      throw error;
    }
    if (urlForSurah != null) {
      return urlForSurah!(surahNumber);
    }
    return 'https://audio.example.com/surah/$surahNumber.mp3';
  }
}

class _FakeAudioEngine implements QuranAudioEngine {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();

  String? lastPlayedUrl;
  Duration? lastSeek;
  double lastVolume = 1.0;
  int playUrlCalls = 0;
  int resumeCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;
  int disposeCalls = 0;
  Object? errorOnPlayUrl;

  void emitPosition(Duration d) => _positionController.add(d);
  void emitDuration(Duration d) => _durationController.add(d);
  void emitComplete() => _completeController.add(null);

  @override
  Future<void> playUrl(String httpsUrl) async {
    playUrlCalls++;
    if (errorOnPlayUrl != null) {
      throw errorOnPlayUrl!;
    }
    final validated = validateHttpsAudioUrl(httpsUrl);
    if (validated == null) {
      throw const RecitationException(RecitationErrorKind.invalidAudioUrl);
    }
    lastPlayedUrl = validated;
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
  }

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
  }

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Stream<Duration> get onDurationChanged => _durationController.stream;

  @override
  Stream<void> get onComplete => _completeController.stream;

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await _positionController.close();
    await _durationController.close();
    await _completeController.close();
  }
}

Widget _wrapRtl(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: theme ?? AppTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('validateHttpsAudioUrl', () {
    test('يقبل روابط https الصالحة فقط ويرفض http وغيرها', () {
      expect(
        validateHttpsAudioUrl('https://cdn.example.com/audio/1.mp3'),
        'https://cdn.example.com/audio/1.mp3',
      );
      expect(validateHttpsAudioUrl('http://cdn.example.com/audio/1.mp3'), isNull);
      expect(validateHttpsAudioUrl('file:///tmp/1.mp3'), isNull);
      expect(validateHttpsAudioUrl('https://user:pass@cdn.example.com/1.mp3'),
          isNull);
      expect(validateHttpsAudioUrl('https://cdn.example.com/with space.mp3'),
          isNull);
      expect(validateHttpsAudioUrl(''), isNull);
      expect(validateHttpsAudioUrl(null), isNull);
      expect(validateHttpsAudioUrl(123), isNull);
    });
  });

  group('QuranFoundationRecitationSource', () {
    test('يرسل POST بالعنوان والترويسات والجسم الصحيح ويعيد رابط https', () async {
      late _FakeHttpClient client;
      final source = QuranFoundationRecitationSource(
        httpClientFactory: () {
          client = _FakeHttpClient((uri, req) async {
            return _FakeHttpClientResponse(
              statusCode: 200,
              body: jsonEncode(<String, String>{
                'audio_url': 'https://audio.qurancdn.com/abdulbasit/112.mp3',
              }),
            );
          });
          return client;
        },
      );

      final url = await source.resolveAudioUrl(112);

      expect(url, 'https://audio.qurancdn.com/abdulbasit/112.mp3');
      expect(
        client.lastUri.toString(),
        QuranFoundationRecitationSource.defaultEndpoint,
      );
      expect(
        client.lastRequest?.headers.value('apikey'),
        QuranFoundationRecitationSource.defaultApiKey,
      );
      expect(
        client.lastRequest?.headers.value(HttpHeaders.contentTypeHeader),
        'application/json',
      );
      expect(
        jsonDecode(utf8.decode(client.lastRequest!.writtenBytes)),
        <String, int>{'chapter': 112},
      );
      expect(client.closed, isTrue);
    });

    test('يرفض رابط http غير الآمن بخطأ invalidAudioUrl', () async {
      final source = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          return _FakeHttpClientResponse(
            statusCode: 200,
            body: jsonEncode(<String, String>{
              'audio_url': 'http://insecure.example.com/1.mp3',
            }),
          );
        }),
      );

      expect(
        () => source.resolveAudioUrl(1),
        throwsA(
          isA<RecitationException>().having(
            (e) => e.kind,
            'kind',
            RecitationErrorKind.invalidAudioUrl,
          ),
        ),
      );
    });

    test('يحوّل أخطاء الشبكة والاستجابة غير الناجحة وJSON غير الصالح', () async {
      final networkSource = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          throw const SocketException('No internet');
        }),
      );
      await expectLater(
        networkSource.resolveAudioUrl(1),
        throwsA(
          isA<RecitationException>().having(
            (e) => e.kind,
            'kind',
            RecitationErrorKind.networkUnavailable,
          ),
        ),
      );

      final serverErrorSource = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          return _FakeHttpClientResponse(statusCode: 502, body: 'bad gateway');
        }),
      );
      await expectLater(
        serverErrorSource.resolveAudioUrl(1),
        throwsA(
          isA<RecitationException>().having(
            (e) => e.kind,
            'kind',
            RecitationErrorKind.sourceUnavailable,
          ),
        ),
      );

      final badJsonSource = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          return _FakeHttpClientResponse(statusCode: 200, body: '{broken');
        }),
      );
      await expectLater(
        badJsonSource.resolveAudioUrl(1),
        throwsA(
          isA<RecitationException>().having(
            (e) => e.kind,
            'kind',
            RecitationErrorKind.sourceUnavailable,
          ),
        ),
      );
    });
  });

  group('QuranRecitationController', () {
    test('المصدر المعطل يُظهر sourceUnavailable ولا يشغّل الصوت', () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: const DisabledRecitationSource(),
        engine: engine,
      );
      addTearDown(controller.dispose);

      await controller.play();

      expect(controller.playback.status, RecitationPlaybackStatus.error);
      expect(
        controller.playback.errorKind,
        RecitationErrorKind.sourceUnavailable,
      );
      expect(engine.playUrlCalls, 0);
    });

    test('تشغيل وإيقاف مؤقت واستئناف وتقديم وإيقاف كامل', () async {
      final source = _FakeRecitationSource();
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/surah/1.mp3');
      expect(source.resolveCalls, 1);

      engine.emitDuration(const Duration(minutes: 2));
      engine.emitPosition(const Duration(seconds: 30));
      await Future<void>.delayed(Duration.zero);
      expect(controller.playback.duration, const Duration(minutes: 2));
      expect(controller.playback.position, const Duration(seconds: 30));

      await controller.seek(const Duration(minutes: 5));
      expect(controller.playback.position, const Duration(minutes: 2));
      expect(engine.lastSeek, const Duration(minutes: 2));

      await controller.pause();
      expect(controller.playback.status, RecitationPlaybackStatus.paused);
      expect(engine.pauseCalls, 1);

      await controller.play();
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(engine.resumeCalls, 1);
      expect(source.resolveCalls, 1);

      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      expect(controller.playback.status, RecitationPlaybackStatus.idle);
      expect(controller.playback.position, Duration.zero);

      await controller.stop();
      expect(engine.stopCalls, greaterThanOrEqualTo(1));
    });

    test('التبديل بين السور يلتزم بالحدود 1..114 ويستدعي onChangeSurah', () async {
      final source = _FakeRecitationSource();
      final engine = _FakeAudioEngine();
      final switched = <int>[];
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
        onChangeSurah: (n) async {
          switched.add(n);
          return n == 2 ? 'البقرة' : 'الناس';
        },
      );
      addTearDown(controller.dispose);

      expect(controller.canGoPrevious, isFalse);
      expect(controller.canGoNext, isTrue);

      await controller.previousSurah();
      expect(controller.surahNumber, 1);
      expect(switched, isEmpty);

      await controller.nextSurah();
      expect(controller.surahNumber, 2);
      expect(controller.surahName, 'البقرة');
      expect(switched, <int>[2]);
      expect(controller.playback.status, RecitationPlaybackStatus.playing);

      await controller.switchSurah(114, surahName: 'الناس');
      expect(controller.canGoNext, isFalse);
      expect(controller.canGoPrevious, isTrue);
      expect(controller.playback.status, RecitationPlaybackStatus.idle);

      await controller.nextSurah();
      expect(controller.surahNumber, 114);
    });

    test('يتجاهل رد جلب قديم بعد تغيير السورة أو إغلاق المتحكم', () async {
      final firstCompleter = Completer<String>();
      final source = _FakeRecitationSource(
        urlForSurah: (surah) {
          if (surah == 1) {
            return firstCompleter.future;
          }
          return Future<String>.value('https://audio.example.com/surah/$surah.mp3');
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
      );
      addTearDown(controller.dispose);

      final playFuture = controller.play();
      await controller.switchSurah(2, surahName: 'البقرة', autoPlay: true);

      firstCompleter.complete('https://audio.example.com/surah/1.mp3');
      await playFuture;

      expect(controller.surahNumber, 2);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/surah/2.mp3');
    });

    test('إعادة المحاولة تجلب رابطاً جديداً بعد فشل الاتصال', () async {
      var fail = true;
      final resolvedSurahs = <int>[];
      final source = _FakeRecitationSource(
        urlForSurah: (surah) async {
          resolvedSurahs.add(surah);
          if (fail) {
            throw const RecitationException(
              RecitationErrorKind.networkUnavailable,
            );
          }
          return 'https://audio.example.com/surah/$surah.mp3';
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(controller.playback.status, RecitationPlaybackStatus.error);
      expect(
        controller.playback.errorKind,
        RecitationErrorKind.networkUnavailable,
      );
      expect(resolvedSurahs, const <int>[112]);

      fail = false;
      await controller.retry();
      await Future<void>.delayed(Duration.zero);
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      // السورة 112: محاولة فاشلة + إعادة محاولة ناجحة؛ السورة 113: جلب مسبق واحد لكون autoAdvance مفعّلاً.
      expect(resolvedSurahs.where((s) => s == 112).length, 2);
      expect(resolvedSurahs.where((s) => s == 113).length, 1);
      expect(resolvedSurahs, const <int>[112, 112, 113]);
      expect(source.resolveCalls, 3);
    });

    test('dispose يتخلص من محرّك الصوت', () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(),
        engine: engine,
      );

      controller.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(engine.disposeCalls, 1);
    });

    test('ينتقل تلقائياً للسورة التالية عند انتهاء الحالية ويتوقف عند 114',
        () async {
      final source = _FakeRecitationSource();
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(controller.surahNumber, 1);

      // محاكاة إغلاق شاشة القراءة بفصل مزامنة الشاشة: يستمر التشغيل والانتقال التلقائي.
      controller.attachScreenSurahSync(null);
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.surahNumber, 2);
      expect(controller.surahName, 'البقرة');
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/surah/2.mp3');

      await controller.switchSurah(114, surahName: 'الناس', autoPlay: true);
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      expect(controller.surahNumber, 114);
      expect(controller.playback.status, RecitationPlaybackStatus.idle);
      expect(controller.playback.position, Duration.zero);
    });

    test('يوقف مؤقتاً عند نزع السماعة ولا يستأنف تلقائياً', () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(),
        engine: engine,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(controller.playback.status, RecitationPlaybackStatus.playing);

      await controller.handleBecomingNoisy();
      expect(controller.playback.status, RecitationPlaybackStatus.paused);

      // حتى لو انتهت مقاطعة لاحقة لا يُستأنف التشغيل بعد نزع السماعة.
      await controller.handleAudioInterruption(begin: false, duck: false);
      expect(controller.playback.status, RecitationPlaybackStatus.paused);
    });

    test('يتعامل مع مقاطعة المكالمات وخفض الصوت (duck) بشكل صحيح', () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(),
        engine: engine,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(engine.lastVolume, 1.0);

      await controller.handleAudioInterruption(begin: true, duck: true);
      expect(engine.lastVolume, 0.35);
      await controller.handleAudioInterruption(begin: false, duck: true);
      expect(engine.lastVolume, 1.0);

      await controller.handleAudioInterruption(begin: true, duck: false);
      expect(controller.playback.status, RecitationPlaybackStatus.paused);
      await controller.handleAudioInterruption(begin: false, duck: false);
      expect(controller.playback.status, RecitationPlaybackStatus.playing);

      // إذا أوقف المستخدم يدوياً أثناء المكالمة فلا يُستأنف تلقائياً بعدها.
      await controller.handleAudioInterruption(begin: true, duck: false);
      await controller.pause();
      await controller.handleAudioInterruption(begin: false, duck: false);
      expect(controller.playback.status, RecitationPlaybackStatus.paused);
    });
  });

  group('RecitationPlayerSheet', () {
    testWidgets(
        'يعرض اسم القارئ والمصدر وعناصر التحكم الأساسية فقط بدون سرعة أو تنزيل أو تكرار',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: _FakeRecitationSource(),
        engine: _FakeAudioEngine(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapRtl(RecitationPlayerSheet(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text('سورة الإخلاص'), findsOneWidget);
      expect(
        find.text(QuranFoundationRecitationSource.attributionText),
        findsOneWidget,
      );
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('السورة السابقة'), findsOneWidget);
      expect(find.text('السورة التالية'), findsOneWidget);

      // التأكد من حذف عناصر السرعة والتنزيل والتكرار.
      expect(find.text('السرعة'), findsNothing);
      expect(find.text('تنزيل السورة'), findsNothing);
      expect(find.text('التكرار'), findsNothing);
      expect(find.text('مقطع'), findsNothing);
      expect(find.text('فحص الملف'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('يعرض رسالة خطأ واضحة وزر إعادة المحاولة عند انقطاع الإنترنت',
        (WidgetTester tester) async {
      var fail = true;
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(
          urlForSurah: (n) async {
            if (fail) {
              throw const RecitationException(
                RecitationErrorKind.networkUnavailable,
              );
            }
            return 'https://audio.example.com/surah/$n.mp3';
          },
        ),
        engine: _FakeAudioEngine(),
      );
      addTearDown(controller.dispose);

      await controller.play();

      await tester.pumpWidget(
        _wrapRtl(RecitationPlayerSheet(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'لا يوجد اتصال بالإنترنت أو تعذّر الوصول إلى خدمة التلاوة. تحقق من الاتصال ثم أعد المحاولة.',
        ),
        findsOneWidget,
      );
      final retryButton = find.text('إعادة المحاولة');
      expect(retryButton, findsOneWidget);

      fail = false;
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(find.text('إعادة المحاولة'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsScreen About', () {
    testWidgets('يعرض إسناد التلاوة ورقم الإصدار 0.2.0+47 في عن التطبيق',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final settings = SettingsController();
      await settings.load();

      await tester.pumpWidget(
        _wrapRtl(SettingsScreen(controller: settings)),
      );
      await tester.pumpAndSettle();

      final attribution = find.textContaining(
        QuranFoundationRecitationSource.attributionText,
      );
      await tester.scrollUntilVisible(attribution, 300);
      await tester.pumpAndSettle();

      expect(attribution, findsOneWidget);
      expect(find.textContaining('0.2.0+47'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('QuranRecitationAudioHandler', () {
    test('يرسل mediaItem مع المدة و playbackState بالأزرار وشريط التقدم عند التشغيل',
        () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(),
        engine: engine,
        autoAdvance: false,
      );
      final handler = QuranRecitationAudioHandler(controller);
      addTearDown(() {
        handler.detach();
        controller.dispose();
      });

      expect(
        QuranRecitationService.notificationIconResource,
        'drawable/ic_stat_recitation',
      );
      expect(handler.mediaItem.value?.title, 'سورة الفاتحة');
      expect(
        handler.mediaItem.value?.artist,
        QuranFoundationRecitationSource.reciterShortName,
      );
      expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
      expect(handler.playbackState.value.speed, 0.0);

      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.ready,
      );
      expect(handler.playbackState.value.speed, 1.0);
      expect(
        handler.playbackState.value.controls.map((c) => c.action).toList(),
        const <MediaAction>[
          MediaAction.skipToPrevious,
          MediaAction.pause,
          MediaAction.skipToNext,
          MediaAction.stop,
        ],
      );
      expect(
        handler.playbackState.value.androidCompactActionIndices,
        const <int>[0, 1, 2],
      );
      expect(
        handler.playbackState.value.systemActions.contains(MediaAction.seek),
        isTrue,
      );

      engine.emitDuration(const Duration(minutes: 1, seconds: 30));
      await Future<void>.delayed(Duration.zero);
      expect(
        handler.mediaItem.value?.duration,
        const Duration(minutes: 1, seconds: 30),
      );

      await handler.seek(const Duration(seconds: 45));
      expect(
        handler.playbackState.value.updatePosition,
        const Duration(seconds: 45),
      );

      await handler.pause();
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.playbackState.value.speed, 0.0);
      expect(
        handler.playbackState.value.controls.map((c) => c.action).toList(),
        const <MediaAction>[
          MediaAction.skipToPrevious,
          MediaAction.play,
          MediaAction.skipToNext,
          MediaAction.stop,
        ],
      );

      await handler.stop();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
      expect(handler.playbackState.value.playing, isFalse);
    });

    test('يتجنب إغراق playbackState بتحديثات الموضع الصغيرة ويرسل عند القفز فقط',
        () async {
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: _FakeRecitationSource(),
        engine: engine,
        autoAdvance: false,
      );
      final handler = QuranRecitationAudioHandler(controller);
      final states = <PlaybackState>[];
      final sub = handler.playbackState.listen(states.add);
      addTearDown(() async {
        await sub.cancel();
        handler.detach();
        controller.dispose();
      });

      await handler.play();
      engine.emitDuration(const Duration(minutes: 5));
      await Future<void>.delayed(Duration.zero);
      states.clear();

      // الانتقال الأول من صفر يُرسل، ثم تحديثات صغيرة متتالية لا تُغرق القناة.
      engine.emitPosition(const Duration(milliseconds: 200));
      await Future<void>.delayed(Duration.zero);
      expect(states.length, 1);

      engine.emitPosition(const Duration(milliseconds: 400));
      engine.emitPosition(const Duration(milliseconds: 600));
      await Future<void>.delayed(Duration.zero);
      expect(states.length, 1);

      // قفز كبير في الموضع يُرسل فوراً.
      engine.emitPosition(const Duration(seconds: 20));
      await Future<void>.delayed(Duration.zero);
      expect(states.length, 2);
      expect(states.last.updatePosition, const Duration(seconds: 20));
    });

    test('التبديل بين السور لا يمر بـ idle ويُبقي loading فعّالاً ولا ينتظر مزامنة الشاشة',
        () async {
      final secondUrlCompleter = Completer<String>();
      final syncCompleter = Completer<String?>();
      final source = _FakeRecitationSource(
        urlForSurah: (surah) {
          if (surah == 2) {
            return secondUrlCompleter.future;
          }
          return Future<String>.value('https://audio.example.com/surah/$surah.mp3');
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
        autoAdvance: false,
        onChangeSurah: (_) => syncCompleter.future,
      );
      final handler = QuranRecitationAudioHandler(controller);
      final emittedStates = <AudioProcessingState>[];
      final sub = handler.playbackState.listen((s) {
        emittedStates.add(s.processingState);
      });
      addTearDown(() async {
        await sub.cancel();
        handler.detach();
        controller.dispose();
        if (!syncCompleter.isCompleted) {
          syncCompleter.complete(null);
        }
        if (!secondUrlCompleter.isCompleted) {
          secondUrlCompleter.complete('https://audio.example.com/surah/2.mp3');
        }
      });

      await handler.play();
      await Future<void>.delayed(Duration.zero);
      emittedStates.clear();

      // رغم تعلّق مزامنة الشاشة ورابط السورة التالية، يدخل loading فوراً دون idle.
      final nextFuture = handler.skipToNext();
      await Future<void>.delayed(Duration.zero);

      expect(emittedStates.contains(AudioProcessingState.idle), isFalse);
      expect(handler.playbackState.value.processingState, AudioProcessingState.loading);
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.playbackState.value.speed, 0.0);
      expect(controller.surahNumber, 2);

      // بمجرد وصول الرابط يبدأ التشغيل حتى لو بقيت مزامنة الشاشة معلّقة.
      secondUrlCompleter.complete('https://audio.example.com/surah/2.mp3');
      await nextFuture;
      expect(handler.playbackState.value.processingState, AudioProcessingState.ready);
      expect(handler.playbackState.value.playing, isTrue);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/surah/2.mp3');

      syncCompleter.complete('البقرة');
      await Future<void>.delayed(Duration.zero);
    });

    test('يجلب رابط السورة التالية مسبقاً ويعيد المحاولة المحدودة عند ضعف الشبكة',
        () async {
      final callsPerSurah = <int, int>{};
      final source = _FakeRecitationSource(
        urlForSurah: (surah) async {
          final count = (callsPerSurah[surah] ?? 0) + 1;
          callsPerSurah[surah] = count;
          if (surah == 1 && count <= 2) {
            throw const RecitationException(
              RecitationErrorKind.networkUnavailable,
            );
          }
          return 'https://audio.example.com/surah/$surah.mp3';
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
        maxTransientRetries: 2,
        retryBaseDelay: Duration.zero,
      );
      addTearDown(controller.dispose);

      // السورة 1 تفشل مرتين ثم تنجح في المحاولة الثالثة.
      await controller.play();
      await Future<void>.delayed(Duration.zero);

      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(callsPerSurah[1], 3);
      // تم جلب رابط السورة 2 مسبقاً بعد بدء تشغيل السورة 1.
      expect(callsPerSurah[2], 1);

      // الانتقال للسورة 2 يستخدم الرابط المحفوظ مسبقاً دون طلب جديد.
      await controller.nextSurah();
      expect(controller.surahNumber, 2);
      expect(callsPerSurah[2], 1);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/surah/2.mp3');
    });

    test('يصحّح أسماء السور (إبراهيم، سبأ، الإنسان، النبأ) في إشعار الوسائط',
        () {
      const cases = <(int, String, String)>[
        (14, 'ابراهيم', 'سورة إبراهيم'),
        (34, 'سبإ', 'سورة سبأ'),
        (76, 'الانسان', 'سورة الإنسان'),
        (78, 'النبإ', 'سورة النبأ'),
      ];

      for (final (surahNumber, rawName, expectedTitle) in cases) {
        final controller = QuranRecitationController(
          surahNumber: surahNumber,
          surahName: rawName,
          source: _FakeRecitationSource(),
          engine: _FakeAudioEngine(),
          autoAdvance: false,
        );
        final handler = QuranRecitationAudioHandler(controller);
        try {
          expect(handler.mediaItem.value?.title, expectedTitle);
        } finally {
          handler.detach();
          controller.dispose();
        }
      }
    });
  });
}
