import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart' show blue, panel, purple, mint;
import 'supabase_config.dart';

class MonetizationHubPage extends StatelessWidget {
  const MonetizationHubPage({super.key});

  static const List<({String title, IconData icon, String detail, Widget page})>
      modules = [
    (
      title: 'Advertising',
      icon: Icons.campaign_outlined,
      detail: 'Sponsored posts, campaign approval and ad analytics.',
      page: AdvertisingPage(),
    ),
    (
      title: 'Premium',
      icon: Icons.workspace_premium_outlined,
      detail: 'Membership plans, entitlements and subscription status.',
      page: PremiumPage(),
    ),
    (
      title: 'Verified Accounts',
      icon: Icons.verified_outlined,
      detail: 'Submit identity and account verification applications.',
      page: VerificationPage(),
    ),
    (
      title: 'Promoted Posts',
      icon: Icons.trending_up_outlined,
      detail: 'Create promotion campaigns for your eligible posts.',
      page: PromotionPage(),
    ),
    (
      title: 'Marketplace',
      icon: Icons.storefront_outlined,
      detail: 'Create listings and discover active marketplace products.',
      page: MarketplacePage(),
    ),
    (
      title: 'Creator Tools',
      icon: Icons.play_circle_outline,
      detail: 'Schedule content and view creator dashboard metrics.',
      page: CreatorToolsPage(),
    ),
    (
      title: 'Brand Partnerships',
      icon: Icons.handshake_outlined,
      detail: 'Manage brand profiles, campaigns and creator requests.',
      page: PartnershipsPage(),
    ),
    (
      title: 'Reporting & Moderation',
      icon: Icons.report_outlined,
      detail: 'Report content and protect your account from unwanted users.',
      page: ModerationPage(),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Business & Monetization')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!isSupabaseConfigured)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline, color: Colors.amber),
                  title: Text('Supabase setup required'),
                  subtitle: Text(
                      'Database features activate when SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY (or SUPABASE_ANON_KEY) are supplied at build time.'),
                ),
              ),
            const SizedBox(height: 8),
            ...modules.map((item) => Card(
                  child: ListTile(
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: blue.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(12)),
                      child: Icon(item.icon, color: blue),
                    ),
                    title: Text(item.title,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(item.detail),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => item.page)),
                  ),
                )),
          ],
        ),
      );
}

abstract class SupabaseFeaturePage extends StatelessWidget {
  const SupabaseFeaturePage({super.key});

  String get title;
  IconData get icon;

  bool get signedIn {
    final client = supabaseClient;
    return client != null && client.auth.currentUser != null;
  }

  Widget buildConfigured(BuildContext context);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: !isSupabaseConfigured
            ? const _BackendRequired('Supabase is not configured')
            : !signedIn
                ? const _BackendRequired(
                    'Sign in with Supabase to use this feature')
                : buildConfigured(context),
      );
}

class _BackendRequired extends StatelessWidget {
  const _BackendRequired(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 48),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class AdvertisingPage extends SupabaseFeaturePage {
  const AdvertisingPage({super.key});
  @override
  String get title => 'Advertising';
  @override
  IconData get icon => Icons.campaign_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'ad_campaigns',
        title: 'Ad campaigns',
        fields: [
          _Field(name: 'name', label: 'Campaign name'),
          _Field(name: 'objective', label: 'Objective'),
        ],
        insertDefaults: {'status': 'draft', 'currency': 'GHS'},
      );
}

class PremiumPage extends SupabaseFeaturePage {
  const PremiumPage({super.key});
  @override
  String get title => 'Premium Membership';
  @override
  IconData get icon => Icons.workspace_premium_outlined;
  @override
  Widget buildConfigured(BuildContext context) => _PlanAndStatusPage();
}

class VerificationPage extends SupabaseFeaturePage {
  const VerificationPage({super.key});
  @override
  String get title => 'Account Verification';
  @override
  IconData get icon => Icons.verified_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'verification_applications',
        title: 'Verification applications',
        fields: [
          _Field(name: 'account_type', label: 'Account type'),
          _Field(name: 'reason', label: 'Verification reason', multiline: true),
        ],
        insertDefaults: {'status': 'pending', 'links': <String>[]},
      );
}

class PromotionPage extends SupabaseFeaturePage {
  const PromotionPage({super.key});
  @override
  String get title => 'Promoted Posts';
  @override
  IconData get icon => Icons.trending_up_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'promotion_campaigns',
        title: 'Promotion campaigns',
        fields: [
          _Field(name: 'name', label: 'Campaign name'),
          _Field(name: 'post_id', label: 'Post ID'),
        ],
        insertDefaults: {'status': 'draft', 'currency': 'GHS'},
      );
}

class MarketplacePage extends SupabaseFeaturePage {
  const MarketplacePage({super.key});
  @override
  String get title => 'Marketplace';
  @override
  IconData get icon => Icons.storefront_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'marketplace_products',
        title: 'Product listings',
        fields: [
          _Field(name: 'title', label: 'Product title'),
          _Field(name: 'description', label: 'Description', multiline: true),
          _Field(
              name: 'price_minor', label: 'Price (minor units)', number: true),
        ],
        insertDefaults: {
          'status': 'draft',
          'currency': 'GHS',
          'quantity': 1,
          'condition': 'new'
        },
      );
}

class CreatorToolsPage extends SupabaseFeaturePage {
  const CreatorToolsPage({super.key});
  @override
  String get title => 'Creator Tools';
  @override
  IconData get icon => Icons.play_circle_outline;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'scheduled_posts',
        title: 'Scheduled posts',
        fields: [
          _Field(name: 'post_text', label: 'Post text', multiline: true),
          _Field(name: 'scheduled_for', label: 'Scheduled time (ISO 8601)'),
        ],
        insertDefaults: {'status': 'scheduled', 'media_paths': <String>[]},
      );
}

class PartnershipsPage extends SupabaseFeaturePage {
  const PartnershipsPage({super.key});
  @override
  String get title => 'Brand Partnerships';
  @override
  IconData get icon => Icons.handshake_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _FormAndList(
        table: 'brand_profiles',
        title: 'Brand profiles',
        fields: [
          _Field(name: 'name', label: 'Brand name'),
          _Field(name: 'description', label: 'Description', multiline: true),
          _Field(name: 'industry', label: 'Industry'),
        ],
        insertDefaults: {'verification_status': 'pending'},
      );
}

class ModerationPage extends SupabaseFeaturePage {
  const ModerationPage({super.key});
  @override
  String get title => 'Reporting & Moderation';
  @override
  IconData get icon => Icons.report_outlined;
  @override
  Widget buildConfigured(BuildContext context) => const _ModerationTools();
}

class _ModerationTools extends StatefulWidget {
  const _ModerationTools();
  @override
  State<_ModerationTools> createState() => _ModerationToolsState();
}

class _ModerationToolsState extends State<_ModerationTools> {
  final _targetId = TextEditingController();
  final _reason = TextEditingController();
  final _blockedId = TextEditingController();
  String _targetType = 'post';

  @override
  void dispose() {
    _targetId.dispose();
    _reason.dispose();
    _blockedId.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    if (_targetId.text.trim().isEmpty || _reason.text.trim().isEmpty) return;
    final client = supabaseClient!;
    try {
      await client.from('reports').insert({
        'reporter_id': client.auth.currentUser!.id,
        'target_type': _targetType,
        'target_id': _targetId.text.trim(),
        'reason': _reason.text.trim(),
        'status': 'open',
      });
      if (!mounted) return;
      _targetId.clear();
      _reason.clear();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Report submitted for moderation review.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _blockUser() async {
    if (_blockedId.text.trim().isEmpty) return;
    final client = supabaseClient!;
    try {
      await client.from('blocked_users').insert({
        'blocker_id': client.auth.currentUser!.id,
        'blocked_id': _blockedId.text.trim(),
      });
      if (!mounted) return;
      _blockedId.clear();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('User blocked.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Submit a report',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _targetType,
            items: const [
              'profile',
              'post',
              'comment',
              'product',
              'chat',
              'campaign'
            ]
                .map((value) =>
                    DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: (value) => setState(() => _targetType = value!),
            decoration: const InputDecoration(labelText: 'Content type'),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _targetId,
              decoration: const InputDecoration(labelText: 'Target ID')),
          const SizedBox(height: 12),
          TextField(
              controller: _reason,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Reason')),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _submitReport, child: const Text('Submit report')),
          const Divider(height: 32),
          const Text('Block a user',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
              controller: _blockedId,
              decoration: const InputDecoration(labelText: 'User ID')),
          const SizedBox(height: 12),
          OutlinedButton(
              onPressed: _blockUser, child: const Text('Block user')),
        ],
      );
}

class _Field {
  const _Field(
      {required this.name,
      required this.label,
      this.multiline = false,
      this.number = false});
  final String name;
  final String label;
  final bool multiline;
  final bool number;
}

class _FormAndList extends StatefulWidget {
  const _FormAndList(
      {required this.table,
      required this.title,
      required this.fields,
      required this.insertDefaults});
  final String table;
  final String title;
  final List<_Field> fields;
  final Map<String, dynamic> insertDefaults;

  @override
  State<_FormAndList> createState() => _FormAndListState();
}

class _FormAndListState extends State<_FormAndList> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      _controllers[field.name] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  SupabaseClient get client => supabaseClient!;
  String get userId => client.auth.currentUser!.id;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final row = <String, dynamic>{...widget.insertDefaults};
      for (final field in widget.fields) {
        final value = _controllers[field.name]!.text.trim();
        row[field.name] = field.number ? int.parse(value) : value;
      }
      if (widget.table == 'ad_campaigns') {
        final accounts = await client.from('ad_accounts').select('id').limit(1);
        if (accounts.isEmpty) {
          throw const FormatException(
              'Create an advertising account in Supabase first.');
        }
        row['account_id'] = accounts.first['id'];
        row['owner_id'] = userId;
      } else if (widget.table == 'verification_applications') {
        row['user_id'] = userId;
        row['links'] = <String>[];
      } else if (widget.table == 'promotion_campaigns') {
        row['owner_id'] = userId;
      } else if (widget.table == 'marketplace_products') {
        row['seller_id'] = userId;
      } else if (widget.table == 'scheduled_posts') {
        row['creator_id'] = userId;
      } else if (widget.table == 'brand_profiles') {
        row['owner_id'] = userId;
      }
      await client.from(widget.table).insert(row);
      if (!mounted) return;
      for (final controller in _controllers.values) {
        controller.clear();
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved securely. Pending server review may apply.')));
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.title,
              style:
                  const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(children: [
              ...widget.fields.map((field) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: _controllers[field.name],
                      maxLines: field.multiline ? 4 : 1,
                      keyboardType: field.number ? TextInputType.number : null,
                      decoration: InputDecoration(labelText: field.label),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                              ? 'Required'
                              : null,
                    ),
                  )),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.redAccent)),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(backgroundColor: purple),
                child: Text(_busy ? 'Saving…' : 'Submit'),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          const Text('Recent records',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: client.from(widget.table).select().limit(30),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) return const Text('No records yet.');
              return Column(
                  children: rows
                      .map((row) => Card(
                            color: panel,
                            child: ListTile(
                              title: Text((row['name'] ??
                                      row['title'] ??
                                      row['post_text'] ??
                                      widget.title)
                                  .toString()),
                              subtitle: Text((row['status'] ??
                                      row['verification_status'] ??
                                      row['account_type'] ??
                                      'pending')
                                  .toString()),
                            ),
                          ))
                      .toList());
            },
          ),
        ],
      );
}

class _PlanAndStatusPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final client = supabaseClient!;
    final userId = client.auth.currentUser!.id;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Membership plans',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: client
            .from('subscription_plans')
            .select()
            .eq('is_active', true)
            .limit(20),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text('Could not load plans: ${snapshot.error}');
          }
          if (!snapshot.hasData) return const CircularProgressIndicator();
          final plans = snapshot.data!;
          if (plans.isEmpty) {
            return const Text('No premium plans are configured.');
          }
          return Column(
              children: plans
                  .map((plan) => Card(
                        child: ListTile(
                          leading:
                              const Icon(Icons.workspace_premium, color: mint),
                          title: Text(plan['name'].toString()),
                          subtitle: Text(
                              '${plan['currency']} ${(plan['monthly_amount_minor'] as num) / 100} / month'),
                          trailing: const Text('Configure billing'),
                        ),
                      ))
                  .toList());
        },
      ),
      const SizedBox(height: 20),
      const Text('Your subscription',
          style: TextStyle(fontWeight: FontWeight.bold)),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: client
            .from('subscriptions')
            .select()
            .eq('user_id', userId)
            .limit(1),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox();
          if (snapshot.data!.isEmpty) {
            return const Card(
                child: ListTile(
                    title: Text('Free membership'),
                    subtitle: Text('No paid subscription is active.')));
          }
          final status = snapshot.data!.first['status'] ?? 'inactive';
          return Card(
              child: ListTile(
                  title: Text(status.toString()),
                  subtitle: const Text(
                      'Managed by the configured billing provider.')));
        },
      ),
    ]);
  }
}
