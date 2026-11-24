class CardAssignee {
  final String id;
  final String name;
  final String avatar;

  const CardAssignee({required this.id, this.name = '', this.avatar = ''});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardAssignee &&
          other.id == id &&
          other.name == name &&
          other.avatar == avatar;

  @override
  int get hashCode => Object.hash(id, name, avatar);
}
