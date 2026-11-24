import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

List<({String source, String target})> _sourceImports() {
  final imports = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  final edges = <({String source, String target})>[];
  for (final source in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (!source.path.endsWith('.dart')) continue;
    for (final match in imports.allMatches(source.readAsStringSync())) {
      final uri = match.group(1)!;
      final String target;
      if (uri.startsWith('package:taks_management_kanban/')) {
        target = p.join('lib', uri.split('/').skip(1).join('/'));
      } else if (!uri.contains(':')) {
        target = p.join(source.parent.path, uri);
      } else {
        continue;
      }
      edges.add((
        source: p.normalize(p.absolute(source.path)),
        target: p.normalize(p.absolute(target)),
      ));
    }
  }
  return edges;
}

List<String>? _findCycle(Map<String, List<String>> graph) {
  final visited = <String>{};
  final active = <String>[];

  List<String>? visit(String node) {
    final index = active.indexOf(node);
    if (index >= 0) return [...active.sublist(index), node];
    if (!visited.add(node)) return null;
    active.add(node);
    for (final target in graph[node] ?? <String>[]) {
      final cycle = visit(target);
      if (cycle != null) return cycle;
    }
    active.removeLast();
    return null;
  }

  for (final node in graph.keys) {
    final cycle = visit(node);
    if (cycle != null) return cycle;
  }
  return null;
}

void main() {
  test('RA11: Bộ dò vòng phân biệt đồ thị có vòng và không có vòng', () {
    expect(
      _findCycle({
        'a': ['b'],
        'b': ['a'],
      }),
      ['a', 'b', 'a'],
    );
    expect(
      _findCycle({
        'a': ['b'],
        'b': <String>[],
      }),
      isNull,
    );
  });

  test('RA11: Toàn bộ domain không phụ thuộc dữ liệu, giao diện hoặc SDK', () {
    final forbidden = _sourceImports().where((edge) {
      final source = p.split(edge.source);
      final target = p.split(edge.target);
      return source.contains('domain') &&
          (target.contains('data') ||
              target.contains('presentation') ||
              target.contains('bloc') ||
              target.contains('app'));
    });
    expect(forbidden, isEmpty);

    final sdkImports = <String>[];
    final imports = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final sdks = RegExp(
      r'^package:(?:flutter|supabase_flutter|firebase_[^/]+|sqflite[^/]*|connectivity_plus|path_provider|http)/',
    );
    for (final file in Directory(
      'lib/features',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') ||
          !p.split(file.path).contains('domain')) {
        continue;
      }
      for (final match in imports.allMatches(file.readAsStringSync())) {
        if (sdks.hasMatch(match[1]!)) {
          sdkImports.add('${file.path}: ${match[1]}');
        }
      }
    }
    expect(sdkImports, isEmpty);
  });

  test('RA11: Core không phụ thuộc ngược vào tính năng', () {
    final core = p.absolute('lib/core');
    final features = p.absolute('lib/features');
    expect(
      _sourceImports().where(
        (edge) =>
            p.isWithin(core, edge.source) && p.isWithin(features, edge.target),
      ),
      isEmpty,
    );
  });

  test('RA11: Đồ thị import và export của lib không có vòng', () {
    final graph = <String, List<String>>{};
    for (final edge in _sourceImports()) {
      graph.putIfAbsent(edge.source, () => []).add(edge.target);
    }
    expect(_findCycle(graph), isNull);
  });

  test('RA11: Không đưa lại tệp mã chạy viết tay vượt 600 dòng', () {
    final oversized = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') ||
          file.path.endsWith('.g.dart') ||
          file.path.endsWith('.freezed.dart')) {
        continue;
      }
      final count = file.readAsLinesSync().length;
      if (count > 600) oversized.add('${file.path}: $count');
    }
    expect(
      oversized,
      isEmpty,
      reason: '600 dòng là ngưỡng phải rà/tách; không phải bằng chứng mã sạch.',
    );
  });

  test('RA-04B: AuthGate không nhập SDK hoặc dịch vụ phiên toàn cục', () {
    final source = File('lib/app/auth_gate.dart').readAsStringSync();
    final imports = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final forbidden = imports
        .allMatches(source)
        .map((match) => match.group(1)!)
        .where(
          (uri) =>
              uri.contains('supabase_flutter') ||
              uri.endsWith('supabase_service.dart'),
        );
    expect(
      forbidden,
      isEmpty,
      reason: 'AuthGate nghe hợp đồng domain; SDK thuộc adapter dữ liệu.',
    );
  });

  test('RA-04A: Domain Auth độc lập với SDK, data và giao diện', () {
    final domain = p.absolute('lib/features/auth/domain');
    final invalidLocal = _sourceImports().where(
      (edge) =>
          p.isWithin(domain, edge.source) && !p.isWithin(domain, edge.target),
    );
    expect(invalidLocal, isEmpty);

    final imports = RegExp(
      r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final invalidPackages = <String>[];
    for (final file in Directory(
      domain,
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final match in imports.allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        if (uri.contains(':') &&
            !uri.startsWith('dart:') &&
            !uri.startsWith(
              'package:taks_management_kanban/features/auth/domain/',
            )) {
          invalidPackages.add('${file.path}: $uri');
        }
      }
    }
    expect(invalidPackages, isEmpty);
  });

  test('RA-04A: BLoC và giao diện Auth không nhập lớp dữ liệu', () {
    final auth = p.absolute('lib/features/auth');
    final presentation = p.join(auth, 'presentation');
    final data = p.join(auth, 'data');
    final forbidden = _sourceImports().where(
      (edge) =>
          p.isWithin(presentation, edge.source) &&
          p.isWithin(data, edge.target),
    );
    expect(
      forbidden,
      isEmpty,
      reason: 'Auth dùng hợp đồng và hồ sơ domain; DTO/adapter thuộc data.',
    );
  });

  test('RA-02B: Splash không phụ thuộc app hoặc Auth', () {
    final splash = p.absolute('lib/features/splash');
    final app = p.absolute('lib/app');
    final auth = p.absolute('lib/features/auth');
    final forbidden = _sourceImports().where(
      (edge) =>
          p.isWithin(splash, edge.source) &&
          (p.isWithin(app, edge.target) || p.isWithin(auth, edge.target)),
    );
    expect(
      forbidden,
      isEmpty,
      reason: 'Splash nhận callback và màn hình đích thay vì tự đọc phiên hoặc chọn AuthGate.',
    );
  });

  test('RA-02B: Entrypoint chỉ phụ thuộc phần lắp ứng dụng', () {
    final entrypoint = p.normalize(p.absolute('lib/main.dart'));
    final app = p.absolute('lib/app');
    final forbidden = _sourceImports().where(
      (edge) => edge.source == entrypoint && !p.isWithin(app, edge.target),
    );
    expect(
      forbidden,
      isEmpty,
      reason: 'Khởi tạo SDK và Repository thuộc bootstrap, không đặt tại entrypoint.',
    );
  });

  test('RA-02A: Mã ứng dụng không phụ thuộc ngược vào entrypoint', () {
    final entrypoint = p.normalize(p.absolute('lib/main.dart'));
    final consumers = _sourceImports()
        .where((edge) => edge.target == entrypoint)
        .map((edge) => edge.source);
    expect(
      consumers,
      isEmpty,
      reason: 'Entrypoint chỉ khởi động ứng dụng; feature không nhập main.dart để lấy widget hoặc key.',
    );
  });
}
