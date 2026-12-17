enum UserRole { producer, expert }

class AppUser {
  final String uid;
  final String fullName;
  final String email;
  final UserRole role;
  final String? photoUrl;

  AppUser({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.role,
    this.photoUrl,
  });

  Map<String, dynamic> toMap() {
    return {
      'fullName': fullName,
      'email': email,
      'role': role.name,
      'photoUrl': photoUrl,
    };
  }

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    return AppUser(
      uid: uid,
      fullName: map['fullName'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: map['role'] == 'expert' ? UserRole.expert : UserRole.producer,
      photoUrl: map['photoUrl'] as String?,
    );
  }
}
