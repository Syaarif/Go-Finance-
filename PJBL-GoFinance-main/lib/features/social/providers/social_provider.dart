import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/services/aws_auth_service.dart';
import 'package:go_finance/features/bills/services/notification_service.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Menyatukan state pertemanan, chat, dan tabungan bersama.
class SocialProvider extends ChangeNotifier {
  static const _keyFriends = 'gf_friends_v1';
  static const _keyRequests = 'gf_friend_requests_v1';

  List<AppUserProfile> _friends = [];
  List<FriendRequestModel> _requests = [];
  final Map<String, List<ChatMessageModel>> _chats = {};
  final Map<String, int> _previousUnread = {};
  List<SharedSavingModel> _sharedSavings = [];

  bool _isLoading = false;
  String? _error;
  String? _friendsError;
  String? _requestsError;
  String? _searchError;
  String _myUserId = '';
  String _myRdsUserId = '';
  String _myEmail = '';

  List<AppUserProfile> get friends => List.unmodifiable(_friends);
  List<FriendRequestModel> get pendingIncoming =>
      _requests.where((r) => r.isIncoming).toList();
  List<FriendRequestModel> get pendingOutgoing =>
      _requests.where((r) => !r.isIncoming).toList();
  List<SharedSavingModel> get sharedSavings =>
      List.unmodifiable(_sharedSavings);
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get friendsError => _friendsError;
  String? get requestsError => _requestsError;
  String? get searchError => _searchError;

  int get totalUnread =>
      _friends.fold(0, (sum, f) => sum + f.unreadCount);

  List<ChatMessageModel> messagesFor(String friendId) =>
      List.unmodifiable(_chats[friendId] ?? []);

  SocialProvider() {
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await AwsAuthService.instance.getToken();
    if (token != null && token.isNotEmpty) {
      _myUserId = _extractSubFromToken(token);
      _myEmail = _extractEmailFromToken(token);
    }

    // load cached friends
    final cachedFriends = prefs.getString(_keyFriends);
    if (cachedFriends != null) {
      final list = jsonDecode(cachedFriends) as List;
      _friends = list
          .map((e) => AppUserProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      notifyListeners();
    }

    final token2 = await AwsAuthService.instance.getToken();
    if (token2 != null && token2.isNotEmpty) {
      await refresh();
    }
  }

  String _extractSubFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return '';
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final map = jsonDecode(payload) as Map<String, dynamic>;
      return map['sub']?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }

  String _extractEmailFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return '';
      final payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final map = jsonDecode(payload) as Map<String, dynamic>;
      return (map['email'] ?? '').toString().trim().toLowerCase();
    } catch (_) {
      return '';
    }
  }

  String get myUserId => _myUserId;

  Future<void> _ensureIdentity() async {
    if (_myUserId.isEmpty || _myEmail.isEmpty) {
      final token = await AwsAuthService.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _myUserId = _extractSubFromToken(token);
        _myEmail = _extractEmailFromToken(token);
      }
    }
    if (_myRdsUserId.isEmpty) {
      try {
        final profile = await AwsApiService.instance.getMyProfile();
        _myRdsUserId = (profile['user_id'] ?? profile['id'] ?? '').toString();
      } catch (_) {}
    }
  }

  Future<void> refresh() async {
    _isLoading = true;
    _error = null;
    _friendsError = null;
    _requestsError = null;
    notifyListeners();
    try {
      await _ensureIdentity();

      try {
        final rawFriends = await AwsApiService.instance.getFriends();
        _friends = rawFriends
            .map((e) =>
                AppUserProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

        for (final f in _friends) {
          final prev = _previousUnread[f.id] ?? 0;
          if (f.unreadCount > prev) {
            await NotificationService.instance.showChatNotification(
              senderName: f.name,
              message: 'Ada ${f.unreadCount} pesan baru belum dibaca.',
              friendId: f.id,
            );
          }
          _previousUnread[f.id] = f.unreadCount;
        }
      } catch (e) {
        _friendsError = e.toString().replaceFirst('Exception: ', '');
        _error = _friendsError;
        debugPrint('[SocialProvider] getFriends error: $e');
      }

      try {
        final rawReqs = await AwsApiService.instance.getFriendRequests();
        final requests = <FriendRequestModel>[];
        for (final e in rawReqs) {
          final m = Map<String, dynamic>.from(e as Map);
          final senderId =
              (m['sender_user_id'] ?? m['user_id'] ?? '').toString();
          final senderEmail =
              (m['sender_email'] ?? m['email'] ?? '').toString().trim().toLowerCase();
          final receiverId =
              (m['receiver_user_id'] ?? _myUserId).toString();
          final isMineAsSender =
              (senderId.isNotEmpty &&
                  (senderId == _myUserId || senderId == _myRdsUserId)) ||
              (_myEmail.isNotEmpty && senderEmail == _myEmail);
          final isIncoming = !isMineAsSender;
          requests.add(FriendRequestModel(
            id: (m['id'] ?? m['request_id'] ?? '').toString(),
            fromUser: AppUserProfile(
              id: senderId,
              name: (m['sender_name'] ?? m['full_name'] ?? 'Pengguna')
                  .toString(),
              email: (m['sender_email'] ?? m['email'] ?? '').toString(),
            ),
            toUser: AppUserProfile(
              id: receiverId,
              name: (m['receiver_name'] ?? 'Pengguna').toString(),
              email: (m['receiver_email'] ?? '').toString(),
            ),
            isIncoming: isIncoming,
            status: FriendRequestStatus.pending,
            createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                DateTime.now(),
          ));
        }
        _requests = requests;
      } catch (e) {
        _requestsError = e.toString().replaceFirst('Exception: ', '');
        _error ??= _requestsError;
        debugPrint('[SocialProvider] getFriendRequests error: $e');
      }

      try {
        final rawSavings = await AwsApiService.instance.getSharedSavings();
        final prefs = await SharedPreferences.getInstance();
        final revertedRaw = prefs.getString('gf_ss_reverted_v1');
        final Map<String, double> revertedMap = {};
        if (revertedRaw != null) {
          final decoded = jsonDecode(revertedRaw) as Map;
          decoded.forEach((k, v) {
            final amt = double.tryParse(v.toString()) ?? 0.0;
            if (amt > 0) revertedMap[k.toString()] = amt;
          });
        }
        _sharedSavings = rawSavings.map((e) {
          final model =
              SharedSavingModel.fromJson(Map<String, dynamic>.from(e as Map));
          final revertAmt = revertedMap[model.id] ?? 0.0;
          if (revertAmt <= 0) return model;
          return _applySavingReduction(model, revertAmt);
        }).toList();
      } catch (_) {
        // Endpoint /shared-savings opsional jika belum di-deploy di Lambda
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _keyFriends, jsonEncode(_friends.map((f) => f.toJson()).toList()));
    } catch (e) {
      _error = e.toString();
      debugPrint('[SocialProvider] refresh error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<AppUserProfile>> searchUsers(String q) async {
    if (q.trim().isEmpty) {
      _searchError = null;
      return [];
    }
    _searchError = null;
    try {
      final raw = await AwsApiService.instance.searchUsers(q);
      return raw
          .map((e) =>
              AppUserProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((u) =>
              u.id != _myUserId &&
              u.id != _myRdsUserId &&
              (_myEmail.isEmpty || u.email.trim().toLowerCase() != _myEmail))
          .toList();
    } catch (e) {
      _searchError = e.toString();
      debugPrint('[SocialProvider] searchUsers error: $e');
      notifyListeners();
      return [];
    }
  }

  Future<void> sendFriendRequest(String targetUserId, {String? email}) async {
    await AwsApiService.instance.sendFriendRequest(targetUserId, email: email);
    await refresh();
  }

  Future<void> respondRequest({
    required String requestId,
    required bool accept,
  }) async {
    await AwsApiService.instance.respondFriendRequest(
      requestId: requestId,
      accept: accept,
    );
    await refresh();
  }

  /// Menghapus pertemanan (unfriend) tanpa menghapus riwayat pinjaman/tabungan bersama.
  Future<bool> unfriend(String friendId) async {
    _error = null;
    try {
      await AwsApiService.instance.removeFriend(friendId);
      _friends.removeWhere((f) => f.id == friendId);
      _previousUnread.remove(friendId);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyFriends,
        jsonEncode(_friends.map((f) => f.toJson()).toList()),
      );
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      debugPrint('[SocialProvider] unfriend error: $e');
      notifyListeners();
      return false;
    }
  }

  /// Memuat pesan chat dari API (mendukung incremental `after_id`),
  /// menandai pesan sebagai sudah dibaca, dan mengembalikan `true` jika ada pesan baru.
  Future<bool> loadChat(String friendId, {bool incremental = true}) async {
    try {
      await _ensureIdentity();
      final existing = _chats[friendId] ?? const <ChatMessageModel>[];
      int? lastServerId;
      if (incremental && existing.isNotEmpty) {
        for (final msg in existing.reversed) {
          final parsedId = int.tryParse(msg.id);
          if (parsedId != null && parsedId > 0) {
            lastServerId = parsedId;
            break;
          }
        }
      }

      final raw = await AwsApiService.instance.getChatMessages(
        friendId,
        afterId: lastServerId,
      );

      final incoming = raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final senderId = (m['sender_user_id'] ?? '').toString();
        final type = switch (m['message_type']?.toString()) {
          'saving_invite' => ChatMessageType.savingInvite,
          'loan_notice' => ChatMessageType.loanNotice,
          _ => ChatMessageType.text,
        };
        final isMine = (senderId == _myUserId && _myUserId.isNotEmpty) ||
            (senderId == _myRdsUserId && _myRdsUserId.isNotEmpty);
        return ChatMessageModel(
          id: m['id'].toString(),
          senderId: senderId,
          receiverId: (m['receiver_user_id'] ?? '').toString(),
          message: (m['message'] ?? '').toString(),
          type: type,
          createdAt:
              DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                  DateTime.now(),
          isRead: m['is_read'] == 1 || m['is_read'] == true,
          isMine: isMine,
        );
      }).toList();

      bool hasNewMessages = false;
      if (lastServerId != null) {
        if (incoming.isNotEmpty) {
          final merged = List<ChatMessageModel>.from(existing)
            ..removeWhere((m) =>
                m.id.startsWith('local_') &&
                incoming.any((n) => n.isMine && n.message == m.message));
          final existingIds = merged.map((m) => m.id).toSet();
          for (final msg in incoming) {
            if (!existingIds.contains(msg.id)) {
              merged.add(msg);
              hasNewMessages = true;
            }
          }
          _chats[friendId] = merged;
        }
      } else {
        hasNewMessages = incoming.length != existing.length ||
            (incoming.isNotEmpty &&
                (existing.isEmpty || incoming.last.id != existing.last.id));
        _chats[friendId] = incoming;
      }

      // Update unread count
      final idx = _friends.indexWhere((f) => f.id == friendId);
      final hadUnread = idx != -1 && _friends[idx].unreadCount > 0;
      if (hadUnread) {
        _friends[idx] = _friends[idx].copyWith(unreadCount: 0);
      }

      if (hasNewMessages || hadUnread || lastServerId == null) {
        notifyListeners();
      }
      return hasNewMessages;
    } catch (e) {
      debugPrint('[SocialProvider] loadChat error: $e');
      return false;
    }
  }

  Future<void> sendMessage({
    required String friendId,
    required String message,
    ChatMessageType type = ChatMessageType.text,
  }) async {
    await _ensureIdentity();
    final typeStr = switch (type) {
      ChatMessageType.savingInvite => 'saving_invite',
      ChatMessageType.loanNotice => 'loan_notice',
      _ => 'text',
    };
    final res = await AwsApiService.instance.sendChatMessage(
      friendId: friendId,
      message: message,
      messageType: typeStr,
    );

    final dataMap = res['data'] is Map
        ? Map<String, dynamic>.from(res['data'] as Map)
        : res;
    final serverId = dataMap['id']?.toString();
    final createdAt =
        DateTime.tryParse(dataMap['created_at']?.toString() ?? '') ??
            DateTime.now();

    final local = ChatMessageModel(
      id: (serverId != null && serverId.isNotEmpty)
          ? serverId
          : 'local_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _myRdsUserId.isNotEmpty ? _myRdsUserId : _myUserId,
      receiverId: friendId,
      message: message,
      type: type,
      createdAt: createdAt,
      isMine: true,
    );
    _chats[friendId] = [...(_chats[friendId] ?? []), local];
    notifyListeners();
  }

  Future<void> createSharedSaving({
    required String title,
    required double targetAmount,
    required DateTime targetDate,
    required String friendUserId,
  }) async {
    await AwsApiService.instance.createSharedSaving(
      title: title,
      targetAmount: targetAmount,
      targetDate: targetDate.toIso8601String().split('T').first,
      friendUserId: friendUserId,
    );
    await refresh();
  }

  Future<void> contributeToSharedSaving({
    required String savingId,
    required double amount,
    String? note,
    TransactionProvider? txProvider,
  }) async {
    await AwsApiService.instance.contributeSharedSaving(
      savingId: savingId,
      amount: amount,
      note: note,
    );
    if (txProvider != null && amount > 0) {
      final saving = _sharedSavings.cast<SharedSavingModel?>().firstWhere(
            (s) => s?.id == savingId,
            orElse: () => null,
          );
      txProvider.addTransaction(
        TransactionModel(
          id: 'ss_${savingId}_${DateTime.now().millisecondsSinceEpoch}',
          title: saving?.title ?? 'Tabungan Bersama',
          subtitle: 'Setoran Tabungan Bersama',
          amount: amount,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.lainnya,
          date: DateTime.now(),
          note: note ?? 'Setoran Tabungan Bersama',
        ),
      );
    }
    await refresh();
  }

  SharedSavingModel _applySavingReduction(
    SharedSavingModel saving,
    double amount,
  ) {
    final nextCurrent =
        (saving.currentAmount - amount).clamp(0.0, double.infinity).toDouble();
    final updatedMembers = <SharedSavingMember>[];
    bool reducedMember = false;
    for (final m in saving.members) {
      final isMe = !reducedMember &&
          (m.userId == _myUserId || saving.members.length == 1);
      if (isMe) {
        reducedMember = true;
        updatedMembers.add(
          m.copyWith(
            contributedAmount: (m.contributedAmount - amount)
                .clamp(0.0, double.infinity)
                .toDouble(),
          ),
        );
      } else {
        updatedMembers.add(m);
      }
    }
    if (!reducedMember && updatedMembers.isNotEmpty) {
      final first = updatedMembers.first;
      updatedMembers[0] = first.copyWith(
        contributedAmount: (first.contributedAmount - amount)
            .clamp(0.0, double.infinity)
            .toDouble(),
      );
    }
    return saving.copyWith(
      currentAmount: nextCurrent,
      members: updatedMembers,
    );
  }

  /// Jika user menghapus transaksi "Setoran Tabungan Bersama",
  /// kurangi nominal tabungan bersama sesuai setoran yang dihapus.
  Future<void> revertContributionFromTransaction(TransactionModel tx) async {
    final isSharedSavingTx = tx.id.startsWith('ss_') ||
        tx.subtitle == 'Setoran Tabungan Bersama';
    if (!isSharedSavingTx || tx.amount <= 0) return;

    final match = RegExp(r'^ss_(.+)_\d+$').firstMatch(tx.id);
    String? savingId = match?.group(1);

    int idx = savingId != null
        ? _sharedSavings.indexWhere((s) => s.id == savingId)
        : -1;
    if (idx == -1) {
      idx = _sharedSavings.indexWhere((s) => s.title == tx.title);
      if (idx != -1) {
        savingId = _sharedSavings[idx].id;
      }
    }

    if (idx != -1) {
      _sharedSavings[idx] =
          _applySavingReduction(_sharedSavings[idx], tx.amount);
      notifyListeners();
    }

    if (savingId != null && savingId.isNotEmpty) {
      final synced = await AwsApiService.instance.withdrawSharedSaving(
        savingId: savingId,
        amount: tx.amount,
        note: 'Pembatalan setoran (${tx.title})',
      );
      if (!synced) {
        final prefs = await SharedPreferences.getInstance();
        final revertedRaw = prefs.getString('gf_ss_reverted_v1');
        final Map<String, double> revertedMap = {};
        if (revertedRaw != null) {
          final decoded = jsonDecode(revertedRaw) as Map;
          decoded.forEach((k, v) {
            final amt = double.tryParse(v.toString()) ?? 0.0;
            if (amt > 0) revertedMap[k.toString()] = amt;
          });
        }
        revertedMap[savingId] = (revertedMap[savingId] ?? 0.0) + tx.amount;
        await prefs.setString('gf_ss_reverted_v1', jsonEncode(revertedMap));
      }
    }
  }

  @visibleForTesting
  void setSharedSavingsForTest(List<SharedSavingModel> items) {
    _sharedSavings = List<SharedSavingModel>.from(items);
    notifyListeners();
  }

  Future<void> clearLocalSession() async {
    _friends = [];
    _requests = [];
    _chats.clear();
    _sharedSavings = [];
    _myUserId = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyFriends);
    await prefs.remove(_keyRequests);
    notifyListeners();
  }
}
