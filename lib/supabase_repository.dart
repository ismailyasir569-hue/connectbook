import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ConnectBookAuthRepository {
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  });

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<void> sendPasswordReset(String email);

  User? get currentUser;
}

abstract interface class ConnectBookProfileRepository {
  Future<Map<String, dynamic>?> getCurrentProfile();

  Future<void> updateCurrentProfile(
    Map<String, dynamic> profileUpdates,
  );
}

abstract interface class ConnectBookSocialRepository {
  Future<void> follow(String userId);

  Future<void> unfollow(String userId);

  Future<List<Map<String, dynamic>>> getProfileDirectory();
}

abstract interface class ConnectBookMessagingRepository {
  Future<String> getOrCreateDirectChat(String otherUserId);

  Future<List<Map<String, dynamic>>> getChats();

  Stream<List<Map<String, dynamic>>> watchMessages(String chatId);

  Future<void> sendMessage({
    required String chatId,
    required String text,
  });
}

abstract interface class ConnectBookAccountDeletionRepository {
  Future<Map<String, dynamic>> deleteCurrentAccount(String password);
}

class SupabaseAuthRepository implements ConnectBookAuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  User? get currentUser => _client.auth.currentUser;

  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  }) {
    return _client.auth.signUp(
      email: email,
      password: password,
      data: {'full_name': displayName},
    );
  }

  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> sendPasswordReset(String email) {
    return _client.auth.resetPasswordForEmail(email);
  }
}

class SupabaseProfileRepository implements ConnectBookProfileRepository {
  SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  static const _editableFields = <String>{
    'username',
    'display_name',
    'avatar_url',
    'bio',
    'location',
    'website',
    'visibility',
  };

  static Map<String, dynamic> sanitizeProfileUpdates(
    Map<String, dynamic> profileUpdates,
  ) {
    return {
      for (final entry in profileUpdates.entries)
        if (_editableFields.contains(entry.key)) entry.key: entry.value,
    };
  }

  @override
  Future<Map<String, dynamic>?> getCurrentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final row =
        await _client.from('profiles').select().eq('id', user.id).maybeSingle();
    return row;
  }

  @override
  Future<void> updateCurrentProfile(
    Map<String, dynamic> profileUpdates,
  ) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('You must be signed in.');
    }

    final safeUpdates = sanitizeProfileUpdates(profileUpdates);
    if (safeUpdates.isEmpty) return;

    await _client.from('profiles').update(safeUpdates).eq('id', user.id);
  }
}

class SupabaseSocialRepository implements ConnectBookSocialRepository {
  SupabaseSocialRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> follow(String userId) async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) {
      throw const AuthException('You must be signed in.');
    }
    if (userId == currentUser.id) {
      throw const FormatException('You cannot follow your own profile.');
    }
    await _client.rpc(
      'follow_user',
      params: {'p_following_id': userId},
    );
  }

  @override
  Future<void> unfollow(String userId) async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) {
      throw const AuthException('You must be signed in.');
    }
    await _client
        .from('follows')
        .delete()
        .eq('follower_id', currentUser.id)
        .eq('following_id', userId);
  }

  @override
  Future<List<Map<String, dynamic>>> getProfileDirectory() async {
    final currentUser = _client.auth.currentUser;
    final rows = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url, bio, location')
        .eq('visibility', 'public')
        .limit(60);
    if (currentUser == null) return rows;
    return rows.where((row) => row['id'] != currentUser.id).toList();
  }
}

class SupabaseMessagingRepository implements ConnectBookMessagingRepository {
  SupabaseMessagingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String> getOrCreateDirectChat(String otherUserId) async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) {
      throw const AuthException('You must be signed in.');
    }
    if (otherUserId == currentUser.id) {
      throw const FormatException('You cannot start a chat with yourself.');
    }

    final result = await _client.rpc(
      'get_or_create_direct_chat',
      params: {'p_other_user_id': otherUserId},
    );
    return parseDirectChatId(result);
  }

  static String parseDirectChatId(Object? result) {
    if (result is String && result.isNotEmpty) return result;
    throw const FormatException('Direct chat response is invalid.');
  }

  @override
  Future<List<Map<String, dynamic>>> getChats() async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) return const [];

    return _client
        .from('chat_participants')
        .select('chat_id, chats(title, created_at, created_by)')
        .eq('user_id', currentUser.id)
        .order('joined_at');
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMessages(String chatId) {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('chat_id', chatId)
        .order('created_at');
  }

  @override
  Future<void> sendMessage({
    required String chatId,
    required String text,
  }) async {
    final currentUser = _client.auth.currentUser;
    final cleanText = text.trim();
    if (currentUser == null) {
      throw const AuthException('You must be signed in.');
    }
    if (cleanText.isEmpty) return;

    await _client.from('messages').insert({
      'chat_id': chatId,
      'sender_id': currentUser.id,
      'text': cleanText,
      'moderation_status': 'visible',
    });
  }
}

class SupabaseAccountDeletionRepository
    implements ConnectBookAccountDeletionRepository {
  SupabaseAccountDeletionRepository(this._client);

  final SupabaseClient _client;

  static void validateDeletionPassword(String password) {
    if (password.isEmpty) {
      throw const FormatException('Enter your password to continue.');
    }
  }

  @override
  Future<Map<String, dynamic>> deleteCurrentAccount(String password) async {
    final user = _client.auth.currentUser;
    final email = user?.email?.trim();
    if (user == null || email == null || email.isEmpty) {
      throw const AuthException('You must be signed in.');
    }
    validateDeletionPassword(password);

    await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );

    final response = await _client.functions.invoke(
      'delete-account',
      body: {'confirmed': true},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('Account deletion response is invalid.');
    }
    return Map<String, dynamic>.from(data);
  }
}

bool isConnectBookAdminRole(String? role) =>
    role == 'admin' || role == 'moderator';

bool canManageConnectBookRoles(String? role) => role == 'admin';

class AdminDashboardSummary {
  const AdminDashboardSummary({
    required this.totalUsers,
    required this.activeUsers30d,
    required this.totalPosts,
    required this.openReports,
    required this.totalReports,
    required this.activeSubscriptions,
    required this.revenueMinor,
    required this.revenueAvailable,
  });

  final int totalUsers;
  final int activeUsers30d;
  final int totalPosts;
  final int openReports;
  final int totalReports;
  final int activeSubscriptions;
  final int? revenueMinor;
  final bool revenueAvailable;

  factory AdminDashboardSummary.fromJson(Map<String, dynamic> json) {
    int number(String key) {
      final value = json[key];
      if (value is num) return value.toInt();
      throw FormatException('Dashboard response is missing numeric $key.');
    }

    final revenue = json['revenueMinor'];
    if (revenue != null && revenue is! num) {
      throw const FormatException('Dashboard revenue value is invalid.');
    }

    return AdminDashboardSummary(
      totalUsers: number('totalUsers'),
      activeUsers30d: number('activeUsers30d'),
      totalPosts: number('totalPosts'),
      openReports: number('openReports'),
      totalReports: number('totalReports'),
      activeSubscriptions: number('activeSubscriptions'),
      revenueMinor: (revenue as num?)?.toInt(),
      revenueAvailable: json['revenueAvailable'] == true,
    );
  }
}

class AdminActivityPoint {
  const AdminActivityPoint({
    required this.day,
    required this.newUsers,
    required this.newPosts,
    required this.reports,
  });

  final DateTime day;
  final int newUsers;
  final int newPosts;
  final int reports;

  factory AdminActivityPoint.fromJson(Map<String, dynamic> json) {
    int number(String key) {
      final value = json[key];
      if (value is num) return value.toInt();
      throw FormatException('Activity response is missing numeric $key.');
    }

    final date = json['day'];
    if (date is! String) {
      throw const FormatException('Activity response is missing its date.');
    }

    return AdminActivityPoint(
      day: DateTime.parse(date),
      newUsers: number('newUsers'),
      newPosts: number('newPosts'),
      reports: number('reports'),
    );
  }
}

class AdminDashboardUser {
  const AdminDashboardUser({
    required this.id,
    required this.displayName,
    required this.username,
    required this.createdAt,
    required this.verified,
    required this.role,
  });

  final String id;
  final String? displayName;
  final String? username;
  final DateTime createdAt;
  final bool verified;
  final String role;

  factory AdminDashboardUser.fromJson(
    Map<String, dynamic> json, {
    required String role,
  }) {
    final id = json['id'];
    final createdAt = json['created_at'];
    if (id is! String || createdAt is! String) {
      throw const FormatException('User row is missing required fields.');
    }
    return AdminDashboardUser(
      id: id,
      displayName: json['display_name'] as String?,
      username: json['username'] as String?,
      createdAt: DateTime.parse(createdAt),
      verified: json['verified'] == true,
      role: role,
    );
  }
}

class AdminDashboardPost {
  const AdminDashboardPost({
    required this.id,
    required this.authorId,
    required this.text,
    required this.moderationStatus,
    required this.createdAt,
    required this.likeCount,
    required this.commentCount,
  });

  final String id;
  final String authorId;
  final String text;
  final String moderationStatus;
  final DateTime createdAt;
  final int likeCount;
  final int commentCount;

  factory AdminDashboardPost.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final authorId = json['author_id'];
    final text = json['text'];
    final status = json['moderation_status'];
    final createdAt = json['created_at'];
    if (id is! String ||
        authorId is! String ||
        text is! String ||
        status is! String ||
        createdAt is! String) {
      throw const FormatException('Post row is missing required fields.');
    }
    return AdminDashboardPost(
      id: id,
      authorId: authorId,
      text: text,
      moderationStatus: status,
      createdAt: DateTime.parse(createdAt),
      likeCount: _adminInt(json['like_count'], 'like_count'),
      commentCount: _adminInt(json['comment_count'], 'comment_count'),
    );
  }
}

class AdminDashboardReport {
  const AdminDashboardReport({
    required this.id,
    required this.reporterId,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.details,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String reporterId;
  final String targetType;
  final String targetId;
  final String reason;
  final String? details;
  final String status;
  final DateTime createdAt;

  factory AdminDashboardReport.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final reporterId = json['reporter_id'];
    final targetType = json['target_type'];
    final targetId = json['target_id'];
    final reason = json['reason'];
    final status = json['status'];
    final createdAt = json['created_at'];
    if (id is! String ||
        reporterId is! String ||
        targetType is! String ||
        targetId is! String ||
        reason is! String ||
        status is! String ||
        createdAt is! String) {
      throw const FormatException('Report row is missing required fields.');
    }
    return AdminDashboardReport(
      id: id,
      reporterId: reporterId,
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      details: json['details'] as String?,
      status: status,
      createdAt: DateTime.parse(createdAt),
    );
  }
}

class AdminDashboardSubscription {
  const AdminDashboardSubscription({
    required this.id,
    required this.userId,
    required this.provider,
    required this.status,
    required this.currentPeriodEnd,
    required this.cancelAtPeriodEnd,
  });

  final String id;
  final String userId;
  final String provider;
  final String status;
  final DateTime? currentPeriodEnd;
  final bool cancelAtPeriodEnd;

  factory AdminDashboardSubscription.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final userId = json['user_id'];
    final provider = json['provider'];
    final status = json['status'];
    final periodEnd = json['current_period_end'];
    if (id is! String ||
        userId is! String ||
        provider is! String ||
        status is! String ||
        (periodEnd != null && periodEnd is! String)) {
      throw const FormatException(
        'Subscription row is missing required fields.',
      );
    }
    return AdminDashboardSubscription(
      id: id,
      userId: userId,
      provider: provider,
      status: status,
      currentPeriodEnd:
          periodEnd == null ? null : DateTime.parse(periodEnd as String),
      cancelAtPeriodEnd: json['cancel_at_period_end'] == true,
    );
  }
}

int _adminInt(dynamic value, String field) {
  if (value is num) return value.toInt();
  throw FormatException('Database row is missing numeric $field.');
}

abstract interface class ConnectBookAdminRepository {
  User? get currentUser;

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();

  Future<String?> getCurrentRole();

  Future<AdminDashboardSummary> getSummary();

  Future<List<AdminActivityPoint>> getActivity({int days = 30});

  Future<List<AdminDashboardUser>> getUsers({
    int limit = 50,
    int offset = 0,
  });

  Future<List<AdminDashboardPost>> getPosts({
    int limit = 50,
    int offset = 0,
  });

  Future<List<AdminDashboardReport>> getReports({
    int limit = 50,
    int offset = 0,
  });
  Future<List<AdminDashboardSubscription>> getSubscriptions({
    int limit = 50,
    int offset = 0,
  });

  Future<void> setUserRole({required String userId, required String role});

  Future<void> moderatePost({
    required String postId,
    required String status,
    required String reason,
  });

  Future<void> updateReport({
    required String reportId,
    required String status,
    required String resolution,
  });
}

class SupabaseAdminRepository implements ConnectBookAdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  @override
  User? get currentUser => _client.auth.currentUser;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<String?> getCurrentRole() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('roles')
        .select('role')
        .eq('user_id', user.id)
        .maybeSingle();
    return row?['role'] as String?;
  }

  @override
  Future<AdminDashboardSummary> getSummary() async {
    final result = await _client.rpc('admin_dashboard_overview');
    if (result is! Map) {
      throw const FormatException('Dashboard overview response is invalid.');
    }
    return AdminDashboardSummary.fromJson(
      Map<String, dynamic>.from(result),
    );
  }

  @override
  Future<List<AdminActivityPoint>> getActivity({int days = 30}) async {
    final result = await _client.rpc(
      'admin_dashboard_activity',
      params: {'p_days': days},
    );
    if (result is! List) {
      throw const FormatException('Dashboard activity response is invalid.');
    }
    return result
        .map((row) => AdminActivityPoint.fromJson(
              Map<String, dynamic>.from(row as Map),
            ))
        .toList();
  }

  @override
  Future<List<AdminDashboardUser>> getUsers({
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await _client
        .from('profiles')
        .select('id, display_name, username, created_at, verified')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    final ids = rows.map((row) => row['id'] as String).toList();
    if (ids.isEmpty) return const [];
    final roleRows = await _client
        .from('roles')
        .select('user_id, role')
        .inFilter('user_id', ids);
    final roles = {
      for (final row in roleRows)
        row['user_id'] as String: row['role'] as String,
    };
    return rows
        .map((row) => AdminDashboardUser.fromJson(
              row,
              role: roles[row['id']] ?? 'unassigned',
            ))
        .toList();
  }

  @override
  Future<List<AdminDashboardPost>> getPosts({
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await _client
        .from('posts')
        .select(
          'id, author_id, text, moderation_status, created_at, like_count, comment_count',
        )
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(AdminDashboardPost.fromJson).toList();
  }

  @override
  Future<List<AdminDashboardReport>> getReports({
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await _client
        .from('reports')
        .select(
          'id, reporter_id, target_type, target_id, reason, details, status, created_at',
        )
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(AdminDashboardReport.fromJson).toList();
  }

  @override
  Future<List<AdminDashboardSubscription>> getSubscriptions({
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await _client
        .from('subscriptions')
        .select(
          'id, user_id, provider, status, current_period_end, cancel_at_period_end',
        )
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(AdminDashboardSubscription.fromJson).toList();
  }

  @override
  Future<void> setUserRole({
    required String userId,
    required String role,
  }) async {
    await _client.rpc(
      'admin_set_user_role',
      params: {'p_user_id': userId, 'p_role': role},
    );
  }

  @override
  Future<void> moderatePost({
    required String postId,
    required String status,
    required String reason,
  }) async {
    await _client.rpc(
      'admin_moderate_post',
      params: {
        'p_post_id': postId,
        'p_status': status,
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> updateReport({
    required String reportId,
    required String status,
    required String resolution,
  }) async {
    await _client.rpc(
      'admin_update_report',
      params: {
        'p_report_id': reportId,
        'p_status': status,
        'p_resolution': resolution,
      },
    );
  }
}
