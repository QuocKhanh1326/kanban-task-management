import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';

class MockConnectivity extends Mock implements Connectivity {}

void main() {
  late MockConnectivity mockConnectivity;
  late NetworkInfoService networkInfoService;

  setUp(() {
    mockConnectivity = MockConnectivity();
    networkInfoService = NetworkInfoService(connectivity: mockConnectivity);
  });

  group('Kiểm thử Dịch Vụ Mạng NetworkInfoService (TC_NET_001 -> TC_NET_009)', () {
    test('TC_NET_001: isConnected trả về true khi kết nối WiFi (ConnectivityResult.wifi)', () async {
      // 1. Arrange: Giả lập trả về danh sách có WiFi
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.wifi]);

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là true
      expect(result, isTrue);
      verify(() => mockConnectivity.checkConnectivity()).called(1);
    });

    test('TC_NET_002: isConnected trả về true khi kết nối mạng di động (ConnectivityResult.mobile)', () async {
      // 1. Arrange: Giả lập trả về danh sách có Mobile
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.mobile]);

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là true
      expect(result, isTrue);
      verify(() => mockConnectivity.checkConnectivity()).called(1);
    });

    test('TC_NET_003: isConnected trả về true khi kết nối mạng dây (ConnectivityResult.ethernet)', () async {
      // 1. Arrange: Giả lập trả về danh sách có Ethernet
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.ethernet]);

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là true
      expect(result, isTrue);
      verify(() => mockConnectivity.checkConnectivity()).called(1);
    });

    test('TC_NET_004: isConnected trả về false khi mất kết nối hoàn toàn (ConnectivityResult.none)', () async {
      // 1. Arrange: Giả lập trả về danh sách mất kết nối
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.none]);

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là false
      expect(result, isFalse);
      verify(() => mockConnectivity.checkConnectivity()).called(1);
    });

    test('TC_NET_005: isConnected trả về false khi danh sách kết quả trả về bị rỗng', () async {
      // 1. Arrange: Giả lập trả về danh sách rỗng
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => <ConnectivityResult>[]);

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là false
      expect(result, isFalse);
      verify(() => mockConnectivity.checkConnectivity()).called(1);
    });

    test('TC_NET_006: onConnectivityChanged phát đúng luồng boolean theo biến động mạng', () async {
      // 1. Arrange: Tạo StreamController giả lập chuỗi sự kiện mạng
      final controller = StreamController<List<ConnectivityResult>>();
      when(() => mockConnectivity.onConnectivityChanged)
          .thenAnswer((_) => controller.stream);

      // 2. Act & Assert: Lắng nghe stream và đối chiếu kết quả phát ra
      final expectedStates = [true, false, true];
      final actualStates = <bool>[];

      final subscription = networkInfoService.onConnectivityChanged.listen((
        isConnected,
      ) {
        actualStates.add(isConnected);
      });

      controller.add([ConnectivityResult.wifi]);
      controller.add([ConnectivityResult.none]);
      controller.add([ConnectivityResult.mobile]);

      await Future<void>.delayed(Duration.zero);

      expect(actualStates, equals(expectedStates));

      await subscription.cancel();
      await controller.close();
    });

    test('TC_NET_007: isConnected trả về true khi kết nối VPN hoặc mạng khác (ConnectivityResult.vpn / other)', () async {
      // 1. Arrange: Giả lập VPN
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.vpn]);

      // 2. Act & Assert
      expect(await networkInfoService.isConnected, isTrue);

      // Arrange: Giả lập other
      when(() => mockConnectivity.checkConnectivity())
          .thenAnswer((_) async => [ConnectivityResult.other]);

      // Act & Assert
      expect(await networkInfoService.isConnected, isTrue);
    });

    test('TC_NET_008: isConnected trả về true khi danh sách kết quả kết hợp chứa cả none và wifi', () async {
      // 1. Arrange: Giả lập thiết bị đang chuyển giao mạng chứa cả none và wifi
      when(() => mockConnectivity.checkConnectivity()).thenAnswer(
        (_) async => [ConnectivityResult.none, ConnectivityResult.wifi],
      );

      // 2. Act: Kiểm tra trạng thái mạng
      final result = await networkInfoService.isConnected;

      // 3. Assert: Phải là true vì có ít nhất một kết nối hợp lệ
      expect(result, isTrue);
    });

    test('TC_NET_009: Khởi tạo mặc định NetworkInfoService khi không truyền tham số connectivity', () {
      // 1. Act: Khởi tạo đối tượng với hàm khởi tạo mặc định
      final defaultService = NetworkInfoService();

      // 2. Assert: Đối tượng được khởi tạo thành công không ném ngoại lệ
      expect(defaultService, isA<NetworkInfoService>());
    });
  });
}
