import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexews/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Gazete ve ayarlar açılır', (tester) async {
    final day = localDay(DateTime.now());
    final edition = jsonEncode({
      'date': day,
      'articles': [
        {
          'title': 'Teknoloji manşeti',
          'summary': 'Günlük özet.',
          'category': 'Yazılım',
          'why': 'Önem açıklaması.',
          'source': 'Kaynak',
          'url': 'https://example.com'
        }
      ]
    });
    SharedPreferences.setMockInitialValues(
        {'edition': edition, 'lastFetchDay': day, 'archive_$day': edition});
    await tester.pumpWidget(const Nexews());
    await tester.pumpAndSettle();
    expect(find.text('NEXEWS'), findsOneWidget);
    expect(find.text('Teknoloji manşeti'), findsOneWidget);
    await tester.tap(find.text('Yapay Zeka'));
    await tester.pumpAndSettle();
    expect(find.text('Bu kategoride henüz haber yok.'), findsOneWidget);
    await tester.tap(find.text('Yazılım'));
    await tester.pumpAndSettle();
    expect(find.text('Teknoloji manşeti'), findsOneWidget);
    await tester.tap(find.byTooltip('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('Baskı arşivi'), findsOneWidget);
    await tester.tap(find.text('Baskı arşivi'));
    await tester.pumpAndSettle();
    expect(find.text('Baskı arşivi'), findsNWidgets(2));
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
