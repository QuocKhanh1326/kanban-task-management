import 'package:flutter/widgets.dart';

import '../domain/entities/board.dart';

/// Ứng dụng cung cấp màn hình đích và chịu trách nhiệm lắp phụ thuộc.
typedef BoardDetailBuilder = Widget Function(Board board);
