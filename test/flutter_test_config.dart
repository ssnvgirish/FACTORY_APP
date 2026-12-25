import 'dart:async';

import 'package:factory_app/core/theme/app_theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Global test configuration for the factory app test suite.
/// No Firebase initialization needed: tests use mocks/fakes.
///
/// Loads the bundled fonts before any test runs. Otherwise the first widget
/// test in a file can end while a font is still loading, which Flutter reports
/// as "An animation is still running".
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  AppTheme.lightTheme;
  for (final weight in [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
  ]) {
    GoogleFonts.sourceSans3(fontWeight: weight);
    GoogleFonts.sourceCodePro(fontWeight: weight);
  }
  await GoogleFonts.pendingFonts();
  await testMain();
}
