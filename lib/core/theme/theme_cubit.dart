import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit({this._preferences, ThemeMode initialMode = ThemeMode.light})
    : super(initialMode);

  static const preferenceKey = 'appearance.theme_mode';
  SharedPreferencesAsync? _preferences;
  Future<bool> _lastWrite = Future.value(true);

  static Future<ThemeCubit> restore({
    SharedPreferencesAsync? preferences,
    Duration timeout = const Duration(seconds: 1),
  }) async {
    var mode = ThemeMode.light;
    try {
      preferences ??= SharedPreferencesAsync();
      final saved = await preferences.getString(preferenceKey).timeout(timeout);
      mode = switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    } catch (_) {
      // Thiết lập thiết bị lỗi không ngăn mở ứng dụng bằng chủ đề sáng.
    }
    return ThemeCubit(preferences: preferences, initialMode: mode);
  }

  Future<bool> selectMode(ThemeMode mode) {
    if (isClosed) return Future.value(false);
    emit(mode);
    // Ghi lần lượt để yêu cầu cũ không hoàn tất sau và đè lựa chọn mới.
    return _lastWrite = _lastWrite.then((_) async {
      try {
        _preferences ??= SharedPreferencesAsync();
        await _preferences!.setString(preferenceKey, mode.name);
        return true;
      } catch (_) {
        // Giữ lựa chọn trong phiên và trả lỗi cho nơi hiển thị thông báo.
        return false;
      }
    });
  }
}
