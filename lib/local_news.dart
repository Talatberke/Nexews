import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

const feeds = {
  'Ars Technica': 'https://feeds.arstechnica.com/arstechnica/index',
  'TechCrunch': 'https://techcrunch.com/feed/',
  'The Verge': 'https://www.theverge.com/rss/index.xml',
  'Webrazzi': 'https://webrazzi.com/feed',
};

String plainText(String input) => input
    .replaceAll(RegExp(r'<[^>]+>'), ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String categoryFor(String text) {
  final t = text.toLowerCase();
  if (RegExp(r'\bai\b|openai|chatgpt|artificial intelligence|yapay zeka|gemini')
      .hasMatch(t)) {
    return 'Yapay Zeka';
  }
  if (RegExp(r'chip|hardware|iphone|processor|işlemci|telefon').hasMatch(t)) {
    return 'Donanım';
  }
  if (RegExp(r'startup|funding|venture|girişim|yatırım').hasMatch(t)) {
    return 'Girişim';
  }
  if (RegExp(r'software|security|developer|yazılım|siber').hasMatch(t)) {
    return 'Yazılım';
  }
  return 'Teknoloji';
}

Future<List<Map<String, dynamic>>> readFeed(String name, String url) async {
  try {
    final response =
        await http.get(Uri.parse(url)).timeout(const Duration(seconds: 18));
    if (response.statusCode != 200) return [];
    final doc = XmlDocument.parse(utf8.decode(response.bodyBytes));
    final entries = [
      ...doc.findAllElements('item'),
      ...doc.findAllElements('entry')
    ];
    final rows = <Map<String, dynamic>>[];
    for (final entry in entries.take(25)) {
      String field(String key) =>
          entry.findElements(key).firstOrNull?.innerText ?? '';
      final title = plainText(field('title'));
      final linkElement = entry.findElements('link').firstOrNull;
      final link =
          linkElement?.getAttribute('href') ?? linkElement?.innerText ?? '';
      final desc = plainText([
        field('description'),
        field('summary'),
        field('content')
      ].firstWhere((s) => s.isNotEmpty, orElse: () => ''));
      if (title.isEmpty ||
          desc.isEmpty ||
          !link.startsWith('https://') ||
          RegExp(r'you won.t believe|shocking|inanamay|şok',
                  caseSensitive: false)
              .hasMatch(title)) {
        continue;
      }
      final sentences = desc.split(RegExp(r'(?<=[.!?])\s+'));
      final category = categoryFor('$title $desc');
      rows.add({
        'title': title,
        'summary': sentences.take(4).join(' '),
        'url': link,
        'source': name,
        'category': category,
        'why':
            'Bu gelişme, ${category.toLowerCase()} alanındaki ürünleri ve sektörü etkileyebilir.'
      });
    }
    return rows;
  } catch (_) {
    return [];
  }
}

Future<Map<String, dynamic>> fetchLocalEdition() async {
  final feedsData =
      await Future.wait(feeds.entries.map((e) => readFeed(e.key, e.value)));
  final candidates = feedsData.expand((e) => e).toList();
  int score(Map<String, dynamic> a) {
    final text = '${a['title']} ${a['summary']}'.toLowerCase();
    return [
      'security',
      'launch',
      'research',
      'regulation',
      'openai',
      'chip',
      'privacy',
      'siber'
    ].where(text.contains).length;
  }

  candidates.sort((a, b) => score(b).compareTo(score(a)));
  final selected = <Map<String, dynamic>>[];
  final words = <Set<String>>[];
  for (final row in candidates) {
    final current = (row['title'] as String)
        .toLowerCase()
        .split(RegExp(r'\W+'))
        .where((w) => w.length > 3)
        .toSet();
    if (words.any((old) =>
        current.intersection(old).length / (current.union(old).length + 1) >
        .48)) {
      continue;
    }
    selected.add(row);
    words.add(current);
    if (selected.length == 80) break;
  }
  if (selected.isEmpty) throw Exception('RSS kaynaklarına ulaşılamadı.');
  final now = DateTime.now();
  final date =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  return {'date': date, 'articles': selected};
}
