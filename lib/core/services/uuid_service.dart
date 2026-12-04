import 'package:uuid/uuid.dart';

class UuidService {
  UuidService._();

  static const Uuid _uuid = Uuid();

  static String generate() => _uuid.v4();

  static bool isValid(String uuid) => Uuid.isValidUUID(fromString: uuid);
}
