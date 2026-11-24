import '../../domain/entities/user_profile.dart';

// Mô hình hồ sơ người dùng ánh xạ bảng public.profiles
class UserProfileModel {
  final String id;
  final String email;
  final String? fullName;
  final String? avatarUrl;
  final String? bio;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const UserProfileModel({
    required this.id,
    required this.email,
    this.fullName,
    this.avatarUrl,
    this.bio,
    this.createdAt,
    this.updatedAt,
  });

  UserProfile toEntity() => UserProfile(
    id: id,
    email: email,
    fullName: fullName,
    avatarUrl: avatarUrl,
    bio: bio,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  // Chuyển đổi từ Map JSON của Supabase PostgREST
  factory UserProfileModel.fromMap(Map<String, dynamic> map) {
    final rawAvatar = map['avatar_url'] as String?;
    return UserProfileModel(
      id: map['id'] as String,
      email: map['email'] as String? ?? '',
      fullName: map['full_name'] as String?,
      avatarUrl: (rawAvatar != null && rawAvatar.trim().isNotEmpty)
          ? rawAvatar.trim()
          : null,
      bio: map['bio'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }

  // Chuyển đổi sang Map JSON để cập nhật CSDL
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'email': email,
      if (fullName != null) 'full_name': fullName,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      if (bio != null) 'bio': bio,
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_profiles)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'avatar_url': avatarUrl,
      'bio': bio,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_profiles)
  factory UserProfileModel.fromLocalMap(Map<String, dynamic> map) {
    final rawAvatar = map['avatar_url'] as String?;
    return UserProfileModel(
      id: map['id'] as String,
      email: map['email'] as String? ?? '',
      fullName: map['full_name'] as String?,
      avatarUrl: (rawAvatar != null && rawAvatar.trim().isNotEmpty)
          ? rawAvatar.trim()
          : null,
      bio: map['bio'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }

  // Tạo bản sao với các thuộc tính được thay thế
  UserProfileModel copyWith({
    String? id,
    String? email,
    String? fullName,
    String? avatarUrl,
    String? bio,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfileModel(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserProfileModel &&
        other.id == id &&
        other.email == email &&
        other.fullName == fullName &&
        other.avatarUrl == avatarUrl &&
        other.bio == bio &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        email.hashCode ^
        fullName.hashCode ^
        avatarUrl.hashCode ^
        bio.hashCode ^
        updatedAt.hashCode;
  }
}
