import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/screens/settings/about_screen.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/utils/app_licenses.dart';

void main() {
  testWidgets('About credits the original author and bundles the full license', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    final license = await tester.runAsync(() => plebeianLicenses().single);
    expect(license!.packages, ['Plebeian']);
    final notice = license.paragraphs.map((p) => p.text).join('\n');
    expect(notice, contains(plebeianCredit));
    expect(notice, contains('GNU GENERAL PUBLIC LICENSE'));
    expect(notice, contains('END OF TERMS AND CONDITIONS'));

    // Use a small registry so the test scrolls through a predictable package list.
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    LicenseRegistry.addLicense(() async* {
      yield const LicenseEntryWithLineBreaks(['Another package'], 'Another notice');
      yield license;
    });
    await tester.pumpWidget(MaterialApp(theme: designTheme(Brightness.dark), home: const AboutScreen()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(t.app.title), findsOneWidget);
    expect(find.text(plebeianCredit), findsOneWidget);
    expect(find.text(t.about.openSourceLicenses), findsOneWidget);

    await tester.tap(find.text(t.about.openSourceLicenses));
    await tester.pumpAndSettle();
    final heading = find.text('Plebeian');
    expect(heading, findsOneWidget);
    await tester.tap(heading);
    await tester.pumpAndSettle();
    expect(find.text(plebeianCredit), findsOneWidget);
  });
}
