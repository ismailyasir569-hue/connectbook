import 'package:material_ui/material_ui.dart';

import 'supabase_repository.dart';

const _adminBackground = Color(0xFF080D1C);
const _adminPanel = Color(0xFF111A2E);
const _adminPanelAlt = Color(0xFF18243B);
const _adminBlue = Color(0xFF4388F5);
const _adminMuted = Color(0xFF9AA9C4);

class SupabaseAdminDashboardPage extends StatefulWidget {
  const SupabaseAdminDashboardPage({
    super.key,
    required this.repository,
  });

  final ConnectBookAdminRepository? repository;

  @override
  State<SupabaseAdminDashboardPage> createState() =>
      _SupabaseAdminDashboardPageState();
}

class _SupabaseAdminDashboardPageState
    extends State<SupabaseAdminDashboardPage> {
  bool _checkingAccess = true;
  String? _role;
  Object? _accessError;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final repository = widget.repository;
    if (repository == null || repository.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _checkingAccess = false;
        _role = null;
        _accessError = null;
      });
      return;
    }

    setState(() {
      _checkingAccess = true;
      _accessError = null;
    });
    try {
      final role = await repository.getCurrentRole();
      if (!mounted) return;
      setState(() {
        _role = role;
        _checkingAccess = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _accessError = error;
        _checkingAccess = false;
      });
    }
  }

  Future<void> _signIn(String email, String password) async {
    await widget.repository!.signIn(email: email, password: password);
    await _checkAccess();
  }

  Future<void> _signOut() async {
    await widget.repository!.signOut();
    await _checkAccess();
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    if (repository == null) {
      return const _AdminMessagePage(
        title: 'Supabase is not configured',
        message:
            'Build with SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY (or SUPABASE_ANON_KEY) to connect this dashboard.',
        icon: Icons.cloud_off_outlined,
      );
    }
    if (_checkingAccess) {
      return const Scaffold(
        backgroundColor: _adminBackground,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (repository.currentUser == null) {
      return _AdminSignInPage(onSignIn: _signIn);
    }
    if (_accessError != null) {
      return _AdminMessagePage(
        title: 'Could not verify administrator access',
        message: 'Supabase role lookup failed: $_accessError',
        icon: Icons.error_outline,
        actionLabel: 'Retry',
        onAction: _checkAccess,
      );
    }
    if (!isConnectBookAdminRole(_role)) {
      return _AdminMessagePage(
        title: 'Administrator access required',
        message:
            'This Supabase account does not have the admin or moderator role. Roles must be granted by a trusted administrator.',
        icon: Icons.lock_outline,
        actionLabel: 'Sign out',
        onAction: _signOut,
      );
    }
    return _AdminWorkspace(
      repository: repository,
      role: _role!,
      onSignOut: _signOut,
    );
  }
}

class _AdminSignInPage extends StatefulWidget {
  const _AdminSignInPage({required this.onSignIn});

  final Future<void> Function(String email, String password) onSignIn;

  @override
  State<_AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends State<_AdminSignInPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSignIn(_email.text.trim(), _password.text);
      _password.clear();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _adminBackground,
        appBar: AppBar(
          title: const Text('ConnectBook Admin'),
          backgroundColor: _adminBackground,
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                color: _adminPanel,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.admin_panel_settings_outlined,
                          color: _adminBlue,
                          size: 44,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Sign in with Supabase',
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Use an existing administrator account. Dashboard access is checked against the database role.',
                          style: TextStyle(color: _adminMuted),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: (value) =>
                              value == null || !value.trim().contains('@')
                                  ? 'Enter a valid email address.'
                                  : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Enter your password.'
                              : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Sign-in failed: $_error',
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: _busy ? null : _submit,
                          icon: _busy
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.login),
                          label: Text(_busy ? 'Signing in…' : 'Sign in'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _AdminMessagePage extends StatelessWidget {
  const _AdminMessagePage({
    required this.title,
    required this.message,
    required this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _adminBackground,
        appBar: AppBar(
          title: const Text('ConnectBook Admin'),
          backgroundColor: _adminBackground,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Card(
                color: _adminPanel,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 44, color: _adminBlue),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        style: const TextStyle(color: _adminMuted),
                        textAlign: TextAlign.center,
                      ),
                      if (actionLabel != null && onAction != null) ...[
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: onAction,
                          child: Text(actionLabel!),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _AdminSection {
  const _AdminSection(this.title, this.icon);

  final String title;
  final IconData icon;
}

const _adminSections = [
  _AdminSection('Overview', Icons.dashboard_outlined),
  _AdminSection('Users', Icons.people_outline),
  _AdminSection('Posts', Icons.article_outlined),
  _AdminSection('Reports', Icons.flag_outlined),
  _AdminSection('Subscriptions', Icons.workspace_premium_outlined),
  _AdminSection('Analytics', Icons.query_stats_outlined),
  _AdminSection('Settings & roles', Icons.settings_outlined),
];

class _AdminWorkspace extends StatefulWidget {
  const _AdminWorkspace({
    required this.repository,
    required this.role,
    required this.onSignOut,
  });

  final ConnectBookAdminRepository repository;
  final String role;
  final Future<void> Function() onSignOut;

  @override
  State<_AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<_AdminWorkspace> {
  int _selectedIndex = 0;
  int _refreshCount = 0;

  void _select(int index, BuildContext navigationContext) {
    setState(() => _selectedIndex = index);
    final scaffold = Scaffold.maybeOf(navigationContext);
    if (scaffold?.isDrawerOpen == true) scaffold!.closeDrawer();
  }

  Widget _page() {
    final key = ValueKey('$_selectedIndex-$_refreshCount');
    return switch (_selectedIndex) {
      0 => _OverviewPage(key: key, repository: widget.repository),
      1 => _UsersPage(
          key: key,
          repository: widget.repository,
          canManageRoles: canManageConnectBookRoles(widget.role),
        ),
      2 => _PostsPage(key: key, repository: widget.repository),
      3 => _ReportsPage(key: key, repository: widget.repository),
      4 => _SubscriptionsPage(key: key, repository: widget.repository),
      5 => _AnalyticsPage(key: key, repository: widget.repository),
      _ => _SettingsPage(
          key: key,
          repository: widget.repository,
          role: widget.role,
        ),
    };
  }

  Widget _navigation({required bool compact}) => Builder(
        builder: (navigationContext) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          children: [
            if (!compact)
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 18),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: _adminBlue,
                      child: Icon(Icons.hub_outlined, color: Colors.white),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'ConnectBook',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                    ),
                  ],
                ),
              ),
            for (var index = 0; index < _adminSections.length; index++)
              Tooltip(
                message: _adminSections[index].title,
                child: ListTile(
                  selected: index == _selectedIndex,
                  selectedTileColor: _adminBlue.withValues(alpha: .18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: Icon(
                    _adminSections[index].icon,
                    color: index == _selectedIndex ? _adminBlue : _adminMuted,
                  ),
                  title: compact ? null : Text(_adminSections[index].title),
                  onTap: () => _select(index, navigationContext),
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final title = _adminSections[_selectedIndex].title;
    return Scaffold(
      backgroundColor: _adminBackground,
      drawer: wide
          ? null
          : Drawer(
              backgroundColor: _adminPanel,
              child: SafeArea(child: _navigation(compact: false)),
            ),
      appBar: AppBar(
        backgroundColor: _adminBackground,
        leading: wide
            ? const SizedBox.shrink()
            : Builder(
                builder: (context) => IconButton(
                  tooltip: 'Open dashboard navigation',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu),
                ),
              ),
        title: Text(title),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: Chip(
                avatar: const Icon(Icons.verified_user, size: 16),
                label: Text(widget.role),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() => _refreshCount++),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            Container(
              width: 248,
              color: _adminPanel,
              child: SafeArea(child: _navigation(compact: false)),
            ),
          Expanded(
            child: SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1440),
                  child: _page(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewPage extends StatelessWidget {
  const _OverviewPage({super.key, required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminDashboardSummary>(
        future: repository.getSummary(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
                message: 'Could not load overview: ${snapshot.error}');
          }
          if (!snapshot.hasData) return const _Loading();
          final summary = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _PageIntro(
                title: 'Platform overview',
                subtitle: 'Live counts from the ConnectBook Supabase project.',
              ),
              const SizedBox(height: 18),
              _MetricGrid(
                metrics: [
                  _Metric(
                    'Registered users',
                    '${summary.totalUsers}',
                    Icons.people_alt_outlined,
                  ),
                  _Metric(
                    'Active · 30 days',
                    '${summary.activeUsers30d}',
                    Icons.online_prediction_outlined,
                  ),
                  _Metric(
                    'Posts',
                    '${summary.totalPosts}',
                    Icons.article_outlined,
                  ),
                  _Metric(
                    'Open reports',
                    '${summary.openReports}',
                    Icons.flag_outlined,
                  ),
                  _Metric(
                    'Active subscriptions',
                    '${summary.activeSubscriptions}',
                    Icons.workspace_premium_outlined,
                  ),
                  _Metric(
                    'Revenue',
                    summary.revenueAvailable && summary.revenueMinor != null
                        ? summary.revenueMinor.toString()
                        : 'Unavailable',
                    Icons.payments_outlined,
                    detail: summary.revenueAvailable
                        ? 'Reported by payment ledger'
                        : 'No verified payment ledger is configured',
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _Panel(
                title: 'Recent platform activity',
                subtitle: 'New users, posts and reports by day.',
                child: FutureBuilder<List<AdminActivityPoint>>(
                  future: repository.getActivity(),
                  builder: (context, activity) {
                    if (activity.hasError) {
                      return _InlineError(
                        message: 'Could not load activity: ${activity.error}',
                      );
                    }
                    if (!activity.hasData) {
                      return const SizedBox(
                        height: 190,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    return _ActivityChart(points: activity.data!);
                  },
                ),
              ),
            ],
          );
        },
      );
}

class _UsersPage extends StatefulWidget {
  const _UsersPage({
    super.key,
    required this.repository,
    required this.canManageRoles,
  });

  final ConnectBookAdminRepository repository;
  final bool canManageRoles;

  @override
  State<_UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<_UsersPage> {
  static const _pageSize = 50;
  late Future<List<AdminDashboardUser>> _users;
  int _offset = 0;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _users = _loadUsers();
  }

  Future<List<AdminDashboardUser>> _loadUsers() =>
      widget.repository.getUsers(limit: _pageSize, offset: _offset);

  void _reload() => setState(() => _users = _loadUsers());

  void _movePage(int direction) {
    setState(() {
      _offset += direction * _pageSize;
      _users = _loadUsers();
      _query = '';
    });
  }

  Future<void> _changeRole(AdminDashboardUser user, String role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change account role?'),
        content: Text(
          'Set ${user.displayName ?? user.username ?? user.id} to $role? This applies immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.setUserRole(userId: user.id, role: role);
      if (!mounted) return;
      _reload();
      _showMessage(context, 'Role updated.');
    } catch (error) {
      if (mounted) _showMessage(context, 'Role update failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AdminDashboardUser>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
                message: 'Could not load users: ${snapshot.error}');
          }
          if (!snapshot.hasData) return const _Loading();
          final query = _query.trim().toLowerCase();
          final users = snapshot.data!.where((user) {
            if (query.isEmpty) return true;
            return (user.displayName ?? '').toLowerCase().contains(query) ||
                (user.username ?? '').toLowerCase().contains(query) ||
                user.id.toLowerCase().contains(query);
          }).toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _PageIntro(
                title: 'User management',
                subtitle:
                    'Manage Supabase profiles and application roles. User creation and profile privileges remain server-controlled.',
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Search this page of users',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 12),
              if (!widget.canManageRoles)
                const _InfoBanner(
                  message:
                      'Moderator access is read-only for administrator roles.',
                  icon: Icons.info_outline,
                ),
              if (users.isEmpty)
                const _EmptyState(message: 'No matching users in this page.')
              else
                ...users.map(
                  (user) => _UserCard(
                    user: user,
                    canManageRoles: widget.canManageRoles,
                    onSelectRole: (role) => _changeRole(user, role),
                  ),
                ),
              _PageControls(
                offset: _offset,
                count: snapshot.data!.length,
                pageSize: _pageSize,
                onPrevious: _offset == 0 ? null : () => _movePage(-1),
                onNext: snapshot.data!.length < _pageSize
                    ? null
                    : () => _movePage(1),
              ),
            ],
          );
        },
      );
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.canManageRoles,
    required this.onSelectRole,
  });

  final AdminDashboardUser user;
  final bool canManageRoles;
  final ValueChanged<String> onSelectRole;

  @override
  Widget build(BuildContext context) => Card(
        color: _adminPanel,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: _adminBlue.withValues(alpha: .18),
            child: Text(
              ((user.displayName ?? user.username ?? '?').isNotEmpty
                      ? (user.displayName ?? user.username ?? '?')[0]
                      : '?')
                  .toUpperCase(),
            ),
          ),
          title: Text(user.displayName ?? user.username ?? 'ConnectBook user'),
          subtitle: Text(
            '@${user.username ?? 'no-username'} · ${user.id.substring(0, 8)} · joined ${_formatDate(user.createdAt)}${user.verified ? ' · verified' : ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: canManageRoles
              ? PopupMenuButton<String>(
                  tooltip: 'Change role',
                  initialValue: null,
                  onSelected: onSelectRole,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'member', child: Text('Member')),
                    PopupMenuItem(value: 'moderator', child: Text('Moderator')),
                    PopupMenuItem(value: 'admin', child: Text('Administrator')),
                  ],
                  child: Chip(
                    label: Text(user.role),
                    avatar: const Icon(Icons.manage_accounts, size: 16),
                  ),
                )
              : Chip(label: Text(user.role)),
        ),
      );
}

class _PostsPage extends StatefulWidget {
  const _PostsPage({super.key, required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  State<_PostsPage> createState() => _PostsPageState();
}

class _PostsPageState extends State<_PostsPage> {
  static const _pageSize = 50;
  late Future<List<AdminDashboardPost>> _posts;
  int _offset = 0;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _posts = _loadPosts();
  }

  Future<List<AdminDashboardPost>> _loadPosts() =>
      widget.repository.getPosts(limit: _pageSize, offset: _offset);

  void _reload() => setState(() => _posts = _loadPosts());

  void _movePage(int direction) {
    setState(() {
      _offset += direction * _pageSize;
      _posts = _loadPosts();
    });
  }

  Future<void> _moderate(AdminDashboardPost post, String status) async {
    final reason = await _askForReason(
      context,
      title: 'Moderate post',
      label: 'Reason for this action',
    );
    if (reason == null) return;
    try {
      await widget.repository.moderatePost(
        postId: post.id,
        status: status,
        reason: reason,
      );
      if (!mounted) return;
      _reload();
      _showMessage(context, 'Post moderation saved.');
    } catch (error) {
      if (mounted) _showMessage(context, 'Post update failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AdminDashboardPost>>(
        future: _posts,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
                message: 'Could not load posts: ${snapshot.error}');
          }
          if (!snapshot.hasData) return const _Loading();
          final posts = snapshot.data!
              .where((post) =>
                  _filter == 'all' || post.moderationStatus == _filter)
              .toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _PageIntro(
                title: 'Post moderation',
                subtitle:
                    'Review recent posts and record moderation decisions through the protected database function.',
              ),
              const SizedBox(height: 14),
              _StatusFilter(
                value: _filter,
                values: const ['all', 'visible', 'under_review', 'removed'],
                onChanged: (value) => setState(() => _filter = value),
              ),
              const SizedBox(height: 12),
              if (posts.isEmpty)
                const _EmptyState(message: 'No posts match this filter.')
              else
                ...posts.map(
                  (post) => Card(
                    color: _adminPanel,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _StatusChip(status: post.moderationStatus),
                              Text(
                                'Author ${post.authorId.substring(0, 8)} · ${_formatDate(post.createdAt)}',
                                style: const TextStyle(color: _adminMuted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(post.text),
                          const SizedBox(height: 8),
                          Text(
                            '${post.likeCount} likes · ${post.commentCount} comments',
                            style: const TextStyle(color: _adminMuted),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (post.moderationStatus != 'under_review')
                                OutlinedButton(
                                  onPressed: () =>
                                      _moderate(post, 'under_review'),
                                  child: const Text('Review'),
                                ),
                              if (post.moderationStatus != 'removed')
                                OutlinedButton(
                                  onPressed: () => _moderate(post, 'removed'),
                                  child: const Text('Remove'),
                                ),
                              if (post.moderationStatus != 'visible')
                                OutlinedButton(
                                  onPressed: () => _moderate(post, 'visible'),
                                  child: const Text('Restore'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              _PageControls(
                offset: _offset,
                count: snapshot.data!.length,
                pageSize: _pageSize,
                onPrevious: _offset == 0 ? null : () => _movePage(-1),
                onNext: snapshot.data!.length < _pageSize
                    ? null
                    : () => _movePage(1),
              ),
            ],
          );
        },
      );
}

class _ReportsPage extends StatefulWidget {
  const _ReportsPage({super.key, required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  State<_ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<_ReportsPage> {
  static const _pageSize = 50;
  late Future<List<AdminDashboardReport>> _reports;
  int _offset = 0;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _reports = _loadReports();
  }

  Future<List<AdminDashboardReport>> _loadReports() =>
      widget.repository.getReports(limit: _pageSize, offset: _offset);

  void _reload() => setState(() => _reports = _loadReports());

  void _movePage(int direction) {
    setState(() {
      _offset += direction * _pageSize;
      _reports = _loadReports();
    });
  }

  Future<void> _update(AdminDashboardReport report, String status) async {
    final resolution = await _askForReason(
      context,
      title: 'Update report',
      label: status == 'resolved' || status == 'dismissed'
          ? 'Resolution (required)'
          : 'Review note (optional)',
      required: status == 'resolved' || status == 'dismissed',
    );
    if (resolution == null) return;
    try {
      await widget.repository.updateReport(
        reportId: report.id,
        status: status,
        resolution: resolution,
      );
      if (!mounted) return;
      _reload();
      _showMessage(context, 'Report updated.');
    } catch (error) {
      if (mounted) _showMessage(context, 'Report update failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<AdminDashboardReport>>(
        future: _reports,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
              message: 'Could not load reports: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) return const _Loading();
          final reports = snapshot.data!
              .where((report) => _filter == 'all' || report.status == _filter)
              .toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _PageIntro(
                title: 'Report management',
                subtitle:
                    'Review user-submitted reports. Resolution is recorded with the authenticated moderator identity.',
              ),
              const SizedBox(height: 14),
              _StatusFilter(
                value: _filter,
                values: const [
                  'all',
                  'open',
                  'reviewing',
                  'resolved',
                  'dismissed',
                ],
                onChanged: (value) => setState(() => _filter = value),
              ),
              const SizedBox(height: 12),
              if (reports.isEmpty)
                const _EmptyState(message: 'No reports match this filter.')
              else
                ...reports.map(
                  (report) => Card(
                    color: _adminPanel,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _StatusChip(status: report.status),
                              Text(
                                '${report.targetType} · ${_formatDate(report.createdAt)}',
                                style: const TextStyle(color: _adminMuted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            report.reason,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (report.details?.isNotEmpty == true) ...[
                            const SizedBox(height: 6),
                            Text(report.details!),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            'Target ${report.targetId.substring(0, 8)} · reporter ${report.reporterId.substring(0, 8)}',
                            style: const TextStyle(color: _adminMuted),
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (report.status != 'reviewing')
                                TextButton(
                                  onPressed: () => _update(report, 'reviewing'),
                                  child: const Text('Mark reviewing'),
                                ),
                              if (report.status != 'resolved')
                                OutlinedButton(
                                  onPressed: () => _update(report, 'resolved'),
                                  child: const Text('Resolve'),
                                ),
                              if (report.status != 'dismissed')
                                OutlinedButton(
                                  onPressed: () => _update(report, 'dismissed'),
                                  child: const Text('Dismiss'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              _PageControls(
                offset: _offset,
                count: snapshot.data!.length,
                pageSize: _pageSize,
                onPrevious: _offset == 0 ? null : () => _movePage(-1),
                onNext: snapshot.data!.length < _pageSize
                    ? null
                    : () => _movePage(1),
              ),
            ],
          );
        },
      );
}

class _SubscriptionsPage extends StatefulWidget {
  const _SubscriptionsPage({super.key, required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  State<_SubscriptionsPage> createState() => _SubscriptionsPageState();
}

class _SubscriptionsPageState extends State<_SubscriptionsPage> {
  static const _pageSize = 50;
  late Future<List<AdminDashboardSubscription>> _subscriptions;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _subscriptions = _loadSubscriptions();
  }

  Future<List<AdminDashboardSubscription>> _loadSubscriptions() =>
      widget.repository.getSubscriptions(limit: _pageSize, offset: _offset);

  void _movePage(int direction) {
    setState(() {
      _offset += direction * _pageSize;
      _subscriptions = _loadSubscriptions();
    });
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<AdminDashboardSubscription>>(
        future: _subscriptions,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
              message: 'Could not load subscriptions: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) return const _Loading();
          final subscriptions = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _PageIntro(
                title: 'Subscriptions & payments',
                subtitle:
                    'Subscription records are read-only here. Payment state changes require a verified server-side provider integration.',
              ),
              const SizedBox(height: 14),
              const _InfoBanner(
                icon: Icons.info_outline,
                message:
                    'The current schema has subscriptions but no verified payment ledger. Revenue is therefore unavailable, not estimated.',
              ),
              const SizedBox(height: 12),
              if (subscriptions.isEmpty)
                const _EmptyState(
                  message: 'No subscription records are available.',
                )
              else
                ...subscriptions.map(
                  (subscription) => Card(
                    color: _adminPanel,
                    child: ListTile(
                      leading: const Icon(
                        Icons.workspace_premium_outlined,
                        color: _adminBlue,
                      ),
                      title: Text(
                        '${subscription.status} · ${subscription.provider}',
                      ),
                      subtitle: Text(
                        'User ${subscription.userId.substring(0, 8)} · ${subscription.currentPeriodEnd == null ? 'No period end' : 'Period ends ${_formatDate(subscription.currentPeriodEnd!)}'}${subscription.cancelAtPeriodEnd ? ' · cancels at period end' : ''}',
                      ),
                    ),
                  ),
                ),
              _PageControls(
                offset: _offset,
                count: subscriptions.length,
                pageSize: _pageSize,
                onPrevious: _offset == 0 ? null : () => _movePage(-1),
                onNext: subscriptions.length < _pageSize
                    ? null
                    : () => _movePage(1),
              ),
            ],
          );
        },
      );
}

class _AnalyticsPage extends StatelessWidget {
  const _AnalyticsPage({super.key, required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _PageIntro(
            title: 'Platform analytics',
            subtitle: 'Daily activity aggregated from Supabase records.',
          ),
          const SizedBox(height: 16),
          _Panel(
            title: 'Last 30 days',
            subtitle: 'New users, posts and reports.',
            child: FutureBuilder<List<AdminActivityPoint>>(
              future: repository.getActivity(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _InlineError(
                    message: 'Could not load analytics: ${snapshot.error}',
                  );
                }
                if (!snapshot.hasData) {
                  return const SizedBox(
                    height: 190,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return _ActivityChart(points: snapshot.data!);
              },
            ),
          ),
          const SizedBox(height: 12),
          const _InfoBanner(
            icon: Icons.payments_outlined,
            message:
                'Revenue analytics are unavailable because no verified payment ledger exists in the current Supabase schema.',
          ),
        ],
      );
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
    super.key,
    required this.repository,
    required this.role,
  });

  final ConnectBookAdminRepository repository;
  final String role;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _PageIntro(
            title: 'Settings & administrator roles',
            subtitle:
                'Role changes are authorized by a database function; no client can grant itself access.',
          ),
          const SizedBox(height: 16),
          _Panel(
            title: 'Session and access',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SettingsRow(
                  label: 'Authentication',
                  value: 'Supabase Auth',
                  icon: Icons.verified_user_outlined,
                ),
                _SettingsRow(
                  label: 'Current access role',
                  value: role,
                  icon: Icons.admin_panel_settings_outlined,
                ),
                const _SettingsRow(
                  label: 'Privileged client keys',
                  value: 'Not used by this dashboard',
                  icon: Icons.key_off_outlined,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Panel(
            title: 'Role management',
            subtitle:
                'An initial administrator must be granted by a trusted operator in Supabase before this panel can manage roles.',
            child: canManageConnectBookRoles(role)
                ? _RoleManagementList(repository: repository)
                : const _InfoBanner(
                    icon: Icons.lock_outline,
                    message:
                        'Only administrators can change administrator roles.',
                  ),
          ),
        ],
      );
}

class _RoleManagementList extends StatefulWidget {
  const _RoleManagementList({required this.repository});

  final ConnectBookAdminRepository repository;

  @override
  State<_RoleManagementList> createState() => _RoleManagementListState();
}

class _RoleManagementListState extends State<_RoleManagementList> {
  static const _pageSize = 50;
  late Future<List<AdminDashboardUser>> _users;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _users = _loadUsers();
  }

  Future<List<AdminDashboardUser>> _loadUsers() =>
      widget.repository.getUsers(limit: _pageSize, offset: _offset);

  void _movePage(int direction) {
    setState(() {
      _offset += direction * _pageSize;
      _users = _loadUsers();
    });
  }

  Future<void> _setRole(AdminDashboardUser user, String role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change account role?'),
        content: Text(
          'Set ${user.displayName ?? user.username ?? user.id} to $role? This applies immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.setUserRole(userId: user.id, role: role);
      if (!mounted) return;
      setState(() => _users = _loadUsers());
      _showMessage(context, 'Role updated.');
    } catch (error) {
      if (mounted) _showMessage(context, 'Role update failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AdminDashboardUser>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _InlineError(
              message: 'Could not load roles: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return Column(
            children: [
              ...snapshot.data!.map(
                (user) => _UserCard(
                  user: user,
                  canManageRoles: true,
                  onSelectRole: (role) => _setRole(user, role),
                ),
              ),
              _PageControls(
                offset: _offset,
                count: snapshot.data!.length,
                pageSize: _pageSize,
                onPrevious: _offset == 0 ? null : () => _movePage(-1),
                onNext: snapshot.data!.length < _pageSize
                    ? null
                    : () => _movePage(1),
              ),
            ],
          );
        },
      );
}

class _Metric {
  const _Metric(this.label, this.value, this.icon, {this.detail});

  final String label;
  final String value;
  final IconData icon;
  final String? detail;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics});

  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1000
              ? 3
              : constraints.maxWidth >= 620
                  ? 2
                  : 1;
          final spacing = 12.0;
          final width =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: metrics
                .map(
                  (metric) => SizedBox(
                    width: width,
                    child: Card(
                      color: _adminPanel,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(metric.icon, color: _adminBlue),
                            const SizedBox(height: 14),
                            Text(
                              metric.value,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              metric.label,
                              style: const TextStyle(color: _adminMuted),
                            ),
                            if (metric.detail != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                metric.detail!,
                                style: const TextStyle(
                                  color: _adminMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      );
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart({required this.points});

  final List<AdminActivityPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 160,
        child: Center(child: Text('No activity data returned.')),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _ChartLegend(color: _adminBlue, label: 'Users'),
            _ChartLegend(color: Color(0xFF27C9A8), label: 'Posts'),
            _ChartLegend(color: Color(0xFFFFB454), label: 'Reports'),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 210,
          width: double.infinity,
          child: CustomPaint(
            painter: _ActivityChartPainter(points),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_formatDate(points.first.day)),
            Text(_formatDate(points.last.day)),
          ],
        ),
      ],
    );
  }
}

class _ActivityChartPainter extends CustomPainter {
  _ActivityChartPainter(this.points);

  final List<AdminActivityPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 8.0;
    const right = 8.0;
    const top = 8.0;
    const bottom = 8.0;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final maximum = points
        .expand((point) => [point.newUsers, point.newPosts, point.reports])
        .fold<int>(1, (current, value) => value > current ? value : current);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: .08)
      ..strokeWidth = 1;
    for (var row = 0; row <= 4; row++) {
      final y = top + chartHeight * row / 4;
      canvas.drawLine(
          Offset(left, y), Offset(size.width - right, y), gridPaint);
    }

    void drawSeries(List<int> values, Color color) {
      if (values.isEmpty) return;
      final path = Path();
      for (var index = 0; index < values.length; index++) {
        final x = points.length == 1
            ? left + chartWidth / 2
            : left + chartWidth * index / (points.length - 1);
        final y = top + chartHeight * (1 - values[index] / maximum);
        if (index == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    drawSeries(points.map((point) => point.newUsers).toList(), _adminBlue);
    drawSeries(
      points.map((point) => point.newPosts).toList(),
      const Color(0xFF27C9A8),
    );
    drawSeries(
      points.map((point) => point.reports).toList(),
      const Color(0xFFFFB454),
    );
  }

  @override
  bool shouldRepaint(covariant _ActivityChartPainter oldDelegate) =>
      oldDelegate.points != points;
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: _adminMuted)),
        ],
      );
}

class _PageIntro extends StatelessWidget {
  const _PageIntro({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          Text(subtitle, style: const TextStyle(color: _adminMuted)),
        ],
      );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        color: _adminPanel,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: const TextStyle(color: _adminMuted)),
              ],
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: _adminBlue),
        title: Text(label),
        subtitle: Text(value, style: const TextStyle(color: _adminMuted)),
      );
}

class _PageControls extends StatelessWidget {
  const _PageControls({
    required this.offset,
    required this.count,
    required this.pageSize,
    required this.onPrevious,
    required this.onNext,
  });

  final int offset;
  final int count;
  final int pageSize;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final start = count == 0 ? 0 : offset + 1;
    final end = offset + count;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            count == 0 ? 'No records on this page' : 'Showing $start–$end',
            style: const TextStyle(color: _adminMuted),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton(
                onPressed: onPrevious,
                child: const Text('Previous'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: count < pageSize ? null : onNext,
                child: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusFilter extends StatelessWidget {
  const _StatusFilter({
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String value;
  final List<String> values;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: DropdownButton<String>(
          value: value,
          dropdownColor: _adminPanelAlt,
          items: values
              .map(
                (item) => DropdownMenuItem(
                  value: item,
                  child: Text(item.replaceAll('_', ' ')),
                ),
              )
              .toList(),
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'resolved' || 'visible' || 'active' => const Color(0xFF27C9A8),
      'removed' || 'dismissed' || 'past_due' => const Color(0xFFFF6B75),
      'reviewing' || 'under_review' || 'trialing' => const Color(0xFFFFB454),
      _ => _adminBlue,
    };
    return Chip(
      label: Text(status.replaceAll('_', ' ')),
      backgroundColor: color.withValues(alpha: .14),
      side: BorderSide(color: color.withValues(alpha: .4)),
      labelStyle: TextStyle(color: color, fontSize: 12),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        color: _adminPanelAlt,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: _adminBlue),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(26),
        child: Center(
          child: Text(message, style: const TextStyle(color: _adminMuted)),
        ),
      );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
        child: CircularProgressIndicator(),
      );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _InlineError(message: message),
          ),
        ),
      );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xFF381D2B),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
}

Future<String?> _askForReason(
  BuildContext context, {
  required String title,
  required String label,
  bool required = true,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLength: 2000,
          maxLines: 4,
          onChanged: (_) => setDialogState(() {}),
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: required && controller.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String _formatDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
