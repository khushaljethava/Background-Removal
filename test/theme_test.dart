import 'package:bg_remover/core/app_info.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('themes use bundled Nunito and correct brightness', () {
    expect(AppTheme.light.colorScheme.brightness, Brightness.light);
    expect(AppTheme.dark.colorScheme.brightness, Brightness.dark);
    expect(AppTheme.light.textTheme.bodyMedium!.fontFamily, 'Nunito');
    expect(AppTheme.dark.textTheme.titleLarge!.fontFamily, 'Nunito');
  });

  test('app name constant',
      () => expect(kAppName, 'Photo Background Cleaner AI'));
}
