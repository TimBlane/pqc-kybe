import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/widgets/pqc_kybe_logo.dart';

void main() {
  group('PqcKybeLogo Pair 1 dual-theme vector emblem', () {
    testWidgets('renders badge and bare variants in dark and light themes', (tester) async {
      for (final theme in [ThemeData.dark(), ThemeData.light()]) {
        for (final style in PqcKybeLogoStyle.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: PqcKybeLogo(size: 46, style: style),
                ),
              ),
            ),
          );

          final logoFinder = find.byType(PqcKybeLogo);
          expect(logoFinder, findsOneWidget);
          expect(find.bySemanticsLabel('PQC-Kybe emblem'), findsOneWidget);
          expect(tester.getSize(logoFinder), const Size(46, 46));
        }
      }
    });

    testWidgets('respects explicit brightnessOverride', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: const Scaffold(
            body: Center(
              child: PqcKybeLogo(
                size: 30,
                brightnessOverride: Brightness.dark,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(PqcKybeLogo), findsOneWidget);
      expect(tester.getSize(find.byType(PqcKybeLogo)), const Size(30, 30));
    });
  });
}
