import 'package:connectivity_plus/connectivity_plus.dart';

/// Dịch vụ tiện ích giám sát và cung cấp trạng thái kết nối mạng cho ứng dụng KBoard
class NetworkInfoService {
  final Connectivity _connectivity;

  NetworkInfoService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  /// Kiểm tra trạng thái kết nối mạng hiện tại
  /// Trả về true nếu thiết bị có kết nối mạng (wifi, mobile, ethernet, vpn, other) và false nếu ngắt kết nối (none) hoặc danh sách rỗng
  Future<bool> get isConnected async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  /// Luồng phát biến động trạng thái kết nối mạng theo thời gian thực
  Stream<bool> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged.map(_hasConnection);
  }

  /// Thuật toán phân tích danh sách trạng thái kết nối từ gói connectivity_plus 6.x
  bool _hasConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any(
      (result) =>
          result == ConnectivityResult.wifi ||
          result == ConnectivityResult.mobile ||
          result == ConnectivityResult.ethernet ||
          result == ConnectivityResult.vpn ||
          result == ConnectivityResult.other,
    );
  }
}
