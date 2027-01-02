import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/quran/quran_models.dart';
import 'package:dawhat_alwilayah/features/quran/quran_reading_service.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_background.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_contracts.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_controller.dart';
import 'package:dawhat_alwilayah/features/quran/quran_recitation_sheet.dart';
import 'package:dawhat_alwilayah/features/quran/quran_surah_detail_screen.dart';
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

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async =>
      const <ReciterCatalogEntry>[];

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  }) async {
    final url = await resolveAudioUrl(surahNumber);
    return RecitationTrack(audioUrl: url, sourceName: fallbackSourceName);
  }
}

class _FakeTrackRecitationSource implements QuranRecitationTrackSource {
  _FakeTrackRecitationSource(this._trackBuilder);

  final Future<RecitationTrack> Function(int surahNumber) _trackBuilder;
  int resolveCalls = 0;

  @override
  RecitationSourceInfo get info => const RecitationSourceInfo(
        id: 'fake_track_source',
        name: QuranFoundationRecitationSource.attributionText,
        isEnabled: true,
      );

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    final track = await resolveTrack(surahNumber);
    return track.audioUrl;
  }

  @override
  Future<RecitationTrack> resolveTrack(int surahNumber) {
    resolveCalls++;
    return _trackBuilder(surahNumber);
  }

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async =>
      const <ReciterCatalogEntry>[];

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  }) =>
      resolveTrack(surahNumber);
}

class _FakeReciterTrackSource implements QuranRecitationReciterSource {
  _FakeReciterTrackSource(this._trackBuilder);

  final Future<RecitationTrack> Function(
    int surahNumber,
    RecitationReciter reciter,
  ) _trackBuilder;
  final Map<(RecitationReciter, int), int> callsByKey =
      <(RecitationReciter, int), int>{};
  int resolveCalls = 0;

  @override
  RecitationSourceInfo get info => const RecitationSourceInfo(
        id: 'fake_reciter_track_source',
        name: QuranFoundationRecitationSource.attributionText,
        isEnabled: true,
      );

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    final track = await resolveTrack(surahNumber);
    return track.audioUrl;
  }

  @override
  Future<RecitationTrack> resolveTrack(int surahNumber) {
    return resolveTrackForReciter(
      surahNumber,
      reciter: RecitationReciter.defaultReciter,
    );
  }

  @override
  Future<RecitationTrack> resolveTrackForReciter(
    int surahNumber, {
    required RecitationReciter reciter,
  }) {
    resolveCalls++;
    final key = (reciter, surahNumber);
    callsByKey[key] = (callsByKey[key] ?? 0) + 1;
    return _trackBuilder(surahNumber, reciter);
  }

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async =>
      const <ReciterCatalogEntry>[];

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  }) =>
      resolveTrackForReciter(
        surahNumber,
        reciter: RecitationReciter.fromId(reciterId),
      );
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
        <String, Object>{'chapter': 112, 'reciter': 'abdulbasit'},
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
    testWidgets('يعرض إسناد التلاوة ورقم الإصدار 0.2.0+53 في عن التطبيق',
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
      expect(
        find.textContaining(RecitationReciter.abdulbasitMujawwad.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.minshawi.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(QuranFoundationRecitationSource.sourceName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.mustafaIsmail.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(QuranFoundationRecitationSource.mp3QuranSourceName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.parhizgar.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.karimMansoori.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          QuranFoundationRecitationSource.everyAyahSourceName,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.amerAlkazemi.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.sadatFatemi.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.abbasEmamJomeh.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.maythamAltammar.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(RecitationReciter.moatazAghaei.shortName),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          QuranFoundationRecitationSource.archiveOrgSourceName,
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Public Domain Mark 1.0'), findsOneWidget);
      expect(find.textContaining('CC0 1.0'), findsOneWidget);
      expect(find.textContaining('0.2.0+53'), findsOneWidget);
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

  group('Ayah timestamp tracking', () {
    test('يحلل timestamps بأمان ويتجاهل البسملة والسورة الخاطئة والعناصر غير الصالحة',
        () {
      final parsed = parseAyahTimestamps(
        <Object?>[
          <String, Object?>{
            'verse_key': '2:0',
            'timestamp_from': 0,
            'timestamp_to': 4000,
          },
          <String, Object?>{
            'verse_key': '2:2',
            'timestamp_from': 9000,
            'timestamp_to': 14000,
          },
          <String, Object?>{
            'verse_key': '2:1',
            'timestamp_from': 4200,
            'timestamp_to': 9200,
          },
          <String, Object?>{
            'verse_key': '3:1',
            'timestamp_from': 0,
            'timestamp_to': 5000,
          },
          <String, Object?>{
            'verse_key': 'bad',
            'timestamp_from': 0,
            'timestamp_to': 5000,
          },
          <String, Object?>{
            'verse_key': '2:3',
            'timestamp_from': 15000,
            'timestamp_to': 14000,
          },
          <String, Object?>{
            'verse_key': '2:4',
            'timestamp_from': -10,
            'timestamp_to': 1000,
          },
          'not-a-map',
          <String, Object?>{
            'verse_key': '2:3',
            'timestamp_from': 14500.0,
            'timestamp_to': 19000.0,
          },
        ],
        expectedSurahNumber: 2,
      );

      expect(parsed.length, 3);
      expect(parsed[0].refKey, '2:1');
      expect(parsed[0].timestampFromMs, 4200);
      // تم قص التداخل البسيط بين 2:1 (9200) و2:2 (9000).
      expect(parsed[0].timestampToMs, 9000);
      expect(parsed[1].refKey, '2:2');
      expect(parsed[1].timestampFromMs, 9000);
      expect(parsed[1].timestampToMs, 14000);
      expect(parsed[2].refKey, '2:3');
      expect(parsed[2].timestampFromMs, 14500);
      expect(parsed[2].timestampToMs, 19000);

      // أثناء البسملة قبل أول آية لا تُظلل أي آية.
      expect(findTimestampAtPositionMs(parsed, 0), isNull);
      expect(findTimestampAtPositionMs(parsed, 4199), isNull);
      expect(findTimestampAtPositionMs(parsed, 4200)?.refKey, '2:1');
      expect(findTimestampAtPositionMs(parsed, 8999)?.refKey, '2:1');
      expect(findTimestampAtPositionMs(parsed, 9000)?.refKey, '2:2');
      // أثناء الفجوة بين الآية 2 و3.
      expect(findTimestampAtPositionMs(parsed, 14200), isNull);
      expect(findTimestampAtPositionMs(parsed, 14500)?.refKey, '2:3');
      expect(findTimestampAtPositionMs(parsed, 19000), isNull);
    });

    test('يبحث ثنائياً بكفاءة ودقة في سورة طويلة (286 آية)', () {
      final raw = List<Map<String, Object>>.generate(
        286,
        (i) => <String, Object>{
          'verse_key': '2:${i + 1}',
          'timestamp_from': i * 1000 + 500,
          'timestamp_to': (i + 1) * 1000 + 500,
        },
      );
      final parsed = parseAyahTimestamps(raw, expectedSurahNumber: 2);
      expect(parsed.length, 286);
      expect(findTimestampAtPositionMs(parsed, 499), isNull);
      expect(findTimestampAtPositionMs(parsed, 500)?.ayahNumber, 1);
      expect(findTimestampAtPositionMs(parsed, 150000)?.ayahNumber, 150);
      expect(findTimestampAtPositionMs(parsed, 286499)?.ayahNumber, 286);
      expect(findTimestampAtPositionMs(parsed, 286500), isNull);
    });

    test('resolveTrack يقرأ audio_url وtimestamps في طلب HTTP واحد ويعمل بلا تظليل عند غيابها',
        () async {
      var requestCount = 0;
      final sourceWithTimestamps = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          requestCount++;
          return _FakeHttpClientResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'audio_url': 'https://audio.qurancdn.com/abdulbasit/112.mp3',
              'timestamps': <Map<String, Object>>[
                <String, Object>{
                  'verse_key': '112:1',
                  'timestamp_from': 3500,
                  'timestamp_to': 6000,
                },
              ],
            }),
          );
        }),
      );

      final track = await sourceWithTimestamps.resolveTrack(112);
      expect(requestCount, 1);
      expect(track.audioUrl, 'https://audio.qurancdn.com/abdulbasit/112.mp3');
      expect(track.timestamps.length, 1);
      expect(track.timestamps.first.refKey, '112:1');

      final sourceWithoutTimestamps = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          return _FakeHttpClientResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'audio_url': 'https://audio.qurancdn.com/abdulbasit/112.mp3',
              'timestamps': 'invalid-type',
            }),
          );
        }),
      );

      final fallbackTrack = await sourceWithoutTimestamps.resolveTrack(112);
      expect(
        fallbackTrack.audioUrl,
        'https://audio.qurancdn.com/abdulbasit/112.mp3',
      );
      expect(fallbackTrack.timestamps, isEmpty);
    });

    test('يتتبع الآية الحالية ويجمد التحديث البصري في الخلفية ويزامن فور العودة أو السحب',
        () async {
      final source = _FakeTrackRecitationSource(
        (surah) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/surah/$surah.mp3',
          timestamps: const <AyahTimestamp>[
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 1,
              timestampFromMs: 4000,
              timestampToMs: 8000,
            ),
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 2,
              timestampFromMs: 8000,
              timestampToMs: 12000,
            ),
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 3,
              timestampFromMs: 12000,
              timestampToMs: 16000,
            ),
          ],
        ),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      final emittedRefs = <String?>[];
      controller.activeAyahRefNotifier.addListener(() {
        emittedRefs.add(controller.activeAyahRefNotifier.value);
      });
      addTearDown(controller.dispose);

      await controller.play();
      expect(source.resolveCalls, 1);

      engine.emitDuration(const Duration(seconds: 20));
      // البسملة قبل 4000ms: لا تظليل.
      engine.emitPosition(const Duration(milliseconds: 1500));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, isNull);
      expect(emittedRefs, isEmpty);

      // عدة تحديثات داخل نفس الآية تطلق إشعاراً واحداً فقط.
      engine.emitPosition(const Duration(milliseconds: 4200));
      engine.emitPosition(const Duration(milliseconds: 5500));
      engine.emitPosition(const Duration(milliseconds: 7900));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:1');
      expect(emittedRefs, <String?>['112:1']);

      // إيقاف التحديث البصري في الخلفية مع استمرار تقدّم الموضع.
      controller.setVisualTrackingEnabled(false);
      engine.emitPosition(const Duration(milliseconds: 9500));
      await Future<void>.delayed(Duration.zero);
      expect(controller.playback.position, const Duration(milliseconds: 9500));
      expect(controller.activeAyahRef, '112:1');
      expect(emittedRefs, <String?>['112:1']);

      // فور العودة للواجهة تتم المزامنة مع الآية الحالية.
      controller.setVisualTrackingEnabled(true);
      expect(controller.activeAyahRef, '112:2');
      expect(emittedRefs, <String?>['112:1', '112:2']);

      // السحب (seek) أثناء الإيقاف المؤقت يزامن الآية فوراً.
      await controller.pause();
      await controller.seek(const Duration(milliseconds: 13000));
      expect(controller.activeAyahRef, '112:3');

      // السحب إلى وقت البسملة يزيل التظليل.
      await controller.seek(const Duration(milliseconds: 1000));
      expect(controller.activeAyahRef, isNull);

      // الإيقاف الكامل يزيل التظليل.
      await controller.seek(const Duration(milliseconds: 9000));
      expect(controller.activeAyahRef, '112:2');
      await controller.stop();
      expect(controller.activeAyahRef, isNull);
    });

    testWidgets('يظلل الآية الحالية بهالة هادئة دون تظليل أثناء البسملة ويتوقف في الخلفية',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const readingService = QuranReadingService();
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.ayahByAyah),
      );
      final surah = QuranSurah(
        number: 112,
        name: 'الإخلاص',
        ayahs: const <QuranAyah>[
          QuranAyah(
            surahNumber: 112,
            ayahNumber: 1,
            text: 'قُلْ هُوَ ٱللَّهُ أَحَدٌ',
          ),
          QuranAyah(
            surahNumber: 112,
            ayahNumber: 2,
            text: 'ٱللَّهُ ٱلصَّمَدُ',
          ),
          QuranAyah(
            surahNumber: 112,
            ayahNumber: 3,
            text: 'لَمْ يَلِدْ وَلَمْ يُولَدْ',
          ),
        ],
        normalizedAyahs: const <String>[
          'قل هو الله احد',
          'الله الصمد',
          'لم يلد ولم يولد',
        ],
      );
      final source = _FakeTrackRecitationSource(
        (_) async => const RecitationTrack(
          audioUrl: 'https://audio.example.com/surah/112.mp3',
          timestamps: <AyahTimestamp>[
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 1,
              timestampFromMs: 4000,
              timestampToMs: 8000,
            ),
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 2,
              timestampFromMs: 8000,
              timestampToMs: 12000,
            ),
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 3,
              timestampFromMs: 12000,
              timestampToMs: 16000,
            ),
          ],
        ),
      );
      final engine = _FakeAudioEngine();

      bool hasHalo(String refKey) {
        final container = tester.widget<AnimatedContainer>(
          find
              .descendant(
                of: find.byKey(ValueKey<String>('ayah_dwell_$refKey')),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        final decoration = container.decoration as BoxDecoration?;
        return decoration?.boxShadow?.isNotEmpty ?? false;
      }

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: surah,
            initialFavorite: false,
            readingService: readingService,
            recitationSource: source,
            audioEngine: engine,
            onWakelockChanged: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // فتح مشغّل التلاوة وبدء التشغيل.
      await tester.tap(find.byIcon(Icons.headphones_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pumpAndSettle();

      // إغلاق الورقة للتحقق من تظليل الآيات على الشاشة.
      Navigator.of(tester.element(find.byType(RecitationPlayerSheet))).pop();
      await tester.pumpAndSettle();

      // وقت البسملة قبل 4000ms: لا هالة على أي آية.
      engine.emitPosition(const Duration(milliseconds: 2000));
      await tester.pumpAndSettle();
      expect(hasHalo('112:1'), isFalse);
      expect(hasHalo('112:2'), isFalse);
      expect(hasHalo('112:3'), isFalse);

      // الانتقال للآية الأولى.
      engine.emitPosition(const Duration(milliseconds: 5000));
      await tester.pumpAndSettle();
      expect(hasHalo('112:1'), isTrue);
      expect(hasHalo('112:2'), isFalse);
      expect(hasHalo('112:3'), isFalse);

      // الانتقال للآية الثانية.
      engine.emitPosition(const Duration(milliseconds: 9000));
      await tester.pumpAndSettle();
      expect(hasHalo('112:1'), isFalse);
      expect(hasHalo('112:2'), isTrue);
      expect(hasHalo('112:3'), isFalse);

      // عند ذهاب التطبيق للخلفية يتوقف التحديث البصري.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      engine.emitPosition(const Duration(milliseconds: 13000));
      await tester.pumpAndSettle();
      expect(hasHalo('112:3'), isFalse);

      // عند العودة للواجهة تتم المزامنة فوراً مع الآية الثالثة.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(hasHalo('112:1'), isFalse);
      expect(hasHalo('112:2'), isFalse);
      expect(hasHalo('112:3'), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Reciter selection', () {
    test('RecitationReciter.fromId يلتزم بقائمة سماح صارمة ويعود للافتراضي',
        () {
      expect(RecitationReciter.defaultReciter, RecitationReciter.abdulbasit);
      expect(
        RecitationReciter.fromId('abdulbasit'),
        RecitationReciter.abdulbasit,
      );
      expect(
        RecitationReciter.fromId('abdulbasit_mujawwad'),
        RecitationReciter.abdulbasitMujawwad,
      );
      expect(
        RecitationReciter.fromId('  ABDULBASIT_MUJAWWAD  '),
        RecitationReciter.abdulbasitMujawwad,
      );
      expect(
        RecitationReciter.fromId('minshawi'),
        RecitationReciter.minshawi,
      );
      expect(
        RecitationReciter.fromId('  MINSHAWI  '),
        RecitationReciter.minshawi,
      );
      expect(
        RecitationReciter.fromId('mustafa_ismail'),
        RecitationReciter.mustafaIsmail,
      );
      expect(
        RecitationReciter.fromId('  MUSTAFA_ISMAIL  '),
        RecitationReciter.mustafaIsmail,
      );
      expect(RecitationReciter.mustafaIsmail.shortName, 'مصطفى إسماعيل');
      expect(
        RecitationReciter.mustafaIsmail.sourceName,
        QuranFoundationRecitationSource.mp3QuranSourceName,
      );
      expect(
        RecitationReciter.abdulbasit.sourceName,
        QuranFoundationRecitationSource.sourceName,
      );
      expect(
        RecitationReciter.fromId('parhizgar'),
        RecitationReciter.parhizgar,
      );
      expect(
        RecitationReciter.fromId('  KARIM_MANSOORI  '),
        RecitationReciter.karimMansoori,
      );
      expect(RecitationReciter.parhizgar.shortName, 'شهريار برهيزكار');
      expect(RecitationReciter.parhizgar.everyAyahFolder, 'Parhizgar_48kbps');
      expect(RecitationReciter.karimMansoori.shortName, 'كريم منصوري');
      expect(
        RecitationReciter.karimMansoori.everyAyahFolder,
        'Karim_Mansoori_40kbps',
      );
      expect(
        RecitationReciter.parhizgar.sourceName,
        QuranFoundationRecitationSource.everyAyahSourceName,
      );
      expect(
        RecitationReciter.karimMansoori.sourceName,
        QuranFoundationRecitationSource.everyAyahSourceName,
      );
      expect(
        RecitationReciter.fromId('amer_alkazemi'),
        RecitationReciter.amerAlkazemi,
      );
      expect(
        RecitationReciter.fromId('sadat_fatemi'),
        RecitationReciter.sadatFatemi,
      );
      expect(
        RecitationReciter.fromId('abbas_emam_jomeh'),
        RecitationReciter.abbasEmamJomeh,
      );
      expect(
        RecitationReciter.fromId('maytham_altammar'),
        RecitationReciter.maythamAltammar,
      );
      expect(
        RecitationReciter.fromId('moataz_aghaei'),
        RecitationReciter.moatazAghaei,
      );
      expect(
        RecitationReciter.amerAlkazemi.sourceName,
        QuranFoundationRecitationSource.archiveOrgSourceName,
      );
      expect(RecitationReciter.fromId(null), RecitationReciter.abdulbasit);
      expect(RecitationReciter.fromId(''), RecitationReciter.abdulbasit);
      expect(
        RecitationReciter.fromId('unknown_reciter'),
        RecitationReciter.abdulbasit,
      );
      expect(RecitationReciter.values.length, 11);
    });

    test('sanitizeRecitationSource يتحقق من حقل المصدر بأمان ويعود للافتراضي',
        () {
      expect(
        sanitizeRecitationSource(null, fallback: 'Quran Foundation'),
        'Quran Foundation',
      );
      expect(
        sanitizeRecitationSource('   ', fallback: 'MP3Quran'),
        'MP3Quran',
      );
      expect(
        sanitizeRecitationSource('mp3quran', fallback: 'Quran Foundation'),
        'MP3Quran',
      );
      expect(
        sanitizeRecitationSource('quran_foundation', fallback: 'MP3Quran'),
        'Quran Foundation',
      );
      expect(
        sanitizeRecitationSource('bad\nvalue', fallback: 'MP3Quran'),
        'MP3Quran',
      );
      expect(
        sanitizeRecitationSource('x' * 65, fallback: 'MP3Quran'),
        'MP3Quran',
      );
      expect(
        sanitizeRecitationSource('MP3Quran.net', fallback: 'MP3Quran'),
        'MP3Quran.net',
      );
    });

    test('resolveTrackForReciter يرسل القارئ المطلوب ويذكر Quran Foundation',
        () async {
      late _FakeHttpClient client;
      const source = QuranFoundationRecitationSource(
        reciter: RecitationReciter.minshawi,
      );
      expect(
        source.info.name,
        contains(RecitationReciter.minshawi.shortName),
      );
      expect(
        source.info.name,
        contains(QuranFoundationRecitationSource.sourceName),
      );

      final httpSource = QuranFoundationRecitationSource(
        httpClientFactory: () {
          client = _FakeHttpClient((uri, req) async {
            return _FakeHttpClientResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object>{
                'audio_url': 'https://audio.qurancdn.com/minshawi/112.mp3',
              }),
            );
          });
          return client;
        },
      );

      final track = await httpSource.resolveTrackForReciter(
        112,
        reciter: RecitationReciter.minshawi,
      );
      expect(track.audioUrl, 'https://audio.qurancdn.com/minshawi/112.mp3');
      expect(
        jsonDecode(utf8.decode(client.lastRequest!.writtenBytes)),
        <String, Object>{'chapter': 112, 'reciter': 'minshawi'},
      );

      final mujawwadTrack = await httpSource.resolveTrackForReciter(
        112,
        reciter: RecitationReciter.abdulbasitMujawwad,
      );
      expect(
        mujawwadTrack.audioUrl,
        'https://audio.qurancdn.com/minshawi/112.mp3',
      );
      expect(
        jsonDecode(utf8.decode(client.lastRequest!.writtenBytes)),
        <String, Object>{'chapter': 112, 'reciter': 'abdulbasit_mujawwad'},
      );
    });

    test('تغيير القارئ يوقف الصوت ويخزّن مؤقتاً حسب القارئ والسورة معاً ويحفظ الاختيار',
        () async {
      final saved = <RecitationReciter>[];
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
          timestamps: reciter == RecitationReciter.abdulbasit
              ? const <AyahTimestamp>[
                  AyahTimestamp(
                    surahNumber: 112,
                    ayahNumber: 1,
                    timestampFromMs: 1000,
                    timestampToMs: 5000,
                  ),
                ]
              : const <AyahTimestamp>[],
        ),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
        onReciterChanged: (r) async {
          saved.add(r);
        },
      );
      addTearDown(controller.dispose);

      await controller.play();
      engine.emitPosition(const Duration(milliseconds: 2000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.reciter, RecitationReciter.abdulbasit);
      expect(controller.activeAyahRef, '112:1');
      expect(
        engine.lastPlayedUrl,
        'https://audio.example.com/abdulbasit/112.mp3',
      );
      expect(source.callsByKey[(RecitationReciter.abdulbasit, 112)], 1);

      final stopBeforeSwitch = engine.stopCalls;
      await controller.selectReciter(RecitationReciter.minshawi);
      await Future<void>.delayed(Duration.zero);
      expect(controller.reciter, RecitationReciter.minshawi);
      expect(engine.stopCalls, greaterThan(stopBeforeSwitch));
      expect(controller.activeAyahRef, isNull);
      expect(controller.currentTimestamps, isEmpty);
      expect(
        engine.lastPlayedUrl,
        'https://audio.example.com/minshawi/112.mp3',
      );
      expect(saved, <RecitationReciter>[RecitationReciter.minshawi]);
      expect(source.callsByKey[(RecitationReciter.minshawi, 112)], 1);

      // العودة إلى عبد الباسط تستخدم التخزين المؤقت دون طلب جديد.
      await controller.selectReciter(RecitationReciter.abdulbasit);
      await Future<void>.delayed(Duration.zero);
      expect(
        engine.lastPlayedUrl,
        'https://audio.example.com/abdulbasit/112.mp3',
      );
      expect(source.callsByKey[(RecitationReciter.abdulbasit, 112)], 1);
      expect(source.callsByKey[(RecitationReciter.minshawi, 112)], 1);
      expect(source.resolveCalls, 2);
      expect(
        saved,
        <RecitationReciter>[
          RecitationReciter.minshawi,
          RecitationReciter.abdulbasit,
        ],
      );
    });

    test('يتجاهل رد قارئ قديم بعد التبديل إلى قارئ آخر', () async {
      final slowFirst = Completer<RecitationTrack>();
      final source = _FakeReciterTrackSource(
        (surah, reciter) {
          if (reciter == RecitationReciter.abdulbasit) {
            return slowFirst.future;
          }
          return Future<RecitationTrack>.value(
            RecitationTrack(
              audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
            ),
          );
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      final firstPlay = controller.play();
      await controller.selectReciter(RecitationReciter.minshawi);
      slowFirst.complete(
        const RecitationTrack(
          audioUrl: 'https://audio.example.com/abdulbasit/1.mp3',
        ),
      );
      await firstPlay;

      expect(controller.reciter, RecitationReciter.minshawi);
      expect(
        engine.lastPlayedUrl,
        'https://audio.example.com/minshawi/1.mp3',
      );
    });

    test('QuranRecitationService يحفظ ويسترجع القارئ بأمان عبر SharedPreferences',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(
        await QuranRecitationService.loadSavedReciter(),
        RecitationReciter.abdulbasit,
      );

      await QuranRecitationService.saveReciter(
        RecitationReciter.abdulbasitMujawwad,
      );
      expect(
        await QuranRecitationService.loadSavedReciter(),
        RecitationReciter.abdulbasitMujawwad,
      );

      await QuranRecitationService.saveReciter(RecitationReciter.minshawi);
      expect(
        await QuranRecitationService.loadSavedReciter(),
        RecitationReciter.minshawi,
      );

      await QuranRecitationService.saveReciter(RecitationReciter.mustafaIsmail);
      expect(
        await QuranRecitationService.loadSavedReciter(),
        RecitationReciter.mustafaIsmail,
      );

      SharedPreferences.setMockInitialValues(<String, Object>{
        QuranRecitationService.reciterPrefsKey: 'invalid_value',
      });
      expect(
        await QuranRecitationService.loadSavedReciter(),
        RecitationReciter.abdulbasit,
      );
    });

    test('QuranRecitationAudioHandler يحدّث اسم القارئ والمصدر في الإشعار عند التبديل',
        () async {
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
          sourceName: reciter == RecitationReciter.mustafaIsmail
              ? 'MP3Quran'
              : 'Quran Foundation',
        ),
      );
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: _FakeAudioEngine(),
        autoAdvance: false,
      );
      final handler = QuranRecitationAudioHandler(controller);
      addTearDown(() {
        handler.detach();
        controller.dispose();
      });

      expect(
        handler.mediaItem.value?.id,
        'surah_abdulbasit_112',
      );
      expect(
        handler.mediaItem.value?.artist,
        RecitationReciter.abdulbasit.shortName,
      );
      expect(
        handler.mediaItem.value?.album,
        contains(QuranFoundationRecitationSource.sourceName),
      );

      await controller.selectReciter(RecitationReciter.abdulbasitMujawwad);
      expect(
        handler.mediaItem.value?.id,
        'surah_abdulbasit_mujawwad_112',
      );
      expect(
        handler.mediaItem.value?.artist,
        RecitationReciter.abdulbasitMujawwad.shortName,
      );
      expect(
        handler.mediaItem.value?.album,
        contains(QuranFoundationRecitationSource.sourceName),
      );

      await controller.selectReciter(RecitationReciter.minshawi);
      expect(
        handler.mediaItem.value?.id,
        'surah_minshawi_112',
      );
      expect(
        handler.mediaItem.value?.artist,
        RecitationReciter.minshawi.shortName,
      );
      expect(
        handler.mediaItem.value?.displaySubtitle,
        RecitationReciter.minshawi.shortName,
      );
      expect(
        handler.mediaItem.value?.album,
        contains(QuranFoundationRecitationSource.sourceName),
      );

      await controller.selectReciter(RecitationReciter.mustafaIsmail);
      expect(
        handler.mediaItem.value?.id,
        'surah_mustafa_ismail_112',
      );
      expect(
        handler.mediaItem.value?.artist,
        'مصطفى إسماعيل',
      );
      expect(
        handler.mediaItem.value?.displaySubtitle,
        'مصطفى إسماعيل',
      );
      expect(
        handler.mediaItem.value?.album,
        contains(QuranFoundationRecitationSource.mp3QuranSourceName),
      );
      expect(
        handler.mediaItem.value?.album,
        isNot(contains(QuranFoundationRecitationSource.sourceName)),
      );
    });

    test('يدعم file_size null وتوقيت فارغ ويقرأ source من رد swift-api دون خطأ',
        () async {
      late _FakeHttpClient client;
      final source = QuranFoundationRecitationSource(
        httpClientFactory: () {
          client = _FakeHttpClient((uri, req) async {
            return _FakeHttpClientResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'audio_url': 'https://server8.mp3quran.net/mustafa/112.mp3',
                'file_size': null,
                'source': 'mp3quran',
                'timestamps': <Object>[],
              }),
            );
          });
          return client;
        },
      );

      final track = await source.resolveTrackForReciter(
        112,
        reciter: RecitationReciter.mustafaIsmail,
      );
      expect(
        jsonDecode(utf8.decode(client.lastRequest!.writtenBytes)),
        <String, Object>{'chapter': 112, 'reciter': 'mustafa_ismail'},
      );
      expect(track.audioUrl, 'https://server8.mp3quran.net/mustafa/112.mp3');
      expect(track.timestamps, isEmpty);
      expect(
        track.sourceName,
        QuranFoundationRecitationSource.mp3QuranSourceName,
      );

      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        initialReciter: RecitationReciter.mustafaIsmail,
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      engine.emitPosition(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);

      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(controller.activeAyahRef, isNull);
      expect(
        controller.currentSourceName,
        QuranFoundationRecitationSource.mp3QuranSourceName,
      );
      expect(
        controller.sourceAttribution,
        'مصطفى إسماعيل - المصدر: MP3Quran',
      );
    });

    test('التظليل يعمل بدقة مع مقدمة قبل الآية الأولى وفجوات بين توقيتات الآيات',
        () async {
      final parsed = parseAyahTimestamps(
        <Object?>[
          <String, Object?>{
            'verse_key': '2:2',
            'timestamp_from': 11500,
            'timestamp_to': 15000,
          },
          <String, Object?>{
            'verse_key': '2:1',
            'timestamp_from': 6000,
            'timestamp_to': 9000,
          },
        ],
        expectedSurahNumber: 2,
      );
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
          timestamps: parsed,
          sourceName: reciter.sourceName,
        ),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 2,
        surahName: 'البقرة',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      engine.emitDuration(const Duration(seconds: 20));

      // مقدمة قبل الآية الأولى: لا تظليل.
      engine.emitPosition(const Duration(milliseconds: 3000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, isNull);

      // بداية الآية الأولى.
      engine.emitPosition(const Duration(milliseconds: 6000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '2:1');

      // فجوة صمت بين الآية 1 و2 (9000..11499): يُزال التظليل دون خطأ.
      engine.emitPosition(const Duration(milliseconds: 10200));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, isNull);

      // بداية الآية الثانية بعد الفجوة.
      engine.emitPosition(const Duration(milliseconds: 11500));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '2:2');

      // صمت بعد آخر آية.
      engine.emitPosition(const Duration(milliseconds: 16000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, isNull);
    });

    test('التبديل بين القراء يبدأ من نفس الآية ويظلل بتوقيت القارئ الجديد',
        () async {
      final timestampsByReciter = <RecitationReciter, List<AyahTimestamp>>{
        RecitationReciter.abdulbasit: const <AyahTimestamp>[
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 1,
            timestampFromMs: 1000,
            timestampToMs: 4000,
          ),
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 2,
            timestampFromMs: 4000,
            timestampToMs: 9000,
          ),
        ],
        RecitationReciter.abdulbasitMujawwad: const <AyahTimestamp>[
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 1,
            timestampFromMs: 2000,
            timestampToMs: 10000,
          ),
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 2,
            timestampFromMs: 10000,
            timestampToMs: 19000,
          ),
        ],
        RecitationReciter.minshawi: const <AyahTimestamp>[
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 1,
            timestampFromMs: 1500,
            timestampToMs: 6500,
          ),
          AyahTimestamp(
            surahNumber: 112,
            ayahNumber: 2,
            timestampFromMs: 6500,
            timestampToMs: 12000,
          ),
        ],
      };

      expect(
        findTimestampForAyah(
          timestampsByReciter[RecitationReciter.minshawi]!,
          2,
        )?.timestampFromMs,
        6500,
      );
      expect(
        findTimestampForAyah(
          timestampsByReciter[RecitationReciter.minshawi]!,
          99,
        ),
        isNull,
      );

      final source = _FakeReciterTrackSource(
        (surah, reciter) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
          timestamps: timestampsByReciter[reciter]!,
        ),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      // تشغيل عبد الباسط (مرتل) والوصول إلى الآية 2.
      await controller.play();
      engine.emitPosition(const Duration(milliseconds: 5200));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:2');

      // التبديل إلى عبد الباسط (مجوّد): يبدأ من 10000ms ويظلل 112:2 بتوقيت المجوّد.
      await controller.selectReciter(RecitationReciter.abdulbasitMujawwad);
      await Future<void>.delayed(Duration.zero);
      expect(controller.reciter, RecitationReciter.abdulbasitMujawwad);
      expect(engine.lastSeek, const Duration(milliseconds: 10000));
      expect(controller.playback.position, const Duration(milliseconds: 10000));
      expect(controller.activeAyahRef, '112:2');

      // تقدم داخل توقيت المجوّد (9000ms ما زالت الآية 1 في المجوّد بخلاف المرتل).
      engine.emitPosition(const Duration(milliseconds: 9000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:1');

      // إعادة الانتقال إلى الآية 2 في الخلفية ثم التبديل إلى المنشاوي.
      controller.setVisualTrackingEnabled(false);
      engine.emitPosition(const Duration(milliseconds: 12000));
      await Future<void>.delayed(Duration.zero);
      controller.setVisualTrackingEnabled(true);
      await controller.selectReciter(RecitationReciter.minshawi);
      await Future<void>.delayed(Duration.zero);
      expect(engine.lastSeek, const Duration(milliseconds: 6500));
      expect(controller.playback.position, const Duration(milliseconds: 6500));
      expect(controller.activeAyahRef, '112:2');
    });

    test('تبديلان متتاليان سريعان للقارئ يحافظان على نفس الآية الأصلية',
        () async {
      final mujawwadCompleter = Completer<RecitationTrack>();
      final source = _FakeReciterTrackSource(
        (surah, reciter) {
          if (reciter == RecitationReciter.abdulbasitMujawwad) {
            return mujawwadCompleter.future;
          }
          if (reciter == RecitationReciter.minshawi) {
            return Future<RecitationTrack>.value(
              RecitationTrack(
                audioUrl: 'https://audio.example.com/minshawi/$surah.mp3',
                timestamps: const <AyahTimestamp>[
                  AyahTimestamp(
                    surahNumber: 112,
                    ayahNumber: 2,
                    timestampFromMs: 7000,
                    timestampToMs: 12000,
                  ),
                ],
              ),
            );
          }
          return Future<RecitationTrack>.value(
            RecitationTrack(
              audioUrl: 'https://audio.example.com/abdulbasit/$surah.mp3',
              timestamps: const <AyahTimestamp>[
                AyahTimestamp(
                  surahNumber: 112,
                  ayahNumber: 2,
                  timestampFromMs: 4000,
                  timestampToMs: 9000,
                ),
              ],
            ),
          );
        },
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      engine.emitPosition(const Duration(milliseconds: 5000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:2');

      final firstSwitch =
          controller.selectReciter(RecitationReciter.abdulbasitMujawwad);
      await controller.selectReciter(RecitationReciter.minshawi);
      mujawwadCompleter.complete(
        const RecitationTrack(
          audioUrl: 'https://audio.example.com/abdulbasit_mujawwad/112.mp3',
        ),
      );
      await firstSwitch;

      expect(controller.reciter, RecitationReciter.minshawi);
      expect(engine.lastPlayedUrl, 'https://audio.example.com/minshawi/112.mp3');
      expect(engine.lastSeek, const Duration(milliseconds: 7000));
      expect(controller.activeAyahRef, '112:2');
    });

    testWidgets('واجهة اختيار القارئ تتجاوب على شاشة ضيقة وتحدّث الإسناد والمصدر',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final requestedReciters = <String>[];
      final source = QuranFoundationRecitationSource(
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          final body = jsonDecode(utf8.decode(req.writtenBytes))
              as Map<String, dynamic>;
          final reciterId = body['reciter'] as String;
          requestedReciters.add(reciterId);
          return _FakeHttpClientResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'audio_url': 'https://audio.qurancdn.com/$reciterId/112.mp3',
              'file_size': reciterId == 'mustafa_ismail' ? null : 12345,
              'source': reciterId == 'mustafa_ismail'
                  ? 'MP3Quran'
                  : 'Quran Foundation',
              'timestamps': <Object>[],
            }),
          );
        }),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapRtl(RecitationPlayerSheet(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          QuranFoundationRecitationSource.attributionFor(
            RecitationReciter.abdulbasit,
          ),
        ),
        findsOneWidget,
      );

      final pickerButton =
          find.byKey(const ValueKey<String>('reciter_picker_button'));
      expect(pickerButton, findsOneWidget);
      await tester.tap(pickerButton);
      await tester.pumpAndSettle();

      // جميع القراء في القائمة الموحدة ظاهرون مع مصدر كل قارئ الصحيح (مع التمرير للقائمة).
      final listFinder = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      for (final reciter in RecitationReciter.values) {
        final optionFinder =
            find.byKey(ValueKey<String>('reciter_option_${reciter.id}'));
        await tester.scrollUntilVisible(
          optionFinder,
          80,
          scrollable: listFinder.first,
        );
        expect(optionFinder, findsOneWidget);
        expect(
          find.descendant(
            of: optionFinder,
            matching: find.text(reciter.sourceName),
          ),
          findsOneWidget,
        );
      }
      final mujawwadFinder =
          find.byKey(const ValueKey<String>('reciter_option_abdulbasit_mujawwad'));
      await tester.scrollUntilVisible(
        mujawwadFinder,
        -80,
        scrollable: listFinder.first,
      );
      await tester.pumpAndSettle();

      await tester.tap(mujawwadFinder);
      await tester.pumpAndSettle();

      expect(controller.reciter, RecitationReciter.abdulbasitMujawwad);
      expect(
        engine.lastPlayedUrl,
        'https://audio.qurancdn.com/abdulbasit_mujawwad/112.mp3',
      );
      expect(
        find.text(
          QuranFoundationRecitationSource.attributionFor(
            RecitationReciter.abdulbasitMujawwad,
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(pickerButton);
      await tester.pumpAndSettle();
      final minshawiFinder =
          find.byKey(const ValueKey<String>('reciter_option_minshawi'));
      final secondListFinder = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        minshawiFinder,
        80,
        scrollable: secondListFinder.first,
      );
      await tester.tap(minshawiFinder);
      await tester.pumpAndSettle();

      expect(controller.reciter, RecitationReciter.minshawi);
      expect(
        engine.lastPlayedUrl,
        'https://audio.qurancdn.com/minshawi/112.mp3',
      );
      expect(
        find.text(
          QuranFoundationRecitationSource.attributionFor(
            RecitationReciter.minshawi,
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(pickerButton);
      await tester.pumpAndSettle();
      final mustafaFinder =
          find.byKey(const ValueKey<String>('reciter_option_mustafa_ismail'));
      final thirdListFinder = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        mustafaFinder,
        80,
        scrollable: thirdListFinder.first,
      );
      await tester.tap(mustafaFinder);
      await tester.pumpAndSettle();

      expect(controller.reciter, RecitationReciter.mustafaIsmail);
      expect(
        requestedReciters,
        <String>['abdulbasit_mujawwad', 'minshawi', 'mustafa_ismail'],
      );
      expect(
        engine.lastPlayedUrl,
        'https://audio.qurancdn.com/mustafa_ismail/112.mp3',
      );
      expect(
        find.text('مصطفى إسماعيل - المصدر: MP3Quran'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('EveryAyah ayah-by-ayah recitation', () {
    test('أعداد آيات السور مطابقة للمصحف (114 سورة ومجموع 6236 آية)', () {
      expect(QuranSurahNames.ayahCounts.length, 114);
      final total = QuranSurahNames.ayahCounts.fold<int>(0, (a, b) => a + b);
      expect(total, 6236);
      expect(QuranSurahNames.ayahCountFor(1), 7);
      expect(QuranSurahNames.ayahCountFor(2), 286);
      expect(QuranSurahNames.ayahCountFor(9), 129);
      expect(QuranSurahNames.ayahCountFor(112), 4);
      expect(QuranSurahNames.ayahCountFor(114), 6);
      expect(QuranSurahNames.ayahCountFor(0), 0);
      expect(QuranSurahNames.ayahCountFor(115), 0);
    });

    test('buildEveryAyahUrl يبني روابط SSSAAA.mp3 ويرفض المسارات غير الآمنة', () {
      expect(
        buildEveryAyahUrl(
          folder: 'Parhizgar_48kbps',
          surahNumber: 2,
          ayahNumber: 15,
        ),
        'https://everyayah.com/data/Parhizgar_48kbps/002015.mp3',
      );
      expect(
        buildEveryAyahUrl(
          folder: 'Karim_Mansoori_40kbps',
          surahNumber: 112,
          ayahNumber: 0,
        ),
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112000.mp3',
      );
      expect(
        buildEveryAyahUrl(
          folder: '../bad',
          surahNumber: 1,
          ayahNumber: 1,
        ),
        isNull,
      );
      expect(
        buildEveryAyahUrl(
          folder: 'Parhizgar_48kbps',
          surahNumber: 115,
          ayahNumber: 1,
        ),
        isNull,
      );
      expect(
        buildEveryAyahUrl(
          folder: 'Parhizgar_48kbps',
          surahNumber: 1,
          ayahNumber: 1000,
        ),
        isNull,
      );
    });

    test('buildEveryAyahQueue يطبّق قواعد البسملة بدقة للفاتحة والتوبة وبقية السور',
        () {
      // شهريار برهيزكار: لا يملك SSS000.mp3 وبداية السور تضم البسملة فلا تُضاف 001001.
      final pFatihah = buildEveryAyahQueue(
        reciter: RecitationReciter.parhizgar,
        surahNumber: 1,
        ayahCount: 7,
      );
      expect(pFatihah.length, 7);
      expect(
        pFatihah.first.audioUrl,
        'https://everyayah.com/data/Parhizgar_48kbps/001001.mp3',
      );
      expect(pFatihah.first.refKey, '1:1');

      final pTawbah = buildEveryAyahQueue(
        reciter: RecitationReciter.parhizgar,
        surahNumber: 9,
        ayahCount: 129,
      );
      expect(pTawbah.length, 129);
      expect(
        pTawbah.first.audioUrl,
        'https://everyayah.com/data/Parhizgar_48kbps/009001.mp3',
      );

      final pIkhlas = buildEveryAyahQueue(
        reciter: RecitationReciter.parhizgar,
        surahNumber: 112,
        ayahCount: 4,
      );
      expect(pIkhlas.length, 4);
      expect(
        pIkhlas.map((e) => e.audioUrl).toList(),
        const <String>[
          'https://everyayah.com/data/Parhizgar_48kbps/112001.mp3',
          'https://everyayah.com/data/Parhizgar_48kbps/112002.mp3',
          'https://everyayah.com/data/Parhizgar_48kbps/112003.mp3',
          'https://everyayah.com/data/Parhizgar_48kbps/112004.mp3',
        ],
      );

      // كريم منصوري: يملك SSS000.mp3 لكل السور عدا الفاتحة (1) والتوبة (9).
      final kFatihah = buildEveryAyahQueue(
        reciter: RecitationReciter.karimMansoori,
        surahNumber: 1,
        ayahCount: 7,
      );
      expect(kFatihah.length, 7);
      expect(
        kFatihah.first.audioUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/001001.mp3',
      );
      expect(kFatihah.first.isBasmala, isFalse);

      final kTawbah = buildEveryAyahQueue(
        reciter: RecitationReciter.karimMansoori,
        surahNumber: 9,
        ayahCount: 129,
      );
      expect(kTawbah.length, 129);
      expect(
        kTawbah.first.audioUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/009001.mp3',
      );

      final kIkhlas = buildEveryAyahQueue(
        reciter: RecitationReciter.karimMansoori,
        surahNumber: 112,
        ayahCount: 4,
      );
      expect(kIkhlas.length, 5);
      expect(kIkhlas.first.isBasmala, isTrue);
      expect(kIkhlas.first.refKey, isNull);
      expect(
        kIkhlas.first.audioUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112000.mp3',
      );
      expect(kIkhlas[1].refKey, '112:1');
      expect(
        kIkhlas.last.audioUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112004.mp3',
      );
    });

    test('تشغيل متتابع دون swift-api مع تجهيز الآية التالية والتظليل والخلفية',
        () async {
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => throw StateError('swift-api must not be called'),
      );
      final engine = _PreloadableFakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        initialReciter: RecitationReciter.karimMansoori,
        source: source,
        engine: engine,
        autoAdvance: true,
      );
      final handler = QuranRecitationAudioHandler(controller);
      addTearDown(() {
        handler.detach();
        controller.dispose();
      });

      expect(handler.mediaItem.value?.artist, 'كريم منصوري');
      expect(handler.mediaItem.value?.album, contains('EveryAyah.com'));

      await controller.play();
      await Future<void>.delayed(Duration.zero);

      // يبدأ بالبسملة 112000.mp3 دون تظليل آية، ويجهّز 112001.mp3 مسبقاً.
      expect(source.resolveCalls, 0);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112000.mp3',
      );
      expect(controller.activeAyahRef, isNull);
      expect(
        engine.preloadedUrls.last,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112001.mp3',
      );

      // الانتقال للآية 1.
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112001.mp3',
      );
      expect(controller.activeAyahRef, '112:1');
      expect(
        engine.preloadedUrls.last,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112002.mp3',
      );

      // أثناء الخلفية يستمر الصوت بالتقدم ويتوقف التحديث البصري حتى العودة.
      controller.setVisualTrackingEnabled(false);
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112002.mp3',
      );
      expect(controller.activeAyahRef, '112:1');

      // العودة للواجهة تزامن التظليل فوراً على الآية الحالية.
      controller.setVisualTrackingEnabled(true);
      expect(controller.activeAyahRef, '112:2');

      // إكمال الآية 3 ثم 4 يجهز أول ملف من السورة التالية (113000.mp3).
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:4');
      expect(
        engine.preloadedUrls.last,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/113000.mp3',
      );

      // بعد آخر آية ينتقل تلقائياً للسورة 113 دون استدعاء stop() (للحفاظ على التجهيز المسبق).
      final stopsBeforeAdvance = engine.stopCalls;
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.surahNumber, 113);
      expect(engine.stopCalls, stopsBeforeAdvance);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/113000.mp3',
      );
      expect(source.resolveCalls, 0);

      // زرا التالي/السابق يبقيان للسور.
      await handler.skipToPrevious();
      expect(controller.surahNumber, 112);
      await handler.skipToNext();
      expect(controller.surahNumber, 113);
    });

    test('يعيد المحاولة بشكل محدود للآية المتعثرة ويكمل من نفس الآية عند retry',
        () async {
      final engine = _PreloadableFakeAudioEngine();
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => throw StateError('swift-api must not be called'),
      );
      var failCount = 0;
      engine.failPlayIf = (url) {
        if (url.endsWith('/112002.mp3') && failCount < 3) {
          failCount++;
          return const RecitationException(
            RecitationErrorKind.networkUnavailable,
          );
        }
        return null;
      };

      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        initialReciter: RecitationReciter.parhizgar,
        source: source,
        engine: engine,
        autoAdvance: false,
        maxTransientRetries: 1,
        retryBaseDelay: Duration.zero,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(controller.activeAyahRef, '112:1');

      // الآية 2 تفشل في المحاولة الأصلية + إعادة المحاولة المحدودة (مجموع 2).
      engine.emitComplete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.playback.status, RecitationPlaybackStatus.error);
      expect(failCount, 2);

      // retry تعيد تشغيل نفس الآية 2 (تفشل ثالثة ثم تنجح في المحاولة الرابعة).
      await controller.retry();
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(controller.activeAyahRef, '112:2');
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Parhizgar_48kbps/112002.mp3',
      );
      expect(source.resolveCalls, 0);
    });

    test('التبديل من قارئ سورة كاملة إلى قارئي EveryAyah يبدأ من نفس الآية',
        () async {
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => RecitationTrack(
          audioUrl: 'https://audio.example.com/${reciter.id}/$surah.mp3',
          timestamps: const <AyahTimestamp>[
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 1,
              timestampFromMs: 1000,
              timestampToMs: 4000,
            ),
            AyahTimestamp(
              surahNumber: 112,
              ayahNumber: 2,
              timestampFromMs: 4000,
              timestampToMs: 8000,
            ),
          ],
          sourceName: reciter.sourceName,
        ),
      );
      final engine = _PreloadableFakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 112,
        surahName: 'الإخلاص',
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      engine.emitPosition(const Duration(milliseconds: 5000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '112:2');

      // التبديل إلى كريم منصوري يقفز مباشرة إلى 112002.mp3 (يتخطى البسملة).
      await controller.selectReciter(RecitationReciter.karimMansoori);
      await Future<void>.delayed(Duration.zero);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Karim_Mansoori_40kbps/112002.mp3',
      );
      expect(controller.activeAyahRef, '112:2');
      expect(controller.sourceAttribution, 'كريم منصوري - المصدر: EveryAyah.com');

      // التبديل إلى برهيزكار يقفز مباشرة إلى 112002.mp3.
      await controller.selectReciter(RecitationReciter.parhizgar);
      await Future<void>.delayed(Duration.zero);
      expect(
        engine.lastPlayedUrl,
        'https://everyayah.com/data/Parhizgar_48kbps/112002.mp3',
      );
      expect(controller.activeAyahRef, '112:2');
      expect(
        controller.sourceAttribution,
        'شهريار برهيزكار - المصدر: EveryAyah.com',
      );
    });
  });

  group('Archive.org direct surah recitation', () {
    test('يبني روابط HTTPS صالحة لجميع السور الـ114 للقرّاء الخمسة', () {
      const archiveReciters = <RecitationReciter>[
        RecitationReciter.amerAlkazemi,
        RecitationReciter.sadatFatemi,
        RecitationReciter.abbasEmamJomeh,
        RecitationReciter.maythamAltammar,
        RecitationReciter.moatazAghaei,
      ];
      for (final reciter in archiveReciters) {
        expect(reciter.isDirectSurah, isTrue);
        expect(reciter.isAyahByAyah, isFalse);
        expect(buildArchiveOrgSurahUrl(reciter, 0), isNull);
        expect(buildArchiveOrgSurahUrl(reciter, 115), isNull);
        for (var s = 1; s <= 114; s++) {
          final url = buildArchiveOrgSurahUrl(reciter, s);
          expect(url, isNotNull, reason: '${reciter.id} surah $s');
          expect(validateHttpsAudioUrl(url), url);
          expect(url!.startsWith('https://archive.org/download/'), isTrue);
        }
      }

      // الحالات الخاصة للأسماء المفحوصة فعلياً.
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.amerAlkazemi, 1),
        'https://archive.org/download/20231228_20231228_1305/001.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.sadatFatemi, 114),
        'https://archive.org/download/faERYITUOTIYRYTTUIUYEREtimi002/fatimi114.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.abbasEmamJomeh, 40),
        'https://archive.org/download/Abbas-Jum3a/040.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.abbasEmamJomeh, 41),
        'https://archive.org/download/Abbas-Jum3a/0041.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.abbasEmamJomeh, 42),
        'https://archive.org/download/Abbas-Jum3a/0042.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.maythamAltammar, 9),
        'https://archive.org/download/Quran_maythamAlTammar/Quran9.mp3',
      );
      expect(
        buildArchiveOrgSurahUrl(RecitationReciter.moatazAghaei, 36),
        contains('3425687980967656789855623554657688/'),
      );
      expect(
        Uri.decodeFull(
          buildArchiveOrgSurahUrl(RecitationReciter.moatazAghaei, 47)!,
        ),
        endsWith('سورة محمد ( صلى الله عليه وآله وسلم ) مع الآيات للقارئ معتز آقائي.mp3'),
      );
      expect(
        Uri.decodeFull(
          buildArchiveOrgSurahUrl(RecitationReciter.moatazAghaei, 96)!,
        ),
        endsWith('سورة العلق مع الايات وسجدة الشكر للقارئ معتز آقائي.mp3'),
      );
    });

    test('يشغّل قارئ Archive.org مباشرةً بلا swift-api وبلا تظليل مع نسبة المصدر وإعادة المحاولة',
        () async {
      final source = _FakeReciterTrackSource(
        (surah, reciter) async => throw StateError('swift-api must not be called'),
      );
      final engine = _PreloadableFakeAudioEngine();
      var failures = 0;
      engine.failPlayIf = (url) {
        if (url.endsWith('/001.mp3') && failures == 0) {
          failures++;
          return const RecitationException(
            RecitationErrorKind.networkUnavailable,
          );
        }
        return null;
      };
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciter: RecitationReciter.amerAlkazemi,
        source: source,
        engine: engine,
        autoAdvance: true,
        maxTransientRetries: 1,
        retryBaseDelay: Duration.zero,
      );
      final handler = QuranRecitationAudioHandler(controller);
      addTearDown(() {
        handler.detach();
        controller.dispose();
      });

      await controller.play();
      expect(source.resolveCalls, 0);
      expect(failures, 1);
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/20231228_20231228_1305/001.mp3',
      );
      expect(controller.currentTimestamps, isEmpty);
      expect(controller.activeAyahRef, isNull);
      expect(controller.sourceAttribution, 'عامر الكاظمي - المصدر: Archive.org');
      expect(handler.mediaItem.value?.artist, 'عامر الكاظمي');
      expect(handler.mediaItem.value?.album, contains('Archive.org'));

      // الانتقال للسورة التالية لا يستدعي swift-api.
      await controller.nextSurah();
      expect(source.resolveCalls, 0);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/20231228_20231228_1305/002.mp3',
      );
      expect(controller.activeAyahRef, isNull);

      // التبديل إلى قارئ Archive.org آخر يعمل مباشرةً أيضاً.
      await controller.selectReciter(RecitationReciter.abbasEmamJomeh);
      expect(source.resolveCalls, 0);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/Abbas-Jum3a/002.mp3',
      );
      expect(
        controller.sourceAttribution,
        'عباس إمام جمعة - المصدر: Archive.org',
      );
    });
  });

  group('Reciter filter, search, and hasTimings', () {
    test('خاصية hasTimings محددة بدقة لجميع القرّاء من RecitationReciter', () {
      expect(RecitationReciter.abdulbasit.hasTimings, isTrue);
      expect(RecitationReciter.abdulbasitMujawwad.hasTimings, isTrue);
      expect(RecitationReciter.minshawi.hasTimings, isTrue);
      expect(RecitationReciter.mustafaIsmail.hasTimings, isTrue);
      expect(RecitationReciter.parhizgar.hasTimings, isTrue);
      expect(RecitationReciter.karimMansoori.hasTimings, isTrue);

      expect(RecitationReciter.amerAlkazemi.hasTimings, isFalse);
      expect(RecitationReciter.sadatFatemi.hasTimings, isFalse);
      expect(RecitationReciter.abbasEmamJomeh.hasTimings, isFalse);
      expect(RecitationReciter.maythamAltammar.hasTimings, isFalse);
      expect(RecitationReciter.moatazAghaei.hasTimings, isFalse);

      expect(
        filterReciters(filter: ReciterTimingFilter.all).length,
        RecitationReciter.values.length,
      );
      expect(
        filterReciters(filter: ReciterTimingFilter.withTimings).length,
        6,
      );
      expect(
        filterReciters(filter: ReciterTimingFilter.withoutTimings).length,
        5,
      );
      // بحث عربي يتجاهل الهمزات والتشكيل.
      expect(
        filterReciters(query: 'الكاظمى'),
        const <RecitationReciter>[RecitationReciter.amerAlkazemi],
      );
      expect(
        filterReciters(query: 'اسماعيل'),
        const <RecitationReciter>[RecitationReciter.mustafaIsmail],
      );
      expect(
        filterReciters(
          filter: ReciterTimingFilter.withTimings,
          query: 'الكاظمي',
        ),
        isEmpty,
      );
    });

    test('حفظ وتحميل تصفية القرّاء عبر SharedPreferences مع قائمة سماح صارمة',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(
        await QuranRecitationService.loadSavedReciterFilter(),
        ReciterTimingFilter.all,
      );
      expect(
        ReciterTimingFilter.fromId('invalid_value'),
        ReciterTimingFilter.all,
      );

      await QuranRecitationService.saveReciterFilter(
        ReciterTimingFilter.withoutTimings,
      );
      expect(
        await QuranRecitationService.loadSavedReciterFilter(),
        ReciterTimingFilter.withoutTimings,
      );

      await QuranRecitationService.saveReciterFilter(
        ReciterTimingFilter.withTimings,
      );
      expect(
        await QuranRecitationService.loadSavedReciterFilter(),
        ReciterTimingFilter.withTimings,
      );

      final savedFilters = <ReciterTimingFilter>[];
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciterFilter: ReciterTimingFilter.all,
        onReciterFilterChanged: (f) async {
          savedFilters.add(f);
        },
        source: _FakeRecitationSource(),
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);
      await controller.play();
      final stopCallsBefore = engine.stopCalls;
      await controller.selectReciterFilter(ReciterTimingFilter.withoutTimings);
      expect(controller.reciterFilter, ReciterTimingFilter.withoutTimings);
      expect(savedFilters, <ReciterTimingFilter>[
        ReciterTimingFilter.withoutTimings,
      ]);
      expect(engine.stopCalls, stopCallsBefore);
      expect(controller.playback.status, RecitationPlaybackStatus.playing);
    });

    testWidgets('تصفية وبحث وشارة بدون تتبع داخل نافذة اختيار القارئ',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final savedFilters = <ReciterTimingFilter>[];
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciter: RecitationReciter.amerAlkazemi,
        onReciterFilterChanged: (f) async => savedFilters.add(f),
        source: _FakeRecitationSource(),
        engine: _FakeAudioEngine(),
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapRtl(RecitationPlayerSheet(controller: controller)),
      );
      await tester.pumpAndSettle();

      // زر الاختيار الرئيسي يوضح أن القارئ الحالي بدون تتبع.
      expect(find.textContaining('بدون تتبع'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_picker_button')),
      );
      await tester.pumpAndSettle();

      // عند التصفية على "مع تتبع" لا يظهر عامر الكاظمي وتظهر تصفية الحفظ.
      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_filter_with_timings')),
      );
      await tester.pumpAndSettle();
      expect(savedFilters.last, ReciterTimingFilter.withTimings);
      expect(
        find.byKey(const ValueKey<String>('reciter_option_abdulbasit')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('reciter_option_amer_alkazemi')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('reciter_option_abdulbasit')),
          matching: find.text('بدون تتبع'),
        ),
        findsNothing,
      );

      // عند التصفية على "بدون تتبع" يظهر عامر الكاظمي وعليه "بدون تتبع".
      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_filter_without_timings')),
      );
      await tester.pumpAndSettle();
      expect(savedFilters.last, ReciterTimingFilter.withoutTimings);
      final amerFinder =
          find.byKey(const ValueKey<String>('reciter_option_amer_alkazemi'));
      expect(amerFinder, findsOneWidget);
      expect(
        find.descendant(of: amerFinder, matching: find.text('بدون تتبع')),
        findsOneWidget,
      );

      // بحث عربي بلا همزة/ياء صحيحة + حالة الفراغ وإعادة الضبط.
      await tester.enterText(
        find.byKey(const ValueKey<String>('reciter_search_field')),
        'غير موجود',
      );
      await tester.pumpAndSettle();
      expect(find.text('لا يوجد قرّاء مطابقون'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_reset_filters')),
      );
      await tester.pumpAndSettle();
      expect(savedFilters.last, ReciterTimingFilter.all);
      expect(
        find.byKey(const ValueKey<String>('reciter_option_abdulbasit')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('reciter_search_field')),
        'الكاظمى',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('reciter_option_amer_alkazemi')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('سلاسة البحث والتصفية والتمرير مع 45 قارئاً على شاشة 320x640',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final entries = List<ReciterPickerEntry>.generate(
        45,
        (i) => ReciterPickerEntry(
          id: 'r_$i',
          shortName: 'القارئ رقم ${i + 1}',
          sourceName: i.isEven ? 'Quran Foundation' : 'Archive.org',
          hasTimings: i.isEven,
        ),
      );
      ReciterPickerEntry? picked;
      var activeFilter = ReciterTimingFilter.all;

      await tester.pumpWidget(
        _wrapRtl(
          Scaffold(
            body: ReciterPickerSheet(
              label: 'القارئ',
              entries: entries,
              selectedId: 'r_0',
              initialFilter: activeFilter,
              primaryColor: Colors.teal,
              surfaceColor: Colors.white,
              mutedBg: const Color(0xFFF5F5F5),
              borderColor: const Color(0xFFE0E0E0),
              textPrimary: Colors.black87,
              textSecondary: Colors.black54,
              onFilterChanged: (f) => activeFilter = f,
              onEntrySelected: (e) => picked = e,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التصفية على "بدون تتبع" تخفي العناصر الزوجية وتبقي الفردية.
      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_filter_without_timings')),
      );
      await tester.pumpAndSettle();
      expect(activeFilter, ReciterTimingFilter.withoutTimings);
      expect(find.byKey(const ValueKey<String>('reciter_option_r_0')), findsNothing);

      // الرجوع إلى "الكل" والتمرير حتى العنصر رقم 45 ثم اختياره.
      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_filter_all')),
      );
      await tester.pumpAndSettle();

      final listScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      final lastItem = find.byKey(const ValueKey<String>('reciter_option_r_44'));
      await tester.scrollUntilVisible(
        lastItem,
        200,
        scrollable: listScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(lastItem);
      await tester.pumpAndSettle();
      expect(picked?.id, 'r_44');

      // البحث السريع يعيد النتيجة فوراً.
      await tester.enterText(
        find.byKey(const ValueKey<String>('reciter_search_field')),
        'رقم 37',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('reciter_option_r_36')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Dynamic server reciters catalog', () {
    test('parseRemoteReciters وvalidateHttpsUrlTemplate يتحققان من HTTPS والقالب ومنع التكرار', () {
      expect(
        validateHttpsUrlTemplate('https://cdn.example.com/audio/{sss}.mp3'),
        'https://cdn.example.com/audio/{sss}.mp3',
      );
      expect(
        validateHttpsUrlTemplate('http://cdn.example.com/audio/{sss}.mp3'),
        isNull,
      );
      expect(
        validateHttpsUrlTemplate('https://cdn.example.com/audio/001.mp3'),
        isNull,
      );
      expect(
        validateHttpsUrlTemplate('https://cdn.example.com/audio/{sss} .mp3'),
        isNull,
      );
      expect(
        validateHttpsUrlTemplate('https://cdn.example.com/audio/{sss}\n.mp3'),
        isNull,
      );

      final parsed = parseRemoteReciters(<String, Object?>{
        'reciters': <Object?>[
          <String, Object?>{
            'id': ' Remote_One ',
            'name': 'قارئ بعيد مباشر',
            'source': 'Archive.org',
            'hasTimings': false,
            'urlTemplate': 'https://cdn.example.com/reciter1/{sss}.mp3',
          },
          <String, Object?>{
            'id': 'remote_one',
            'name': 'مكرر يجب تجاهله',
            'source': 'Archive.org',
            'hasTimings': true,
            'urlTemplate': 'https://cdn.example.com/dup/{sss}.mp3',
          },
          <String, Object?>{
            'id': 'remote_api',
            'name': 'قارئ عبر الخادم',
            'source': '',
            'hasTimings': true,
            'urlTemplate': null,
          },
          <String, Object?>{
            'id': 'remote_empty_tpl',
            'name': 'قارئ بقالب فارغ',
            'source': 'MP3Quran',
            'hasTimings': true,
            'urlTemplate': '   ',
          },
          <String, Object?>{
            'id': 'insecure_http',
            'name': 'قارئ غير آمن',
            'source': 'Example',
            'hasTimings': false,
            'urlTemplate': 'http://insecure.example.com/{sss}.mp3',
          },
          <String, Object?>{
            'id': 'missing_token',
            'name': 'قارئ بلا رمز',
            'source': 'Example',
            'hasTimings': false,
            'urlTemplate': 'https://cdn.example.com/static.mp3',
          },
          <String, Object?>{
            'id': 'bad id!',
            'name': 'معرّف غير صالح',
            'source': 'Example',
            'hasTimings': false,
            'urlTemplate': null,
          },
          <String, Object?>{
            'id': 'bad_tpl_type',
            'name': 'نوع قالب غير صالح',
            'source': 'Example',
            'hasTimings': false,
            'urlTemplate': 123,
          },
          <String, Object?>{
            'id': 'ctrl_name',
            'name': 'اسم\nغير صالح',
            'source': 'Example',
            'hasTimings': false,
            'urlTemplate': null,
          },
        ],
      });

      expect(parsed.length, 3);
      expect(parsed[0].id, 'remote_one');
      expect(parsed[0].urlTemplate, 'https://cdn.example.com/reciter1/{sss}.mp3');
      expect(parsed[0].hasTimings, isFalse);
      expect(parsed[0].sourceName, 'Archive.org');

      expect(parsed[1].id, 'remote_api');
      expect(parsed[1].urlTemplate, isNull);
      expect(parsed[1].hasTimings, isTrue);
      expect(parsed[1].sourceName, QuranFoundationRecitationSource.sourceName);

      expect(parsed[2].id, 'remote_empty_tpl');
      expect(parsed[2].urlTemplate, isNull);
      expect(parsed[2].hasTimings, isTrue);
      expect(parsed[2].sourceName, 'MP3Quran');

      expect(parseRemoteReciters('invalid'), isEmpty);
      expect(parseRemoteReciters(<String, Object?>{'reciters': 'not-a-list'}), isEmpty);
    });

    test('mergeReciterCatalog يدمج دون تكرار ويحافظ على القرّاء المدمجين عند التعارض', () {
      final merged = mergeReciterCatalog(
        remote: const <ReciterCatalogEntry>[
          ReciterCatalogEntry(
            id: 'mustafa_ismail',
            shortName: 'تعارض مدمج',
            sourceName: 'Other',
            hasTimings: false,
          ),
          ReciterCatalogEntry(
            id: 'remote_new',
            shortName: 'قارئ جديد',
            sourceName: 'RemoteLib',
            hasTimings: false,
            urlTemplate: 'https://cdn.example.com/new/{sss}.mp3',
          ),
        ],
      );

      expect(merged.length, RecitationReciter.values.length + 1);
      final mustafa = merged.firstWhere((e) => e.id == 'mustafa_ismail');
      expect(mustafa.isRemote, isFalse);
      expect(mustafa.shortName, RecitationReciter.mustafaIsmail.shortName);
      expect(mustafa.hasTimings, isTrue);
      expect(merged.where((e) => e.id == 'mustafa_ismail').length, 1);

      final added = merged.last;
      expect(added.id, 'remote_new');
      expect(added.isRemote, isTrue);
      expect(added.hasUrlTemplate, isTrue);
    });

    test('QuranFoundationRecitationSource.fetchRecitersList يرسل list=true ويرفض الأخطاء', () async {
      Map<String, Object?>? capturedBody;
      String? capturedApiKey;
      String? capturedContentType;

      final source = QuranFoundationRecitationSource(
        endpoint: 'https://api.example.com/functions/v1/swift-api',
        apiKey: 'test-key-123',
        httpClientFactory: () => _FakeHttpClient((uri, req) async {
          capturedApiKey = req.headers.value('apikey');
          capturedContentType =
              req.headers.value(HttpHeaders.contentTypeHeader);
          capturedBody = jsonDecode(utf8.decode(req.writtenBytes))
              as Map<String, Object?>;
          return _FakeHttpClientResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'reciters': <Object?>[
                <String, Object?>{
                  'id': 'remote_fetch',
                  'name': 'قارئ الخادم',
                  'source': 'Quran Foundation',
                  'hasTimings': true,
                  'urlTemplate': null,
                },
              ],
            }),
          );
        }),
      );

      final fetched = await source.fetchRecitersList();
      expect(capturedApiKey, 'test-key-123');
      expect(capturedContentType, 'application/json');
      expect(capturedBody, <String, Object?>{'list': true});
      expect(fetched.length, 1);
      expect(fetched.first.id, 'remote_fetch');

      final failingSource = QuranFoundationRecitationSource(
        endpoint: 'https://api.example.com/functions/v1/swift-api',
        apiKey: 'test-key-123',
        httpClientFactory: () => _FakeHttpClient(
          (_, __) async =>
              _FakeHttpClientResponse(statusCode: 503, body: 'unavailable'),
        ),
      );
      await expectLater(
        failingSource.fetchRecitersList(),
        throwsA(isA<RecitationException>()),
      );

      final badPayloadSource = QuranFoundationRecitationSource(
        endpoint: 'https://api.example.com/functions/v1/swift-api',
        apiKey: 'test-key-123',
        httpClientFactory: () => _FakeHttpClient(
          (_, __) async =>
              _FakeHttpClientResponse(statusCode: 200, body: '{"ok":true}'),
        ),
      );
      await expectLater(
        badPayloadSource.fetchRecitersList(),
        throwsA(isA<RecitationException>()),
      );
    });

    test('حفظ آخر قائمة قراء بعيدة والرجوع إليها عند فشل التحديث', () async {
      const cachedEntry = ReciterCatalogEntry(
        id: 'cached_reciter',
        shortName: 'قارئ محفوظ',
        sourceName: 'Archive.org',
        hasTimings: false,
        urlTemplate: 'https://cdn.example.com/cached/{sss}.mp3',
      );
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await QuranRecitationService.saveRemoteReciters(
        const <ReciterCatalogEntry>[cachedEntry],
      );
      await QuranRecitationService.saveReciterId('cached_reciter');

      final loadedList = await QuranRecitationService.loadSavedRemoteReciters();
      expect(loadedList.length, 1);
      expect(loadedList.first.id, 'cached_reciter');
      expect(loadedList.first.urlTemplate, cachedEntry.urlTemplate);
      expect(
        await QuranRecitationService.loadSavedReciterId(),
        'cached_reciter',
      );

      // إدخال رابط http غير آمن في التخزين يجب أن يُرفض عند القراءة.
      SharedPreferences.setMockInitialValues(<String, Object>{
        QuranRecitationService.remoteRecitersCacheKey: jsonEncode(
          <String, Object?>{
            'reciters': <Object?>[
              <String, Object?>{
                'id': 'bad_cached',
                'name': 'غير آمن',
                'source': 'X',
                'hasTimings': false,
                'urlTemplate': 'http://evil.example.com/{sss}.mp3',
              },
              cachedEntry.toJson(),
            ],
          },
        ),
      });
      final sanitizedLoaded =
          await QuranRecitationService.loadSavedRemoteReciters();
      expect(sanitizedLoaded.map((e) => e.id).toList(), <String>['cached_reciter']);

      // عند فشل fetchRecitersList تبقى القائمة المحفوظة كما هي دون فقدان.
      final updatedRemote = <List<ReciterCatalogEntry>>[];
      final failingCatalog = _FakeCatalogRecitationSource(
        listFetcher: () async => throw const RecitationException(
          RecitationErrorKind.networkUnavailable,
          'offline',
        ),
      );
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciterId: 'cached_reciter',
        initialRemoteReciters: sanitizedLoaded,
        onRemoteRecitersUpdated: (list) async => updatedRemote.add(list),
        source: failingCatalog,
        engine: _FakeAudioEngine(),
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.refreshRecitersCatalog();
      expect(failingCatalog.listCalls, 1);
      expect(updatedRemote, isEmpty);
      expect(controller.activeReciterId, 'cached_reciter');
      expect(
        controller.reciterCatalog.any((e) => e.id == 'cached_reciter'),
        isTrue,
      );
    });

    test('تشغيل قارئ بعيد مع urlTemplate دون استدعاء swift-api ومع تحديث إشعار الخلفية', () async {
      const remoteDirect = ReciterCatalogEntry(
        id: 'remote_direct',
        shortName: 'السيد علي الموسوي',
        sourceName: 'Archive.org',
        hasTimings: false,
        urlTemplate: 'https://archive.org/download/remote_item/{sss}.mp3',
      );
      final source = _FakeCatalogRecitationSource(
        listFetcher: () async => const <ReciterCatalogEntry>[remoteDirect],
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciterId: remoteDirect.id,
        initialRemoteReciters: const <ReciterCatalogEntry>[remoteDirect],
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      final handler = QuranRecitationAudioHandler(controller);
      addTearDown(() async {
        await handler.stop();
        controller.dispose();
      });

      await controller.play();
      expect(source.resolveCalls, 0);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/remote_item/001.mp3',
      );
      expect(controller.activeAyahRef, isNull);
      expect(controller.sourceAttribution, contains('Archive.org'));
      expect(handler.mediaItem.value?.artist, 'السيد علي الموسوي');
      expect(handler.mediaItem.value?.album, 'القرآن الكريم • Archive.org');

      await controller.nextSurah();
      expect(source.resolveCalls, 0);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/remote_item/002.mp3',
      );
    });

    test('تشغيل قارئ بعيد بدون urlTemplate يستدعي swift-api ويعزل الكاش ويُفعّل التوقيتات', () async {
      const remoteApi = ReciterCatalogEntry(
        id: 'remote_timed',
        shortName: 'قارئ بتتبع',
        sourceName: 'Quran Foundation',
        hasTimings: true,
        urlTemplate: null,
      );
      final source = _FakeCatalogRecitationSource(
        trackByIdBuilder: (surah, reciterId) async => RecitationTrack(
          audioUrl: 'https://cdn.example.com/$reciterId/$surah.mp3',
          sourceName: 'MP3Quran',
          timestamps: const <AyahTimestamp>[
            AyahTimestamp(
              surahNumber: 1,
              ayahNumber: 1,
              timestampFromMs: 0,
              timestampToMs: 4000,
            ),
            AyahTimestamp(
              surahNumber: 1,
              ayahNumber: 2,
              timestampFromMs: 4000,
              timestampToMs: 9000,
            ),
          ],
        ),
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialReciterId: remoteApi.id,
        initialRemoteReciters: const <ReciterCatalogEntry>[remoteApi],
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await controller.play();
      expect(source.callsByIdKey[(remoteApi.id, 1)], 1);
      expect(
        engine.lastPlayedUrl,
        'https://cdn.example.com/remote_timed/1.mp3',
      );
      expect(controller.sourceAttribution, contains('MP3Quran'));

      engine.emitPosition(const Duration(milliseconds: 5000));
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeAyahRef, '1:2');

      // التبديل إلى قارئ مدمج ثم العودة يستخدم الكاش المعزول دون طلب إضافي.
      await controller.selectReciter(RecitationReciter.abdulbasit);
      expect(source.callsByIdKey[(RecitationReciter.abdulbasit.id, 1)], 1);
      await controller.selectReciterEntry(remoteApi);
      expect(source.callsByIdKey[(remoteApi.id, 1)], 1);
    });

    testWidgets('القراء البعيدون يظهرون مع المدمجين مع بحث وتصفية واختيار في RecitationPlayerSheet', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const remoteEntry = ReciterCatalogEntry(
        id: 'remote_husseini',
        shortName: 'حسن الحسيني',
        sourceName: 'Archive.org',
        hasTimings: false,
        urlTemplate: 'https://archive.org/download/husseini/{sss}.mp3',
      );
      final savedIds = <String>[];
      final source = _FakeCatalogRecitationSource(
        listFetcher: () async => const <ReciterCatalogEntry>[remoteEntry],
      );
      final engine = _FakeAudioEngine();
      final controller = QuranRecitationController(
        surahNumber: 1,
        surahName: 'الفاتحة',
        initialRemoteReciters: const <ReciterCatalogEntry>[remoteEntry],
        onReciterIdChanged: (id) async => savedIds.add(id),
        source: source,
        engine: engine,
        autoAdvance: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapRtl(RecitationPlayerSheet(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_picker_button')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('reciter_filter_without_timings')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('reciter_search_field')),
        'الحسينى',
      );
      await tester.pumpAndSettle();

      final remoteOption =
          find.byKey(const ValueKey<String>('reciter_option_remote_husseini'));
      expect(remoteOption, findsOneWidget);
      expect(
        find.descendant(of: remoteOption, matching: find.text('بدون تتبع')),
        findsOneWidget,
      );

      await tester.tap(remoteOption);
      await tester.pumpAndSettle();

      expect(controller.activeReciterId, 'remote_husseini');
      expect(savedIds, <String>['remote_husseini']);
      expect(
        engine.lastPlayedUrl,
        'https://archive.org/download/husseini/001.mp3',
      );
      expect(source.resolveCalls, 0);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeCatalogRecitationSource
    implements QuranRecitationReciterSource, QuranRecitationCatalogSource {
  _FakeCatalogRecitationSource({
    this.listFetcher,
    this.trackByIdBuilder,
  });

  final Future<List<ReciterCatalogEntry>> Function()? listFetcher;
  final Future<RecitationTrack> Function(int surahNumber, String reciterId)?
      trackByIdBuilder;
  final Map<(String, int), int> callsByIdKey = <(String, int), int>{};
  int listCalls = 0;
  int resolveCalls = 0;

  @override
  RecitationSourceInfo get info => const RecitationSourceInfo(
        id: 'fake_catalog_source',
        name: QuranFoundationRecitationSource.attributionText,
        isEnabled: true,
      );

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async {
    listCalls++;
    final fetcher = listFetcher;
    if (fetcher != null) {
      return fetcher();
    }
    return const <ReciterCatalogEntry>[];
  }

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    final track = await resolveTrack(surahNumber);
    return track.audioUrl;
  }

  @override
  Future<RecitationTrack> resolveTrack(int surahNumber) {
    return resolveTrackForReciter(
      surahNumber,
      reciter: RecitationReciter.defaultReciter,
    );
  }

  @override
  Future<RecitationTrack> resolveTrackForReciter(
    int surahNumber, {
    required RecitationReciter reciter,
  }) {
    return resolveTrackForReciterId(
      surahNumber,
      reciterId: reciter.id,
      fallbackSourceName: reciter.sourceName,
    );
  }

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  }) async {
    resolveCalls++;
    final key = (reciterId, surahNumber);
    callsByIdKey[key] = (callsByIdKey[key] ?? 0) + 1;
    final builder = trackByIdBuilder;
    if (builder != null) {
      return builder(surahNumber, reciterId);
    }
    return RecitationTrack(
      audioUrl: 'https://cdn.example.com/$reciterId/$surahNumber.mp3',
      sourceName: fallbackSourceName,
    );
  }
}

class _PreloadableFakeAudioEngine extends _FakeAudioEngine
    implements PreloadableQuranAudioEngine {
  final List<String> preloadedUrls = <String>[];
  Object? Function(String url)? failPlayIf;

  @override
  Future<void> preloadUrl(String httpsUrl) async {
    final validated = validateHttpsAudioUrl(httpsUrl);
    if (validated != null) {
      preloadedUrls.add(validated);
    }
  }

  @override
  Future<void> playUrl(String httpsUrl) async {
    final error = failPlayIf?.call(httpsUrl);
    if (error != null) {
      playUrlCalls++;
      throw error;
    }
    await super.playUrl(httpsUrl);
  }
}
