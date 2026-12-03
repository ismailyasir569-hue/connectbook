// ignore_for_file: prefer_const_constructors

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart' as flutter;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart' show AuthPage;
import 'supabase_config.dart';
import 'supabase_repository.dart';

const _page = Color(0xFF0C1530);
const _accent = Color(0xFF168BFF);
const _privacyPolicyUrl =
    'https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/privacy.html';
const _termsOfUseUrl =
    'https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/terms.html';
const _accountDeletionUrl =
    'https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/delete-account.html';
const communityRulesVersion = '2026-12-01';
const communityRulesConsentId = 'community_rules_2026-12-01';
const termsOfUseVersion = '2026-12-01';
const termsConsentId = 'terms_2026-12-01';

Future<void> _openPolicyPage(BuildContext context, String url) async {
  final opened = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the policy page.')),
    );
  }
}

class TermsAndPrivacyPage extends StatelessWidget {
  const TermsAndPrivacyPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Terms and privacy'),
        ),
        body: flutter.ListView(
          padding: EdgeInsets.all(20),
          children: [
            Text(
              'Terms of Use',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 12),
            Text(
              'By using ConnectBook, you agree to provide accurate account '
              'information, respect other users, follow the Community Rules, '
              'and use the app lawfully. You must not impersonate others, '
              'harass or threaten people, share sexual abuse or exploitative '
              'content, promote violence or illegal activity, post scams or '
              'spam, or infringe another person\'s rights.',
            ),
            SizedBox(height: 12),
            Text(
              'You retain rights to content you submit. You grant ConnectBook '
              'the limited permission needed to display and process that '
              'content to operate the service. We may remove content or restrict '
              'accounts that violate these terms or applicable law.',
            ),
            SizedBox(height: 12),
            Text(
              'Marketplace listings, jobs, live features, withdrawals, '
              'promotions, and monetization are available only where a clearly '
              'implemented and verified service exists. Do not send money or '
              'payment credentials inside the app.',
            ),
            SizedBox(height: 24),
            Text(
              'Privacy Notice',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 12),
            Text(
              'The current app uses Firebase Authentication and Cloud '
              'Firestore for core account and data flows. Supabase is '
              'configured for selected features, but migration is incomplete; '
              'the app is not yet a Supabase-only release.',
            ),
            SizedBox(height: 12),
            Text(
              'Withdrawal requests may include an amount, currency, mobile '
              'money network, and phone number. They create a pending review '
              'request only; they do not debit a wallet or send funds. Account '
              'deletion removes or anonymizes account data as implemented by '
              'the server-side deletion flow.',
            ),
            SizedBox(height: 12),
            Text(
              'Data may be retained or disclosed when required to protect '
              'users, enforce these terms, prevent fraud, or comply with law. '
              'The final retention schedule and hosted privacy policy are '
              'subject to release-owner and legal confirmation.',
            ),
            SizedBox(height: 24),
            Text(
              'Support and deletion',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 12),
            Text(
              'Privacy or account questions: supportconnectbook@gmail.com',
            ),
            SizedBox(height: 12),
            Text(
              'To request account deletion without app access, use the public '
              'account deletion page below. Supabase deletion uses a server-side '
              'function when Supabase is configured; the current Firebase flow '
              'remains the legacy fallback. Hosted deployment and verification '
              'are still required before release.',
            ),
            SizedBox(height: 12),
            Text(
              'Terms and Privacy Notice version: 2026-12-01',
              style: TextStyle(color: Color(0xFF9EADD6), fontSize: 12),
            ),
            SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => _openPolicyPage(context, _privacyPolicyUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Full privacy policy'),
                ),
                TextButton.icon(
                  onPressed: () => _openPolicyPage(context, _termsOfUseUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Full terms of use'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      _openPolicyPage(context, _accountDeletionUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Account deletion request'),
                ),
              ],
            ),
          ],
        ),
      );
}

Future<void> reportCommunityContent(
  BuildContext context, {
  required String targetType,
  required String targetId,
  String? targetUid,
  String? parentId,
}) async {
  final reporter = FirebaseAuth.instance.currentUser;
  if (reporter == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sign in to report content.')),
    );
    return;
  }
  if (targetId.trim().isEmpty) return;

  const reasons = {
    'spam': 'Spam or deceptive behavior',
    'harassment': 'Harassment or bullying',
    'hate_speech': 'Hate speech',
    'violence': 'Violence or threats',
    'sexual_content': 'Sexual or exploitative content',
    'scam': 'Scam or illegal activity',
    'other': 'Other policy concern',
  };
  final details = TextEditingController();
  var reason = 'spam';
  final submit = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text('Report $targetType'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: reason,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: reasons.entries
                  .map((entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value != null) setDialogState(() => reason = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: details,
              maxLines: 3,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Additional details (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Submit report'),
          ),
        ],
      ),
    ),
  );
  if (submit != true) {
    details.dispose();
    return;
  }

  final report = <String, dynamic>{
    'reporterUid': reporter.uid,
    'targetType': targetType,
    'targetId': targetId.trim(),
    'reason': reason,
    'details': details.text.trim(),
    'status': 'open',
    'createdAt': FieldValue.serverTimestamp(),
  };
  if (targetUid != null && targetUid.isNotEmpty) {
    report['targetUid'] = targetUid;
  }
  if (parentId != null && parentId.isNotEmpty) {
    report['parentId'] = parentId;
  }
  details.dispose();

  try {
    await FirebaseFirestore.instance.collection('reports').add(report);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Report submitted for review.')),
    );
  } on FirebaseException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.message ?? 'Could not submit report.')),
    );
  }
}

Future<void> blockCommunityUser(
  BuildContext context, {
  required String userId,
  String? displayName,
}) async {
  final currentUser = FirebaseAuth.instance.currentUser;
  if (currentUser == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sign in to block an account.')),
    );
    return;
  }
  if (userId.isEmpty || userId == currentUser.uid) return;

  final block = FirebaseFirestore.instance
      .collection('users')
      .doc(currentUser.uid)
      .collection('blocks')
      .doc(userId);
  try {
    if ((await block.get()).exists) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This account is already blocked.')),
        );
      }
      return;
    }
  } on FirebaseException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not check block list.')),
      );
    }
    return;
  }
  if (!context.mounted) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Block this account?'),
      content: Text(
        '${displayName?.isNotEmpty == true ? displayName : 'This account'} '
        'will not be able to start or continue direct chats with you.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    await block.set({
      'blockedUid': userId,
      'blockedAt': FieldValue.serverTimestamp(),
    });
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Account blocked.')),
    );
  } on FirebaseException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.message ?? 'Could not block account.')),
    );
  }
}

String _collection(String feature) => switch (feature) {
      'Marketplace' => 'marketplace',
      'Groups' => 'groups',
      'Jobs' => 'jobs',
      'Events' => 'events',
      'Live' => 'liveRooms',
      'Shorts' => 'shorts',
      _ => 'posts',
    };

IconData _icon(String feature) => switch (feature) {
      'Marketplace' => Icons.storefront,
      'Groups' => Icons.groups,
      'Jobs' => Icons.work,
      'Events' => Icons.event,
      'Live' => Icons.sensors,
      'Shorts' => Icons.play_circle,
      _ => Icons.explore,
    };

class DataHubPage extends StatelessWidget {
  const DataHubPage({super.key, required this.feature});
  final String feature;

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: Text(feature),
        actions: [
          if (user != null)
            IconButton(
              onPressed: () => _create(context),
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: user == null
          ? Center(
              child: FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AuthPage()),
                ),
                child: const Text('Sign in to continue'),
              ),
            )
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection(_collection(feature))
                  .orderBy('createdAt', descending: true)
                  .limit(50)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load items. Check Firebase rules.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_icon(feature), color: _accent, size: 54),
                        const SizedBox(height: 12),
                        Text('Nothing in $feature yet'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _create(context),
                          icon: const Icon(Icons.add),
                          label: Text('Create in $feature'),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: snapshot.data!.docs.length,
                  itemBuilder: (context, index) =>
                      _itemCard(context, snapshot.data!.docs[index]),
                );
              },
            ),
      floatingActionButton: user == null
          ? null
          : FloatingActionButton(
              onPressed: () => _create(context),
              backgroundColor: const Color(0xFF7616F5),
              child: const Icon(Icons.add),
            ),
    );
  }

  Widget _itemCard(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final title = (data['title'] ?? data['authorName'] ?? feature).toString();
    final details = (data['description'] ?? data['text'] ?? '').toString();
    final meta = switch (feature) {
      'Marketplace' => '₵${data['price'] ?? ''}  ${data['location'] ?? ''}',
      'Jobs' => '${data['company'] ?? ''}  ${data['location'] ?? ''}',
      'Events' => '${data['date'] ?? ''}  ${data['location'] ?? ''}',
      'Groups' => '${(data['members'] as List?)?.length ?? 0} members',
      'Live' => 'Live room · ${data['status'] ?? 'scheduled'}',
      _ => 'By ${data['authorName'] ?? 'ConnectBook member'}',
    };
    return Card(
      color: _page,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_icon(feature), color: _accent),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              meta,
              style: const TextStyle(color: Color(0xFF9EADD6), fontSize: 12),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(details, maxLines: 5, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: _actions(context, document, data)),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Map<String, dynamic> data,
  ) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    if (feature == 'Groups') {
      return [
        OutlinedButton(
          onPressed: () => doc.reference.update({
            'members': FieldValue.arrayUnion([uid]),
          }),
          child: const Text('Join group'),
        ),
      ];
    }
    if (feature == 'Events') {
      return [
        OutlinedButton(
          onPressed: () => doc.reference.update({
            'attendees': FieldValue.arrayUnion([uid]),
          }),
          child: const Text('RSVP'),
        ),
      ];
    }
    if (feature == 'Jobs') {
      return [
        OutlinedButton(
          onPressed: () async {
            await doc.reference.collection('applications').doc(uid).set({
              'uid': uid,
              'createdAt': FieldValue.serverTimestamp(),
            });
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Application submitted.')),
              );
            }
          },
          child: const Text('Apply'),
        ),
      ];
    }
    if (feature == 'Live') {
      return [
        OutlinedButton(
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Live video needs a streaming provider.'),
            ),
          ),
          child: const Text('Open room'),
        ),
      ];
    }
    if (feature == 'Marketplace') {
      return [
        OutlinedButton(
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Contact ${data['authorName'] ?? 'the seller'} in Messages.',
              ),
            ),
          ),
          child: const Text('Contact seller'),
        ),
      ];
    }
    return [
      OutlinedButton(
        onPressed: () => _comment(context, doc),
        child: const Text('Comment'),
      ),
    ];
  }

  Future<void> _create(BuildContext context) async {
    final title = TextEditingController();
    final description = TextEditingController();
    final field1 = TextEditingController();
    final field2 = TextEditingController();
    final labels = switch (feature) {
      'Marketplace' => ['Price (GHS)', 'Location'],
      'Jobs' => ['Company', 'Location'],
      'Events' => ['Date and time', 'Location'],
      'Shorts' => ['Video URL (optional)'],
      'Live' => ['Topic'],
      _ => <String>[],
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _page,
        title: Text('Create $feature'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: InputDecoration(
                  labelText: feature == 'Groups' ? 'Group name' : 'Title',
                ),
              ),
              if (labels.isNotEmpty) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: field1,
                  keyboardType: feature == 'Marketplace'
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(labelText: labels[0]),
                ),
              ],
              if (labels.length > 1) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: field2,
                  decoration: InputDecoration(labelText: labels[1]),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (saved != true || title.text.trim().isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final value = <String, dynamic>{
      'title': title.text.trim(),
      'description': description.text.trim(),
      'authorId': user.uid,
      'authorName': user.displayName ?? 'ConnectBook member',
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (feature == 'Marketplace') {
      value['price'] = double.tryParse(field1.text) ?? 0;
      value['location'] = field2.text.trim();
    }
    if (feature == 'Jobs') {
      value['company'] = field1.text.trim();
      value['location'] = field2.text.trim();
    }
    if (feature == 'Events') {
      value['date'] = field1.text.trim();
      value['location'] = field2.text.trim();
      value['attendees'] = <String>[];
    }
    if (feature == 'Groups') value['members'] = [user.uid];
    if (feature == 'Live') value['status'] = 'scheduled';
    if (feature == 'Shorts') value['videoUrl'] = field1.text.trim();
    try {
      await FirebaseFirestore.instance
          .collection(_collection(feature))
          .add(value);
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.code == 'permission-denied'
                  ? 'Accept the Community Rules in Profile > Safety Center before publishing.'
                  : error.message ?? 'Publish failed.',
            ),
          ),
        );
      }
    }
  }

  void _comment(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final comment = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          MediaQuery.of(ctx).viewInsets.bottom + 18,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: comment,
              decoration: const InputDecoration(hintText: 'Write a comment'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () async {
                final user = FirebaseAuth.instance.currentUser!;
                if (comment.text.trim().isNotEmpty) {
                  await doc.reference.collection('comments').add({
                    'authorId': user.uid,
                    'text': comment.text.trim(),
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
  }
}

class FriendsPage extends StatelessWidget {
  const FriendsPage({super.key});
  @override
  Widget build(BuildContext context) {
    if (isSupabaseConfigured && supabaseClient?.auth.currentUser != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Friends')),
        body: const _SupabaseFriendsBody(),
      );
    }
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: user == null
          ? _signIn(context)
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .limit(60)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load members.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final friends =
                    snapshot.data!.docs.where((d) => d.id != user.uid).toList();
                if (friends.isEmpty) {
                  return const Center(
                    child: Text('Invite friends to ConnectBook'),
                  );
                }
                return ListView(
                  children: friends
                      .map(
                        (friend) => ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person),
                          ),
                          title: Text(friend.data()['displayName'] ?? 'Member'),
                          trailing: IconButton(
                            icon: const Icon(Icons.message_outlined),
                            onPressed: () => _chat(
                              context,
                              user.uid,
                              friend.id,
                              friend.data()['displayName'] ?? 'Messages',
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
    );
  }
}

class _SupabaseFriendsBody extends StatefulWidget {
  const _SupabaseFriendsBody();

  @override
  State<_SupabaseFriendsBody> createState() => _SupabaseFriendsBodyState();
}

class _SupabaseFriendsBodyState extends State<_SupabaseFriendsBody> {
  final Set<String> _following = {};
  late final Future<List<Map<String, dynamic>>> _profiles;

  @override
  void initState() {
    super.initState();
    _profiles = SupabaseSocialRepository(supabaseClient!).getProfileDirectory();
  }

  Future<void> _toggleFollow(String userId) async {
    final repository = SupabaseSocialRepository(supabaseClient!);
    try {
      if (_following.contains(userId)) {
        await repository.unfollow(userId);
        setState(() => _following.remove(userId));
      } else {
        await repository.follow(userId);
        setState(() => _following.add(userId));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _profiles,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load Supabase profiles.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final profiles = snapshot.data!;
          if (profiles.isEmpty) {
            return const Center(
              child: Text('Invite friends to ConnectBook'),
            );
          }
          return ListView(
            children: profiles.map((profile) {
              final userId = profile['id'].toString();
              final isFollowing = _following.contains(userId);
              final name = profile['display_name']?.toString() ??
                  profile['username']?.toString() ??
                  'Member';
              return ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.person),
                ),
                title: Text(name),
                subtitle: Text(profile['bio']?.toString() ?? ''),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      onPressed: () => _toggleFollow(userId),
                      child: Text(isFollowing ? 'Unfollow' : 'Follow'),
                    ),
                    IconButton(
                      tooltip: 'Message',
                      onPressed: () async {
                        try {
                          final chatId = await SupabaseMessagingRepository(
                            supabaseClient!,
                          ).getOrCreateDirectChat(userId);
                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SupabaseChatPage(
                                chatId: chatId,
                                title: name,
                              ),
                            ),
                          );
                        } catch (error) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(error.toString())),
                          );
                        }
                      },
                      icon: const Icon(Icons.chat_bubble_outline),
                    ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      );
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final query = TextEditingController();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Find people')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: query,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search by name',
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .limit(60)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final uid = FirebaseAuth.instance.currentUser?.uid;
                  final users = snapshot.data!.docs
                      .where(
                        (d) =>
                            d.id != uid &&
                            (d.data()['displayName'] ?? '')
                                .toString()
                                .toLowerCase()
                                .contains(query.text.toLowerCase()),
                      )
                      .toList();
                  return ListView(
                    children: users
                        .map(
                          (person) => ListTile(
                            leading:
                                const CircleAvatar(child: Icon(Icons.person)),
                            title:
                                Text(person.data()['displayName'] ?? 'Member'),
                            trailing: IconButton(
                              icon: const Icon(Icons.chat_bubble_outline),
                              onPressed: uid == null
                                  ? null
                                  : () => _chat(
                                        context,
                                        uid,
                                        person.id,
                                        person.data()['displayName'] ??
                                            'Messages',
                                      ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ),
          ],
        ),
      );
}

class MessagesPage extends StatelessWidget {
  const MessagesPage({super.key});
  @override
  Widget build(BuildContext context) {
    if (isSupabaseConfigured && supabaseClient?.auth.currentUser != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Messages')),
        body: const _SupabaseMessagesBody(),
      );
    }
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: user == null
          ? _signIn(context)
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .where('participants', arrayContains: user.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Messages could not load. Check Firestore rules.',
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No conversations yet'),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SearchPage(),
                            ),
                          ),
                          child: const Text('Find people'),
                        ),
                      ],
                    ),
                  );
                }
                return ListView(
                  children: snapshot.data!.docs
                      .map(
                        (chat) => ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person),
                          ),
                          title: Text(
                            chat.data()['lastMessage'] ?? 'Conversation',
                          ),
                          subtitle: Text(
                            'Conversation ${chat.id.substring(0, chat.id.length > 8 ? 8 : chat.id.length)}',
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatPage(chatId: chat.id),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
    );
  }
}

class _SupabaseMessagesBody extends StatelessWidget {
  const _SupabaseMessagesBody();

  @override
  Widget build(BuildContext context) {
    final repository = SupabaseMessagingRepository(supabaseClient!);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: repository.getChats(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Messages could not load. Check Supabase RLS.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final chats = snapshot.data!;
        if (chats.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No conversations yet'),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SearchPage(),
                    ),
                  ),
                  child: const Text('Find people'),
                ),
              ],
            ),
          );
        }
        return ListView(
          children: chats.map((row) {
            final chatId = row['chat_id'].toString();
            final chat = row['chats'] as Map<String, dynamic>?;
            final title = chat?['title']?.toString() ??
                'Conversation ${chatId.substring(0, chatId.length > 8 ? 8 : chatId.length)}';
            return ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.person),
              ),
              title: Text(title),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SupabaseChatPage(
                    chatId: chatId,
                    title: title,
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class SupabaseChatPage extends StatefulWidget {
  const SupabaseChatPage({
    super.key,
    required this.chatId,
    this.title = 'Messages',
  });

  final String chatId;
  final String title;

  @override
  State<SupabaseChatPage> createState() => _SupabaseChatPageState();
}

class _SupabaseChatPageState extends State<SupabaseChatPage> {
  final message = TextEditingController();

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    try {
      await SupabaseMessagingRepository(supabaseClient!).sendMessage(
        chatId: widget.chatId,
        text: message.text,
      );
      message.clear();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = SupabaseMessagingRepository(supabaseClient!);
    final currentUserId = supabaseClient!.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: repository.watchMessages(widget.chatId),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Messages could not load.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.all(14),
                  children: snapshot.data!.map((row) {
                    final own = row['sender_id'] == currentUserId;
                    return Align(
                      alignment:
                          own ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(12),
                        constraints: const BoxConstraints(maxWidth: 280),
                        decoration: BoxDecoration(
                          color: own ? const Color(0xFF7616F5) : _page,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(row['text']?.toString() ?? ''),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: message,
                      decoration: const InputDecoration(hintText: 'Message'),
                    ),
                  ),
                  IconButton(
                    onPressed: _send,
                    icon: const Icon(
                      Icons.send,
                      color: _accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _chat(
  BuildContext context,
  String uid,
  String other,
  String name,
) async {
  final participants = [uid, other]..sort();
  final id = participants.join('_');
  try {
    await FirebaseFirestore.instance.collection('chats').doc(id).set({
      'participants': participants,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(chatId: id, title: name),
        ),
      );
    }
  } on FirebaseException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error.code == 'permission-denied'
              ? 'Accept the Community Rules and check that neither account has blocked the other.'
              : error.message ?? 'Could not open this conversation.',
        ),
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.chatId, this.title = 'Messages'});
  final String chatId;
  final String title;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final message = TextEditingController();

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('chats')
                    .doc(widget.chatId)
                    .collection('messages')
                    .orderBy('createdAt')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text('This conversation could not be loaded.'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final uid = FirebaseAuth.instance.currentUser?.uid;
                  return ListView(
                    padding: const EdgeInsets.all(14),
                    children: snapshot.data!.docs.map((doc) {
                      final own = doc.data()['authorId'] == uid;
                      return Align(
                        alignment:
                            own ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(12),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                            color: own ? const Color(0xFF7616F5) : _page,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(doc.data()['text'] ?? ''),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .doc(widget.chatId)
                  .snapshots(),
              builder: (context, chatSnapshot) {
                if (chatSnapshot.data?.data()?['status'] == 'archived') {
                  return const SafeArea(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'This conversation is archived because an account was deleted. New messages are disabled.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: message,
                            decoration:
                                const InputDecoration(hintText: 'Message'),
                          ),
                        ),
                        IconButton(
                          onPressed: _send,
                          icon: const Icon(Icons.send, color: _accent),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      );
  Future<void> _send() async {
    final user = FirebaseAuth.instance.currentUser;
    final text = message.text.trim();
    if (user == null || text.isEmpty) return;
    final ref =
        FirebaseFirestore.instance.collection('chats').doc(widget.chatId);
    try {
      await ref.collection('messages').add({
        'authorId': user.uid,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await ref.update({
        'lastMessage': text,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      message.clear();
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.code == 'permission-denied'
                ? 'Message not sent. Check Community Rules, block status, or whether the conversation is archived.'
                : error.message ?? 'Message could not be sent.',
          ),
        ),
      );
    }
  }
}

class CommunityRulesPage extends StatefulWidget {
  const CommunityRulesPage({super.key});

  @override
  State<CommunityRulesPage> createState() => _CommunityRulesPageState();
}

class _CommunityRulesPageState extends State<CommunityRulesPage> {
  bool _saving = false;

  Future<void> _accept(String uid) async {
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('consents')
          .doc(communityRulesConsentId)
          .set({
        'version': communityRulesVersion,
        'acceptedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(error.message ?? 'Could not save acceptance.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Community Rules')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Help keep ConnectBook welcoming and safe.',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          const _RuleItem(
            title: 'Treat people with respect',
            detail:
                'Do not harass, bully, threaten, target, or impersonate other people.',
          ),
          const _RuleItem(
            title: 'Do not post harmful or illegal content',
            detail:
                'Hate, exploitation, sexual abuse, violence, scams, spam, and illegal goods are not allowed.',
          ),
          const _RuleItem(
            title: 'Share responsibly',
            detail:
                'Only post content you have permission to share. Do not expose someone else’s private information.',
          ),
          const _RuleItem(
            title: 'Use safety tools',
            detail:
                'Report content or accounts that break these rules. Blocking prevents direct chats in either direction.',
          ),
          const _RuleItem(
            title: 'Moderation',
            detail:
                'Trusted moderators may review reports, remove reported posts or comments, and restrict community posting.',
          ),
          const SizedBox(height: 12),
          if (user == null)
            const Text('Sign in before accepting the Community Rules.')
          else
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .collection('consents')
                  .doc(communityRulesConsentId)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('Could not check acceptance: ${snapshot.error}');
                }
                final accepted = snapshot.data?.exists == true &&
                    snapshot.data?.data()?['version'] == communityRulesVersion;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      accepted
                          ? 'You accepted version $communityRulesVersion.'
                          : 'Accept these rules before creating community content.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed:
                          accepted || _saving ? null : () => _accept(user.uid),
                      child: Text(
                        _saving
                            ? 'Saving…'
                            : accepted
                                ? 'Accepted'
                                : 'I agree to the Community Rules',
                      ),
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          const Text(
            'These Community Rules are not the complete ConnectBook Terms of Use or privacy policy. Those documents still require owner and legal review before release.',
            style: TextStyle(color: Colors.amber, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RuleItem extends StatelessWidget {
  const _RuleItem({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.verified_user_outlined, color: _accent),
          title: Text(title),
          subtitle: Text(detail),
        ),
      );
}

class CommunitySafetyPage extends StatelessWidget {
  const CommunitySafetyPage({super.key});

  Future<void> _unblock(
    BuildContext context,
    String uid,
    String blockedUid,
  ) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('blocks')
          .doc(blockedUid)
          .delete();
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not unblock account.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Safety Center')),
      body: user == null
          ? _signIn(context)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.rule_outlined, color: _accent),
                    title: const Text('Community Rules'),
                    subtitle: const Text(
                      'Review or accept the rules for creating community content.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CommunityRulesPage(),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 24, 8, 8),
                  child: Text(
                    'Blocked accounts',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                ),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(user.uid)
                      .collection('blocks')
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text(
                          'Could not load blocked accounts: ${snapshot.error}');
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.data!.docs.isEmpty) {
                      return const ListTile(
                        leading: Icon(Icons.check_circle_outline),
                        title: Text('No blocked accounts'),
                      );
                    }
                    return Column(
                      children: snapshot.data!.docs.map((block) {
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.block, color: _accent),
                            title: Text('Account ${block.id}'),
                            trailing: TextButton(
                              onPressed: () =>
                                  _unblock(context, user.uid, block.id),
                              child: const Text('Unblock'),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _deleteAccount() async {
    if (isSupabaseConfigured) {
      final supabaseUser = supabaseClient?.auth.currentUser;
      if (supabaseUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Sign in with an email/password account to continue.'),
          ),
        );
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete your account?'),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This permanently deletes your Supabase sign-in and account data. This action cannot be undone.',
                ),
                SizedBox(height: 12),
                Text(
                  'Your password is required before deletion is requested.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              child: const Text('Delete permanently'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      if (_password.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your password to continue.')),
        );
        return;
      }

      setState(() => _busy = true);
      try {
        await SupabaseAccountDeletionRepository(supabaseClient!)
            .deleteCurrentAccount(_password.text);
        await supabaseClient!.auth.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your account deletion was completed.')),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      } on AuthException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account deletion could not be completed.'),
          ),
        );
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in with an email/password account to continue.'),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete your account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your sign-in, profile, wallet, reports, messages you sent, marketplace/live listings, jobs, and job applications (including applications submitted to jobs you created). Messages from other people remain in an archived conversation. Posts, comments, Shorts, groups, and events are retained without your account identity; your group memberships and event attendance are removed.',
              ),
              const SizedBox(height: 12),
              const Text(
                'A minimal withdrawal record (amount, currency, network, status, and date) is retained without your account ID or phone number. Its legal retention period has not yet been determined.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm your password',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
            ),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your password to continue.')),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: user.email!,
          password: _password.text,
        ),
      );
      await FirebaseFunctions.instance.httpsCallable('deleteAccount').call();
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your account has been deleted.')),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'Could not verify your password.'),
        ),
      );
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.code == 'failed-precondition'
                ? 'Sign in again and retry account deletion.'
                : error.message ?? 'Account deletion could not be completed.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(
            Icons.delete_forever_outlined,
            color: Colors.redAccent,
            size: 56,
          ),
          const SizedBox(height: 16),
          const Text(
            'Account deletion is permanent.',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Review the deletion and retention details before continuing. You will be asked to confirm your password.',
          ),
          if (isSupabaseConfigured) ...[
            const SizedBox(height: 16),
            const Text(
              'Supabase deletion is used for this account. The server will remove the authenticated Supabase account and dependent account data.',
              style: TextStyle(color: Colors.amber),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy || user == null || isSupabaseConfigured
                ? null
                : _deleteAccount,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
            ),
            child: Text(_busy ? 'Deleting account…' : 'Review and delete'),
          ),
        ],
      ),
    );
  }
}

class FirebaseModerationPage extends StatefulWidget {
  const FirebaseModerationPage({super.key});

  @override
  State<FirebaseModerationPage> createState() => _FirebaseModerationPageState();
}

class _FirebaseModerationPageState extends State<FirebaseModerationPage> {
  late final Future<bool> _moderatorAccess = _hasModeratorAccess();

  Future<bool> _hasModeratorAccess() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final token = await user.getIdTokenResult(true);
    final claims = token.claims ?? const <String, dynamic>{};
    return claims['moderator'] == true || claims['admin'] == true;
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _setReportStatus(
    QueryDocumentSnapshot<Map<String, dynamic>> report,
    String status,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await report.reference.update({
        'status': status,
        'reviewedBy': user.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
        'moderationNote': 'Status updated to $status.',
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not update report.')),
      );
    }
  }

  Future<void> _removeReportedContent(
    QueryDocumentSnapshot<Map<String, dynamic>> report,
  ) async {
    final data = report.data();
    final type = data['targetType'];
    final targetId = data['targetId'];
    if (targetId is! String) return;
    final confirmed = await _confirm(
      'Remove reported content?',
      'This action cannot be undone.',
    );
    if (!confirmed) return;

    try {
      if (type == 'post') {
        await FirebaseFirestore.instance
            .collection('posts')
            .doc(targetId)
            .delete();
      } else if (type == 'comment' && data['parentId'] is String) {
        await FirebaseFirestore.instance
            .collection('posts')
            .doc(data['parentId'] as String)
            .collection('comments')
            .doc(targetId)
            .delete();
      } else {
        return;
      }
      await _setReportStatus(report, 'resolved');
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not remove content.')),
      );
    }
  }

  Future<void> _restrictUser(
    QueryDocumentSnapshot<Map<String, dynamic>> report,
  ) async {
    final targetUid = report.data()['targetUid'];
    final moderator = FirebaseAuth.instance.currentUser;
    if (targetUid is! String || targetUid.isEmpty || moderator == null) return;
    final confirmed = await _confirm(
      'Restrict community posting?',
      'This blocks new Firestore community content and chats. It does not disable Firebase sign-in.',
    );
    if (!confirmed) return;
    try {
      await FirebaseFirestore.instance
          .collection('userModeration')
          .doc(targetUid)
          .set({
        'status': 'suspended',
        'reason': report.data()['reason']?.toString() ?? 'Policy violation',
        'moderatedBy': moderator.uid,
        'moderatedAt': FieldValue.serverTimestamp(),
      });
      await _setReportStatus(report, 'resolved');
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not restrict account.')),
      );
    }
  }

  Widget _reportCard(
    QueryDocumentSnapshot<Map<String, dynamic>> report,
  ) {
    final data = report.data();
    final type = data['targetType']?.toString() ?? 'content';
    final targetId = data['targetId']?.toString() ?? '';
    final status = data['status']?.toString() ?? 'open';
    final targetReference = switch (type) {
      'post' => FirebaseFirestore.instance.collection('posts').doc(targetId),
      'comment' when data['parentId'] is String => FirebaseFirestore.instance
          .collection('posts')
          .doc(data['parentId'] as String)
          .collection('comments')
          .doc(targetId),
      'marketplace' =>
        FirebaseFirestore.instance.collection('marketplace').doc(targetId),
      'group' => FirebaseFirestore.instance.collection('groups').doc(targetId),
      'event' => FirebaseFirestore.instance.collection('events').doc(targetId),
      'job' => FirebaseFirestore.instance.collection('jobs').doc(targetId),
      _ => null,
    };
    final canRemove =
        type == 'post' || (type == 'comment' && data['parentId'] is String);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${data['reason'] ?? 'Report'} · $type',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text('Target: $targetId · Status: $status'),
            if (targetReference != null)
              FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: targetReference.get(),
                builder: (context, target) {
                  if (target.hasError) {
                    return const Text('Reported content could not be loaded.');
                  }
                  if (!target.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    );
                  }
                  if (!target.data!.exists) {
                    return const Text('Reported content no longer exists.');
                  }
                  final content = target.data!.data() ?? const {};
                  final snippet = content['text'] ??
                      content['description'] ??
                      content['title'] ??
                      'Content is available for review.';
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(snippet.toString()),
                  );
                },
              ),
            if (data['details']?.toString().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(data['details'].toString()),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                if (status == 'open')
                  TextButton(
                    onPressed: () => _setReportStatus(report, 'reviewing'),
                    child: const Text('Mark reviewing'),
                  ),
                if (canRemove)
                  TextButton(
                    onPressed: () => _removeReportedContent(report),
                    child: const Text('Remove content'),
                  ),
                if (data['targetUid'] is String)
                  TextButton(
                    onPressed: () => _restrictUser(report),
                    child: const Text('Restrict posting'),
                  ),
                TextButton(
                  onPressed: () => _setReportStatus(report, 'dismissed'),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Firebase moderation')),
        body: FutureBuilder<bool>(
          future: _moderatorAccess,
          builder: (context, access) {
            if (access.hasError) {
              return Center(
                child:
                    Text('Could not verify moderator access: ${access.error}'),
              );
            }
            if (!access.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!access.data!) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'This queue is limited to accounts with trusted Firebase moderator or admin claims.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('reports')
                  .where('status', whereIn: const ['open', 'reviewing'])
                  .limit(100)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load reports: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text('No reports to review.'));
                }
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: snapshot.data!.docs.map(_reportCard).toList(),
                );
              },
            );
          },
        ),
      );
}

Widget _signIn(BuildContext context) => Center(
      child: FilledButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AuthPage()),
        ),
        child: const Text('Sign in to continue'),
      ),
    );
