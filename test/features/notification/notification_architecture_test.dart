import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RA09: domain/state và giao diện thông báo không dựng hạ tầng', () {
    final base = Directory('lib/features/notification');
    for (final folder in ['domain', 'presentation/bloc']) {
      for (final file in Directory(
        '${base.path}/$folder',
      ).listSync(recursive: true).whereType<File>()) {
        final source = file.readAsStringSync();
        final imports = RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
            .allMatches(source)
            .map((m) => m[1]!);
        expect(
          imports.where(
            (p) =>
                p.contains('/data/') ||
                p.contains('supabase') ||
                p.contains('firebase'),
          ),
          isEmpty,
          reason: file.path,
        );
      }
    }
    for (final file in Directory(
      '${base.path}/presentation',
    ).listSync(recursive: true).whereType<File>()) {
      final source = file.readAsStringSync();
      expect(source, isNot(contains('Supabase.instance')), reason: file.path);
      expect(source, isNot(contains('RepositoryImpl(')), reason: file.path);
      expect(
        source,
        isNot(contains('RemoteDataSourceImpl(')),
        reason: file.path,
      );
    }
    expect(
      File('lib/core/services/push_notification_service.dart').existsSync(),
      isFalse,
    );
    expect(
      File('lib/core/widgets/in_app_notification_banner.dart').existsSync(),
      isFalse,
    );
  });
}
