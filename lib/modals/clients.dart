class Client {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String address;
  final int totalRentals;
  final int activeRentals;
  final DateTime joinDate;
  final String userId;

  Client({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.address,
    required this.totalRentals,
    required this.activeRentals,
    required this.joinDate,
    required this.userId,
  });

  // Add this copyWith method
  Client copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? address,
    int? totalRentals,
    int? activeRentals,
    DateTime? joinDate,
    String? userId,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      totalRentals: totalRentals ?? this.totalRentals,
      activeRentals: activeRentals ?? this.activeRentals,
      joinDate: joinDate ?? this.joinDate,
      userId: userId ?? this.userId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'address': address,
      'totalRentals': totalRentals,
      'activeRentals': activeRentals,
      'joinDate': joinDate.toIso8601String(),
      'userId': userId,
    };
  }

  factory Client.fromMap(Map<String, dynamic> map) {
    try {
      return Client(
        id: map['id'] as String,
        name: map['name'] as String,
        email: map['email'] as String,
        phone: map['phone'] as String,
        address: map['address'] as String,
        totalRentals: (map['totalRentals'] as num).toInt(),
        activeRentals: (map['activeRentals'] as num).toInt(),
        joinDate: DateTime.parse(map['joinDate'] as String),
        userId: map['userId'] as String,
      );
    } catch (e) {
      throw FormatException('Failed to parse Client: $e');
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Client &&
        other.id == id &&
        other.name == name &&
        other.email == email &&
        other.phone == phone &&
        other.address == address &&
        other.totalRentals == totalRentals &&
        other.activeRentals == activeRentals &&
        other.joinDate == joinDate &&
        other.userId == userId;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        name.hashCode ^
        email.hashCode ^
        phone.hashCode ^
        address.hashCode ^
        totalRentals.hashCode ^
        activeRentals.hashCode ^
        joinDate.hashCode ^
        userId.hashCode;
  }

  @override
  String toString() {
    return 'Client(id: $id, name: $name, email: $email, phone: $phone, '
        'address: $address, totalRentals: $totalRentals, '
        'activeRentals: $activeRentals, joinDate: $joinDate, userId: $userId)';
  }
}
