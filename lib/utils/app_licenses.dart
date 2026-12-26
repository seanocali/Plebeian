import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const plebeianCredit = 'Based on Plezy by edde746 · GPL-3.0';

Stream<LicenseEntry> plebeianLicenses() async* {
  final gpl = await rootBundle.loadString('LICENSE');
  yield LicenseEntryWithLineBreaks(
    const ['Plebeian'],
    '$plebeianCredit\n\n'
    'https://github.com/edde746/plezy\n\n'
    'https://github.com/seanocali/Plebeian\n\n'
    '$gpl',
  );
}
