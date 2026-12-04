import 'dart:async';

abstract final class OfflineSyncEvents {
  static final completions = StreamController<String?>.broadcast();
}
