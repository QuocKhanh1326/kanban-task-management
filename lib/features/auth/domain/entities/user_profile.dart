/// Hồ sơ nghiệp vụ; không chứa dữ liệu phiên hoặc cách lưu trữ.
class UserProfile {
  final String id;
  final String email;
  final String? fullName;
  final String? avatarUrl;
  final String? bio;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const UserProfile({
    required this.id,
    required this.email,
    this.fullName,
    this.avatarUrl,
    this.bio,
    this.createdAt,
    this.updatedAt,
  });

  // Giữ tiêu chí so sánh hồ sơ hiện có khi chuyển trạng thái Auth sang domain.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserProfile &&
          other.id == id &&
          other.email == email &&
          other.fullName == fullName &&
          other.avatarUrl == avatarUrl &&
          other.bio == bio &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      id.hashCode ^
      email.hashCode ^
      fullName.hashCode ^
      avatarUrl.hashCode ^
      bio.hashCode ^
      updatedAt.hashCode;
}
