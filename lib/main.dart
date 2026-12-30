import 'dart:io';
import 'package:workmanager/workmanager.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'article_translation.dart';
import 'local_news.dart';

const newsEndpoint = String.fromEnvironment('NEWS_API', defaultValue: '');

Future<Map<String, dynamic>> getEdition() async {
  if (newsEndpoint.isEmpty) return fetchLocalEdition();
  final response = await http
      .get(Uri.parse(newsEndpoint))
      .timeout(const Duration(seconds: 25));
  if (response.statusCode != 200) throw Exception('HTTP');
  return Map<String, dynamic>.from(jsonDecode(utf8.decode(response.bodyBytes)));
}

String localDay(DateTime now) =>
    '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final now = DateTime.now();
      final minutes = prefs.getInt('time') ?? 510;
      final release =
          DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
      if (now.isBefore(release) ||
          prefs.getString('lastFetchDay') == localDay(now)) {
        return true;
      }
      final data = await getEdition();
      if (data['articles'] is! List || (data['articles'] as List).isEmpty) {
        return false;
      }
      final encoded = jsonEncode(data);
      await prefs.setString('edition', encoded);
      await prefs.setString('archive_${localDay(now)}', encoded);
      await prefs.setString('lastFetchDay', localDay(now));
      return true;
    } catch (_) {
      return false;
    }
  });
}

final navigatorKey = GlobalKey<NavigatorState>();
final notifications = FlutterLocalNotificationsPlugin();
const paper = Color(0xfff9f7f1);
const ink = Color(0xff121212);
const burgundy = Color(0xff762d40);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  if (Platform.isAndroid || Platform.isIOS) {
    try {
      await Workmanager().initialize(callbackDispatcher);
      await Workmanager().registerPeriodicTask(
          'nexews.daily.sync', 'editionSync',
          frequency: const Duration(minutes: 15),
          constraints: Constraints(networkType: NetworkType.connected));
    } catch (e) {
      debugPrint('Background sync setup: $e');
    }
  }
  try {
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone));
    await notifications.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings()));
  } catch (e) {
    debugPrint('Notification setup: $e');
  }
  runApp(const Nexews());
}

Future<void> scheduleEdition(TimeOfDay time) async {
  final android = notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  await notifications
      .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>()
      ?.requestPermissions(alert: true, badge: true, sound: true);
  final now = tz.TZDateTime.now(tz.local);
  var next = tz.TZDateTime(
      tz.local, now.year, now.month, now.day, time.hour, time.minute);
  if (!next.isAfter(now)) {
    next = tz.TZDateTime(
        tz.local, now.year, now.month, now.day + 1, time.hour, time.minute);
  }
  await notifications.zonedSchedule(
      1,
      'Günün Teknoloji Baskısı Hazır.',
      'Nexews günlük gazetenizi okumaya davet ediyor.',
      next,
      const NotificationDetails(
          android: AndroidNotificationDetails('daily_edition', 'Günlük baskı',
              channelDescription: 'Günlük gazete hatırlatıcısı',
              importance: Importance.high),
          iOS: DarwinNotificationDetails()),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time);
}

class Nexews extends StatefulWidget {
  const Nexews({super.key});
  @override
  State<Nexews> createState() => _NexewsState();
}

class _NexewsState extends State<Nexews> with WidgetsBindingObserver {
  BuildContext get uiContext => navigatorKey.currentState!.overlay!.context;
  Timer? timer;
  final ScrollController feedScroll = ScrollController();
  String selectedCategory = 'Tümü';
  int visibleCount = 12;
  bool loadingMore = false;
  bool feedExhausted = false;
  DateTime? lastMoreAttempt;
  static const categories = [
    'Tümü',
    'Yapay Zeka',
    'Yazılım',
    'Donanım',
    'Girişim',
    'Teknoloji'
  ];

  List<int> get matchingIndices => [
        for (var i = 0; i < articles.length; i++)
          if (selectedCategory == 'Tümü' ||
              articles[i]['category'] == selectedCategory)
            i
      ];

  void onFeedScroll() {
    if (!feedScroll.hasClients || feedScroll.position.extentAfter > 700) return;
    final count = matchingIndices.length;
    if (visibleCount < count) {
      setState(() => visibleCount += 12);
    } else if (!viewingArchive && !feedExhausted && !loadingMore) {
      loadMore();
    }
  }

  Future<void> loadMore({bool retry = false}) async {
    if (loadingMore || viewingArchive) return;
    if (!retry &&
        lastMoreAttempt != null &&
        DateTime.now().difference(lastMoreAttempt!) <
            const Duration(minutes: 5)) {
      return;
    }
    setState(() {
      loadingMore = true;
      lastMoreAttempt = DateTime.now();
    });
    try {
      final data = await getEdition();
      final incoming = List<dynamic>.from(data['articles'] as List);
      if (!mounted) return;
      final known = articles.map((a) => a['url']).toSet();
      final fresh = incoming.where((a) => known.add(a['url'])).toList();
      setState(() {
        articles = [...articles, ...fresh];
        visibleCount += 12;
        feedExhausted = fresh.isEmpty;
      });
      if (fresh.isNotEmpty) {
        await prefs.setString(
            'edition', jsonEncode({'date': edition, 'articles': articles}));
      }
    } catch (_) {
      if (mounted) setState(() => feedExhausted = true);
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  void selectCategory(String value) {
    setState(() {
      selectedCategory = value;
      visibleCount = 12;
      feedExhausted = false;
    });
    if (feedScroll.hasClients) feedScroll.jumpTo(0);
  }

  TimeOfDay time = const TimeOfDay(hour: 8, minute: 30);
  List<dynamic> articles = [];
  String? edition;
  String status = '';
  bool busy = false;
  bool settings = false;
  bool dark = false;
  late SharedPreferences prefs;
  @override
  void initState() {
    super.initState();
    feedScroll.addListener(onFeedScroll);
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(minutes: 1), (_) => checkEdition());
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    feedScroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) checkEdition();
  }

  String dayKey(DateTime now) =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  Future<void> checkEdition() async {
    if (!mounted || !initialized) return;
    await prefs.reload();
    final stored = prefs.getString('edition');
    if (!viewingArchive &&
        stored != null &&
        prefs.getString('lastFetchDay') == dayKey(DateTime.now())) {
      final data = jsonDecode(stored);
      if (mounted) {
        setState(() {
          articles = data['articles'];
          edition = data['date'];
        });
      }
    }
    final now = DateTime.now();
    final release =
        DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!now.isBefore(release) &&
        prefs.getString('lastFetchDay') != dayKey(now)) {
      await refresh();
    } else if (mounted) {
      setState(() {});
    }
  }

  bool initialized = false;
  bool viewingArchive = false;

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('edition');
    if (saved != null) {
      try {
        final data = jsonDecode(saved);
        articles = data['articles'];
        edition = data['date'];
      } catch (_) {}
    }
    final minutes = prefs.getInt('time') ?? 510;
    time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    dark = prefs.getBool('dark') ?? false;
    initialized = true;
    if (mounted) setState(() {});
    await checkEdition();
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      status = '';
    });
    try {
      final data = await getEdition();
      if (data['articles'] is! List || (data['articles'] as List).isEmpty) {
        throw Exception('Empty');
      }
      final day = dayKey(DateTime.now());
      await prefs.setString('edition', jsonEncode(data));
      await prefs.setString('archive_$day', jsonEncode(data));
      await prefs.setString('lastFetchDay', day);
      if (mounted) {
        setState(() {
          articles = data['articles'];
          edition = data['date'];
          viewingArchive = false;
          visibleCount = 12;
          feedExhausted = false;
          lastMoreAttempt = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          status = articles.isEmpty
              ? 'Baskı henüz alınamadı. Haber servisini kontrol edip yeniden deneyin.'
              : 'Çevrimdışı arşiv gösteriliyor.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> chooseTime() async {
    final picked = await showTimePicker(
        context: uiContext,
        initialTime: time,
        helpText: 'BASKI SAATİNİ SEÇİN',
        cancelText: 'Vazgeç',
        confirmText: 'Kaydet');
    if (picked == null || !mounted) return;
    await HapticFeedback.selectionClick();
    await prefs.setInt('time', picked.hour * 60 + picked.minute);
    setState(() {
      time = picked;
    });
    try {
      await scheduleEdition(picked);
      if (mounted) {
        ScaffoldMessenger.of(uiContext).showSnackBar(
            const SnackBar(content: Text('Baskı saati kaydedildi.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(uiContext).showSnackBar(const SnackBar(
            content: Text('Bildirim planlanamadı. İzinleri kontrol edin.')));
      }
    }
  }

  Future<void> showArchive() async {
    final keys = prefs
        .getKeys()
        .where((key) => key.startsWith('archive_'))
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final selected = await showDialog<String>(
        context: uiContext,
        builder: (context) => AlertDialog(
              title: const Text('Baskı arşivi'),
              content: SizedBox(
                  width: 320,
                  child: keys.isEmpty
                      ? const Text('Henüz kaydedilmiş baskı yok.')
                      : ListView(shrinkWrap: true, children: [
                          for (final key in keys)
                            ListTile(
                                title: Text(key.substring(8)),
                                onTap: () => Navigator.pop(context, key))
                        ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Kapat'))
              ],
            ));
    if (selected == null || !mounted) return;
    final saved = prefs.getString(selected);
    if (saved == null) return;
    final data = jsonDecode(saved);
    setState(() {
      articles = data['articles'];
      edition = data['date'];
      viewingArchive = true;
      settings = false;
    });
  }

  Future<void> openSource(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !['https', 'http'].contains(uri.scheme)) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!opened && mounted) {
        ScaffoldMessenger.of(uiContext)
            .showSnackBar(const SnackBar(content: Text('Kaynak açılamadı.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(uiContext)
            .showSnackBar(const SnackBar(content: Text('Kaynak açılamadı.')));
      }
    }
  }

  final Map<String, Map<String, dynamic>> translated = {};
  final Set<String> translating = {};

  Future<void> translateItem(int index) async {
    final article = Map<String, dynamic>.from(articles[index]);
    final key = article['url'] as String;
    final target = await showDialog<String>(
        context: uiContext,
        builder: (context) => AlertDialog(
              title: const Text('Haberi çevir'),
              content: const Text(
                  'Çeviri cihazda yapılır. İlk kullanımda dil modeli internetten indirilir.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, 'tr'),
                    child: const Text('Türkçe')),
                TextButton(
                    onPressed: () => Navigator.pop(context, 'en'),
                    child: const Text('English')),
              ],
            ));
    if (target == null || !mounted) return;
    setState(() => translating.add(key));
    try {
      final result = await translateArticle(article, target);
      if (mounted) setState(() => translated[key] = result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(uiContext).showSnackBar(const SnackBar(
            content: Text(
                'Çeviri yapılamadı. İnternet bağlantısını kontrol edin.')));
      }
    } finally {
      if (mounted) setState(() => translating.remove(key));
    }
  }

  Map<String, dynamic> displayArticle(int index) {
    final article = Map<String, dynamic>.from(articles[index]);
    return translated[article['url']] ?? article;
  }

  String get clockText =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  String get countdown {
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!next.isAfter(now)) {
      next = DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
    }
    final d = next.difference(now);
    return '${d.inHours} sa ${d.inMinutes.remainder(60)} dk';
  }

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xff161618) : paper;
    final fg = dark ? const Color(0xfff4f0e8) : ink;
    final accent = dark ? const Color(0xffefa9b9) : burgundy;
    final theme = ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
            seedColor: burgundy,
            brightness: dark ? Brightness.dark : Brightness.light),
        textTheme: TextTheme(
            bodyMedium: TextStyle(color: fg, height: 1.5),
            bodyLarge: TextStyle(color: fg, height: 1.5)));
    final matches = matchingIndices;
    return MaterialApp(
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(children: [
                          Expanded(
                              child: RefreshIndicator(
                                  onRefresh: refresh,
                                  child: ListView(
                                      controller: feedScroll,
                                      padding: const EdgeInsets.fromLTRB(
                                          24, 16, 24, 32),
                                      children: [
                                        Row(children: [
                                          Expanded(
                                              child: Text('NEXEWS',
                                                  style: TextStyle(
                                                      fontFamily: 'serif',
                                                      fontSize: 40,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      letterSpacing: -2,
                                                      color: fg))),
                                          IconButton(
                                              tooltip: 'Ayarlar',
                                              onPressed: () => setState(
                                                  () => settings = !settings),
                                              icon: Icon(
                                                  settings
                                                      ? Icons.close
                                                      : Icons.tune,
                                                  color: fg)),
                                        ]),
                                        Text('TEKNOLOJİ GAZETESİ',
                                            style: TextStyle(
                                                color: accent,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                letterSpacing: 2.4)),
                                        const SizedBox(height: 16),
                                        Divider(
                                            height: 2, thickness: 2, color: fg),
                                        const SizedBox(height: 12),
                                        Row(children: [
                                          Expanded(
                                              child: Text(
                                                  edition == null
                                                      ? 'GÜNLÜK BASKI'
                                                      : 'BASKI  /  $edition',
                                                  style: TextStyle(
                                                      color: fg,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 1))),
                                          TextButton.icon(
                                              onPressed: chooseTime,
                                              icon: const Icon(Icons.schedule,
                                                  size: 18),
                                              label: Text(clockText)),
                                        ]),
                                        Divider(height: 2, color: fg),
                                        if (settings) ...[
                                          ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              title: const Text(
                                                  'Günlük baskı saati'),
                                              subtitle: Text(clockText),
                                              trailing: const Icon(Icons.edit),
                                              onTap: chooseTime),
                                          ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              title: const Text('Baskı arşivi'),
                                              leading: const Icon(
                                                  Icons.archive_outlined),
                                              onTap: showArchive),
                                          SwitchListTile(
                                              contentPadding: EdgeInsets.zero,
                                              title: const Text('Koyu tema'),
                                              value: dark,
                                              onChanged: (v) {
                                                prefs.setBool('dark', v);
                                                setState(() => dark = v);
                                              }),
                                        ],
                                        if (viewingArchive)
                                          TextButton.icon(
                                            onPressed: () {
                                              final saved =
                                                  prefs.getString('edition');
                                              if (saved == null) return;
                                              final data = jsonDecode(saved);
                                              setState(() {
                                                articles = data['articles'];
                                                edition = data['date'];
                                                viewingArchive = false;
                                              });
                                            },
                                            icon: const Icon(Icons.arrow_back),
                                            label:
                                                const Text('Son baskıya dön'),
                                          ),
                                        const SizedBox(height: 12),
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(children: [
                                            for (final category in categories)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 8),
                                                child: ChoiceChip(
                                                  label: Text(category),
                                                  selected: selectedCategory ==
                                                      category,
                                                  onSelected: (_) =>
                                                      selectCategory(category),
                                                ),
                                              ),
                                          ]),
                                        ),
                                        if (status.isNotEmpty)
                                          Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 12),
                                              child: Text(status,
                                                  style: TextStyle(
                                                      color: accent))),
                                        if (busy)
                                          const LinearProgressIndicator(),
                                        if (articles.isEmpty && !busy) ...[
                                          const SizedBox(height: 40),
                                          Text('Bir sonraki baskı',
                                              style: TextStyle(
                                                  fontFamily: 'serif',
                                                  fontSize: 34,
                                                  color: fg,
                                                  fontWeight: FontWeight.bold)),
                                          Text('Baskıya $countdown kaldı.',
                                              style: TextStyle(color: fg)),
                                          const SizedBox(height: 16),
                                          OutlinedButton(
                                              onPressed: refresh,
                                              child:
                                                  const Text('Baskıyı yenile')),
                                        ],
                                        if (articles.isNotEmpty &&
                                            matches.isEmpty)
                                          const Padding(
                                              padding: EdgeInsets.all(24),
                                              child: Text(
                                                  'Bu kategoride henüz haber yok.')),
                                        for (final i
                                            in matches.take(visibleCount)) ...[
                                          const SizedBox(height: 24),
                                          Text(
                                              i == matches.first
                                                  ? 'MANŞET  /  ${articles[i]['category']}'
                                                  : '${articles[i]['category']}  /  KISA ÖZ',
                                              style: TextStyle(
                                                  color: accent,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 1.3)),
                                          const SizedBox(height: 8),
                                          InkWell(
                                            onTap: () => openSource(
                                                articles[i]['url'] ?? ''),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                    displayArticle(
                                                            i)['title'] ??
                                                        '',
                                                    style: TextStyle(
                                                        fontFamily: 'serif',
                                                        color: fg,
                                                        fontSize:
                                                            i == matches.first
                                                                ? 36
                                                                : 25,
                                                        height: 1.13,
                                                        fontWeight:
                                                            FontWeight.w800)),
                                                const SizedBox(height: 12),
                                                Text(
                                                    displayArticle(
                                                            i)['summary'] ??
                                                        '',
                                                    style: TextStyle(
                                                        color: fg,
                                                        fontSize: 16,
                                                        height: 1.55)),
                                              ],
                                            ),
                                          ),
                                          if (i != matches.first) ...[
                                            const SizedBox(height: 16),
                                            Container(
                                                padding:
                                                    const EdgeInsets.all(14),
                                                decoration: BoxDecoration(
                                                    border: Border(
                                                        left: BorderSide(
                                                            color: accent,
                                                            width: 3))),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text('NEDEN ÖNEMLİ?',
                                                          style: TextStyle(
                                                              color: accent,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                              fontSize: 12,
                                                              letterSpacing:
                                                                  1)),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                          displayArticle(
                                                                  i)['why'] ??
                                                              '',
                                                          style: TextStyle(
                                                              color: fg)),
                                                    ])),
                                          ],
                                          TextButton.icon(
                                              onPressed: translating.contains(
                                                      articles[i]['url'])
                                                  ? null
                                                  : () => translateItem(i),
                                              icon: const Icon(Icons.translate),
                                              label: Text(translating.contains(
                                                      articles[i]['url'])
                                                  ? 'Çevriliyor…'
                                                  : 'Çevir / Translate')),
                                          TextButton.icon(
                                              onPressed: () => openSource(
                                                  articles[i]['url'] ?? ''),
                                              icon: const Icon(
                                                  Icons.open_in_new,
                                                  size: 16),
                                              label: Text(
                                                  'Kaynağa git · ${articles[i]['source'] ?? ''}')),
                                          Divider(
                                              height: 2,
                                              color: fg.withValues(alpha: .55)),
                                        ],
                                        if (matches.isNotEmpty &&
                                            visibleCount < matches.length)
                                          TextButton(
                                              onPressed: () => setState(
                                                  () => visibleCount += 12),
                                              child: const Text(
                                                  'Daha fazla haber')),
                                        if (!viewingArchive &&
                                            visibleCount >= matches.length) ...[
                                          if (loadingMore)
                                            const LinearProgressIndicator(),
                                          TextButton.icon(
                                            onPressed: loadingMore
                                                ? null
                                                : () => loadMore(retry: true),
                                            icon: const Icon(Icons.refresh),
                                            label: const Text(
                                                'Yeni haberleri kontrol et'),
                                          ),
                                        ],
                                        const SizedBox(height: 24),
                                        Text(
                                            'NEXEWS  /  GÜNLÜK TEKNOLOJİ BASKISI',
                                            style: TextStyle(
                                                color: accent,
                                                fontSize: 11,
                                                letterSpacing: 1.2)),
                                      ]))),
                        ]))))));
  }
}
