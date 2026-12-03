/// Profil ringkas pengguna Go Finance untuk pencarian & daftar teman.
class AppUserProfile {
  final String id;
  final String name;
  final String email;
  final int unreadCount;

  const AppUserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.unreadCount = 0,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'GF';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  AppUserProfile copyWith({int? unreadCount}) => AppUserProfile(
        id: id,
        name: name,
        email: email,
        unreadCount: unreadCount ?? this.unreadCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'unreadCount': unreadCount,
      };

  factory AppUserProfile.fromJson(Map<String, dynamic> json) => AppUserProfile(
        id: json['id'].toString(),
        name: (json['name'] ?? json['full_name'] ?? 'Pengguna').toString(),
        email: (json['email'] ?? '').toString(),
        unreadCount: (json['unread_count'] ?? json['unreadCount'] ?? 0) as int,
      );
}

enum FriendRequestStatus { pending, accepted, declined }

/// Model permintaan pertemanan (masuk atau keluar).
class FriendRequestModel {
  final String id;
  final AppUserProfile fromUser;
  final AppUserProfile toUser;
  final bool isIncoming;
  final FriendRequestStatus status;
  final DateTime createdAt;

  const FriendRequestModel({
    required this.id,
    required this.fromUser,
    required this.toUser,
    required this.isIncoming,
    required this.status,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fromUser': fromUser.toJson(),
        'toUser': toUser.toJson(),
        'isIncoming': isIncoming,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory FriendRequestModel.fromJson(Map<String, dynamic> json) =>
      FriendRequestModel(
        id: json['id'].toString(),
        fromUser:
            AppUserProfile.fromJson(Map<String, dynamic>.from(json['fromUser'])),
        toUser:
            AppUserProfile.fromJson(Map<String, dynamic>.from(json['toUser'])),
        isIncoming: json['isIncoming'] == true,
        status: FriendRequestStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => FriendRequestStatus.pending,
        ),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now(),
      );
}

enum ChatMessageType { text, savingInvite, loanNotice }

/// Model pesan chat persisten antara dua teman.
class ChatMessageModel {
  final String id;
  final String senderId;
  final String receiverId;
  final String message;
  final ChatMessageType type;
  final DateTime createdAt;
  final bool isRead;
  final bool isMine;

  const ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.message,
    this.type = ChatMessageType.text,
    required this.createdAt,
    this.isRead = false,
    required this.isMine,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'receiverId': receiverId,
        'message': message,
        'type': type.name,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
        'isMine': isMine,
      };

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) =>
      ChatMessageModel(
        id: json['id'].toString(),
        senderId: json['senderId'].toString(),
        receiverId: json['receiverId'].toString(),
        message: json['message'].toString(),
        type: ChatMessageType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => ChatMessageType.text,
        ),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        isRead: json['isRead'] == true,
        isMine: json['isMine'] == true,
      );
}

/// Kontribusi anggota dalam Tabungan Bersama.
class SharedSavingMember {
  final String userId;
  final String name;
  final double contributedAmount;

  const SharedSavingMember({
    required this.userId,
    required this.name,
    required this.contributedAmount,
  });

  SharedSavingMember copyWith({double? contributedAmount}) =>
      SharedSavingMember(
        userId: userId,
        name: name,
        contributedAmount: contributedAmount ?? this.contributedAmount,
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'name': name,
        'contributedAmount': contributedAmount,
      };

  factory SharedSavingMember.fromJson(Map<String, dynamic> json) =>
      SharedSavingMember(
        userId: json['userId'].toString(),
        name: json['name'].toString(),
        contributedAmount:
            (json['contributedAmount'] as num?)?.toDouble() ?? 0.0,
      );
}

/// Model Tabungan Bersama (Shared Saving Journey) antara dua teman.
class SharedSavingModel {
  final String id;
  final String title;
  final double targetAmount;
  final double currentAmount;
  final DateTime targetDate;
  final List<SharedSavingMember> members;

  const SharedSavingModel({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.currentAmount,
    required this.targetDate,
    required this.members,
  });

  double get progress =>
      targetAmount <= 0 ? 0 : (currentAmount / targetAmount).clamp(0.0, 1.0);

  bool get isCompleted => currentAmount >= targetAmount;

  SharedSavingModel copyWith({
    double? currentAmount,
    List<SharedSavingMember>? members,
  }) =>
      SharedSavingModel(
        id: id,
        title: title,
        targetAmount: targetAmount,
        currentAmount: currentAmount ?? this.currentAmount,
        targetDate: targetDate,
        members: members ?? this.members,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetAmount': targetAmount,
        'currentAmount': currentAmount,
        'targetDate': targetDate.toIso8601String(),
        'members': members.map((m) => m.toJson()).toList(),
      };

  factory SharedSavingModel.fromJson(Map<String, dynamic> json) =>
      SharedSavingModel(
        id: json['id'].toString(),
        title: json['title'].toString(),
        targetAmount: (json['targetAmount'] as num).toDouble(),
        currentAmount: (json['currentAmount'] as num?)?.toDouble() ?? 0.0,
        targetDate: DateTime.tryParse(json['targetDate']?.toString() ?? '') ??
            DateTime.now().add(const Duration(days: 30)),
        members: (json['members'] as List<dynamic>? ?? [])
            .map((m) => SharedSavingMember.fromJson(
                Map<String, dynamic>.from(m as Map)))
            .toList(),
      );
}
