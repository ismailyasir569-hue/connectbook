import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'admin_dashboard.dart';
import 'firebase_options.dart';
import 'data_pages.dart';
import 'supabase_config.dart';
import 'supabase_repository.dart';
import 'business_features.dart';

const ink = Color(0xFF050814);
const panel = Color(0xFF0C1530);
const panel2 = Color(0xFF121D40);
const blue = Color(0xFF168BFF);
const purple = Color(0xFF7616F5);
const mint = Color(0xFF00D782);
const white = Color(0xFFF5F6FF);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (DefaultFirebaseOptions.isConfigured) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await initializeSupabase();
  runApp(const ConnectBookApp());
}

class ConnectBookApp extends StatelessWidget {
  const ConnectBookApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ConnectBook',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: ink,
          colorScheme: const ColorScheme.dark(primary: blue, surface: panel),
          fontFamily: 'Roboto',
          useMaterial3: true,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: panel2,
            hintStyle: const TextStyle(color: Color(0xFF9EADD6)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        home: const AppShell(),
      );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int tab = 0;
  final List<String> titles = [
    'Home',
    'Friends',
    'Create',
    'Messages',
    'Profile',
  ];
  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomePage(),
      const FriendsPage(),
      const CreatePage(),
      const MessagesPage(),
      const ProfilePage(),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: tab, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        height: 70,
        backgroundColor: const Color(0xFF070D22),
        indicatorColor: Colors.transparent,
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            label: 'Friends',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle, color: Color(0xFFE000FF), size: 38),
            label: 'Create',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            label: 'Messages',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  static const destinations = [
    ('Home', Icons.home_rounded, Color(0xFF6415F5)),
    ('Shorts', Icons.play_arrow_rounded, Color(0xFFE50070)),
    ('Marketplace', Icons.storefront_rounded, Color(0xFF075ADE)),
    ('Groups', Icons.groups_rounded, Color(0xFF00A75A)),
    ('Jobs', Icons.work_rounded, Color(0xFFFF8500)),
    ('Live', Icons.sensors_rounded, Color(0xFFEB123A)),
    ('Events', Icons.calendar_month_rounded, Color(0xFF5100E9)),
    ('More', Icons.grid_view_rounded, Color(0xFF25345D)),
  ];
  @override
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
            sliver: SliverList.list(
              children: [
                const Header(),
                const SizedBox(height: 20),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: destinations.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final d = destinations[i];
                      return InkWell(
                        onTap: () => openFeature(context, d.$1),
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox(
                          width: 78,
                          child: Column(
                            children: [
                              Expanded(
                                child: Container(
                                  width: 78,
                                  decoration: BoxDecoration(
                                    color: d.$3.withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: d.$3.withValues(alpha: .7),
                                    ),
                                  ),
                                  child: Icon(
                                    d.$2,
                                    color: d.$3 == const Color(0xFF25345D)
                                        ? const Color(0xFFB8C5F3)
                                        : d.$3,
                                    size: 32,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                d.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, box) {
                    if (box.maxWidth < 760) {
                      return const Column(
                        children: [
                          StoryStrip(),
                          SizedBox(height: 14),
                          WalletCard(),
                          SizedBox(height: 14),
                          Composer(),
                          SizedBox(height: 14),
                          TrendingCard(),
                          FeedList(),
                        ],
                      );
                    }
                    return const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 7,
                          child: Column(
                            children: [
                              StoryStrip(),
                              SizedBox(height: 14),
                              Composer(),
                              SizedBox(height: 14),
                              FeedList(),
                            ],
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          flex: 3,
                          child: Column(
                            children: [
                              WalletCard(),
                              SizedBox(height: 14),
                              TrendingCard(),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      );
}

class ConnectBookLogo extends StatelessWidget {
  const ConnectBookLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF168BFF), Color(0xFF6121E8), Color(0xFF32117F)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x403D63FF),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _ConnectBookLogoPainter(),
          child: const SizedBox.expand(),
        ),
      );
}

class _ConnectBookLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 108, size.height / 108);

    final bubble = Path()
      ..moveTo(28, 20)
      ..lineTo(80, 20)
      ..cubicTo(87, 20, 93, 26, 93, 33)
      ..lineTo(93, 59)
      ..cubicTo(93, 66, 87, 72, 80, 72)
      ..lineTo(52, 72)
      ..lineTo(37, 87)
      ..lineTo(37, 72)
      ..lineTo(28, 72)
      ..cubicTo(21, 72, 15, 66, 15, 59)
      ..lineTo(15, 33)
      ..cubicTo(15, 26, 21, 20, 28, 20)
      ..close();
    canvas.drawPath(bubble, Paint()..color = const Color(0xFFF7FBFF));

    final peopleBlue = Paint()..color = const Color(0xFF168BFF);
    final peoplePurple = Paint()..color = const Color(0xFF6121E8);
    final sidePeople = Path()
      ..moveTo(23, 64)
      ..cubicTo(23, 56, 28, 52, 35, 52)
      ..cubicTo(42, 52, 47, 56, 47, 64)
      ..lineTo(47, 66)
      ..lineTo(23, 66)
      ..close()
      ..moveTo(61, 64)
      ..cubicTo(61, 56, 66, 52, 73, 52)
      ..cubicTo(80, 52, 85, 56, 85, 64)
      ..lineTo(85, 66)
      ..lineTo(61, 66)
      ..close();
    final centerPerson = Path()
      ..moveTo(39, 65)
      ..cubicTo(39, 54, 45, 48, 54, 48)
      ..cubicTo(63, 48, 69, 54, 69, 65)
      ..lineTo(69, 67)
      ..lineTo(39, 67)
      ..close();
    canvas.drawPath(sidePeople, peopleBlue);
    canvas.drawPath(centerPerson, peoplePurple);

    for (final person in const [
      (Offset(35, 44), 5.5, Color(0xFF168BFF)),
      (Offset(73, 44), 5.5, Color(0xFF168BFF)),
      (Offset(54, 39), 6.5, Color(0xFF6121E8)),
    ]) {
      canvas.drawCircle(person.$1, person.$2, Paint()..color = person.$3);
    }

    final typingDot = Paint()..color = const Color(0xFF00BFA5);
    canvas.drawCircle(const Offset(48, 29), 1.7, typingDot);
    canvas.drawCircle(const Offset(54, 29), 1.7, typingDot);
    canvas.drawCircle(const Offset(60, 29), 1.7, typingDot);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class Header extends StatelessWidget {
  const Header({super.key});
  @override
  Widget build(BuildContext context) => Row(
        children: [
          const ConnectBookLogo(),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ConnectBook',
                  style: TextStyle(
                    fontSize: 22,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Connect  •  Share  •  Learn  •  Earn  ♛',
                  style: TextStyle(color: Color(0xFFB8C8F3), fontSize: 10.5),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => openFeature(context, 'Search'),
            icon: const Icon(Icons.search_rounded, size: 27),
          ),
          Stack(
            children: [
              IconButton(
                onPressed: () => openFeature(context, 'Notifications'),
                icon: const Icon(Icons.notifications_none_rounded, size: 26),
              ),
              Positioned(right: 3, top: 2, child: _badge('5')),
            ],
          ),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfilePage()),
            ),
            child: const CircleAvatar(
              radius: 19,
              backgroundImage: NetworkImage(
                'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=120',
              ),
            ),
          ),
        ],
      );
}

Widget _badge(String text) => Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: Color(0xFFFF1645),
        shape: BoxShape.circle,
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
      ),
    );

class StoryStrip extends StatelessWidget {
  const StoryStrip({super.key});
  static const items = [
    (
      'Your Story',
      'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=300',
    ),
    (
      'Travel',
      'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=300',
    ),
    (
      'Food',
      'https://images.unsplash.com/photo-1565299624946-b28f40a0ae38?w=300',
    ),
    (
      'Tech',
      'https://images.unsplash.com/photo-1498050108023-c5249f4df085?w=300',
    ),
  ];
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 166,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _story(
              context,
              'Add Story',
              'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=300',
              add: true,
            ),
            ...items.map((s) => _story(context, s.$1, s.$2)),
          ],
        ),
      );
  Widget _story(
    BuildContext context,
    String title,
    String url, {
    bool add = false,
  }) =>
      GestureDetector(
        onTap: () => add
            ? openFeature(context, 'Add Story')
            : openFeature(context, '$title Story'),
        child: Container(
          width: 105,
          margin: const EdgeInsets.only(right: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: add ? blue : purple, width: 1.5),
            image: DecorationImage(image: NetworkImage(url), fit: BoxFit.cover),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: .78),
                    ],
                  ),
                ),
              ),
              if (add)
                Center(
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: purple,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add, color: white),
                  ),
                ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class WalletCard extends StatelessWidget {
  const WalletCard({super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WalletPage()),
        ),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFF091642), Color(0xFF4710D9), Color(0xFF241070)],
            ),
            border: Border.all(color: const Color(0xFF755CFF)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your ConnectBook Wallet',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Balance',
                      style: TextStyle(color: Color(0xFFDAE3FF)),
                    ),
                    const WalletBalance(
                      style: TextStyle(
                        fontSize: 29,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: FilledButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const WalletPage()),
                        ),
                        icon: const Icon(Icons.arrow_forward, size: 17),
                        label: const Text('Withdraw'),
                        style: FilledButton.styleFrom(
                          backgroundColor: mint,
                          foregroundColor: ink,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(
                Icons.account_balance_wallet_rounded,
                color: Color(0xFFFFC629),
                size: 62,
              ),
            ],
          ),
        ),
      );
}

Stream<DocumentSnapshot<Map<String, dynamic>>>? _walletStream() {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return null;
  return FirebaseFirestore.instance
      .collection('wallets')
      .doc(user.uid)
      .snapshots();
}

class WalletBalance extends StatelessWidget {
  const WalletBalance({super.key, required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _walletStream(),
        builder: (context, snapshot) {
          final balance = snapshot.data?.data()?['balance'];
          return Text(
            !snapshot.hasError && balance is num
                ? '₵${balance.toStringAsFixed(2)}'
                : 'Balance unavailable',
            style: style,
          );
        },
      );
}

class Composer extends StatelessWidget {
  const Composer({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF233665)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundImage: NetworkImage(
                    'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=100',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CreatePage()),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: panel2,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: const Text(
                        "What's on your mind?",
                        style:
                            TextStyle(color: Color(0xFFB9C7F4), fontSize: 15),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22, color: Color(0xFF25345D)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _action(context, Icons.image_rounded, 'Photo', mint),
                _action(
                  context,
                  Icons.video_camera_back_rounded,
                  'Video',
                  const Color(0xFFFF168E),
                ),
                _action(
                  context,
                  Icons.sensors_rounded,
                  'Live',
                  const Color(0xFFFF2450),
                ),
                _action(
                  context,
                  Icons.poll_rounded,
                  'Poll',
                  const Color(0xFFFFA800),
                ),
              ],
            ),
          ],
        ),
      );
  Widget _action(
    BuildContext context,
    IconData icon,
    String title,
    Color color,
  ) =>
      InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreatePage()),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 5),
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
}

class TrendingCard extends StatelessWidget {
  const TrendingCard({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF233665)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '🔥  Trending Now',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            ...[
              '#ConnectBook',
              '#TechInnovation',
              '#TravelMore',
              '#FoodLovers',
            ].asMap().entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 27,
                          height: 27,
                          decoration: BoxDecoration(
                            color: e.key.isEven ? purple : blue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: Text(
                              '${e.key + 1}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            e.value,
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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

class FeedList extends StatelessWidget {
  const FeedList({super.key});
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('posts')
            .orderBy('createdAt', descending: true)
            .limit(20)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Column(
              children: [
                SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.error_outline),
                    title: Text('Posts unavailable'),
                    subtitle: Text('Please try again later.'),
                  ),
                ),
              ],
            );
          }
          if (!snapshot.hasData) {
            return const Column(
              children: [
                SizedBox(height: 14),
                Center(child: CircularProgressIndicator()),
              ],
            );
          }
          if (snapshot.data!.docs.isEmpty) {
            return const Column(
              children: [
                SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.forum_outlined),
                    title: Text('No posts yet'),
                    subtitle: Text('Be the first to share with the community.'),
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              const SizedBox(height: 14),
              ...snapshot.data!.docs.map(
                (document) => PostCard(
                  data: document.data(),
                  id: document.id,
                ),
              ),
            ],
          );
        },
      );
}

class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.data, this.id});
  final Map<String, dynamic> data;
  final String? id;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool liked = false;
  bool likeBusy = false;

  @override
  void initState() {
    super.initState();
    _loadLikedState();
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      liked = false;
      _loadLikedState();
    }
  }

  Future<void> _loadLikedState() async {
    final postId = widget.id;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (postId == null || uid == null) return;

    try {
      final like = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('likes')
          .doc(uid)
          .get();
      if (mounted) setState(() => liked = like.exists);
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Could not load your like status.'),
          ),
        );
      }
    }
  }

  Future<void> _toggleLike() async {
    final postId = widget.id;
    if (postId == null) {
      setState(() => liked = !liked);
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to like a post.')),
      );
      return;
    }
    if (likeBusy) return;

    final nextLiked = !liked;
    setState(() {
      liked = nextLiked;
      likeBusy = true;
    });
    final post = FirebaseFirestore.instance.collection('posts').doc(postId);
    final like = post.collection('likes').doc(user.uid);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final postSnapshot = await transaction.get(post);
        final likeSnapshot = await transaction.get(like);
        if (!postSnapshot.exists) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            message: 'The post no longer exists.',
          );
        }
        final storedLikes = postSnapshot.data()?['likes'];
        final likes = storedLikes is int && storedLikes >= 0 ? storedLikes : 0;

        if (nextLiked) {
          if (likeSnapshot.exists) return;
          transaction.set(like, {
            'uid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
          transaction.update(post, {'likes': likes + 1});
        } else {
          if (!likeSnapshot.exists || likes == 0) return;
          transaction.delete(like);
          transaction.update(post, {'likes': likes - 1});
        }
      });
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => liked = !nextLiked);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.code == 'permission-denied'
                  ? 'Accept the Community Rules in Profile > Safety Center before liking posts.'
                  : error.message ?? 'Could not update your like.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => likeBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.data['authorName']?.toString() ?? 'ConnectBook member';
    final authorUid = widget.data['uid']?.toString() ?? '';
    final text = widget.data['text']?.toString() ?? '';
    final image = widget.data['imageUrl']?.toString();
    final likes = widget.data['likes'] is num ? widget.data['likes'] as num : 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF07112A),
        border: Border.all(color: const Color(0xFF233665)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 20,
                backgroundColor: purple,
                child: Text('C', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const Text(
                      '2h ago  ·  🌐',
                      style: TextStyle(color: Color(0xFF9EADD6), fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (widget.id != null)
                PopupMenuButton<String>(
                  tooltip: 'Post safety actions',
                  onSelected: (action) {
                    if (action == 'report') {
                      reportCommunityContent(
                        context,
                        targetType: 'post',
                        targetId: widget.id!,
                        targetUid: authorUid.isEmpty ? null : authorUid,
                      );
                    } else if (action == 'block' && authorUid.isNotEmpty) {
                      blockCommunityUser(
                        context,
                        userId: authorUid,
                        displayName: name,
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Report post'),
                    ),
                    if (authorUid.isNotEmpty &&
                        authorUid != FirebaseAuth.instance.currentUser?.uid)
                      const PopupMenuItem(
                        value: 'block',
                        child: Text('Block author'),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(text, style: const TextStyle(fontSize: 15, height: 1.35)),
          if (image != null && image.isNotEmpty) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: AspectRatio(
                aspectRatio: 1.42,
                child: CachedNetworkImage(
                  imageUrl: image,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: panel2),
                  errorWidget: (_, __, ___) => Container(
                    color: panel2,
                    child: const Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.favorite,
                color: liked ? Colors.red : const Color(0xFFFF1760),
                size: 18,
              ),
              const SizedBox(width: 6),
              Text('${likes.toInt()}'),
              const SizedBox(width: 20),
              const Icon(Icons.chat_bubble_outline, size: 17),
              const SizedBox(width: 6),
              Text('${widget.data['comments'] ?? 0}'),
              const Spacer(),
              const Icon(Icons.share_outlined, size: 18),
            ],
          ),
          const Divider(color: Color(0xFF25345D)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _postButton(
                Icons.thumb_up_alt_outlined,
                liked ? 'Liked' : 'Like',
                _toggleLike,
              ),
              _postButton(
                Icons.chat_bubble_outline,
                'Comment',
                () => _comment(context),
              ),
              _postButton(
                Icons.share_outlined,
                'Share',
                () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Post link copied')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _postButton(IconData icon, String text, VoidCallback onTap) =>
      TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(text),
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFCCDAFF),
          padding: const EdgeInsets.symmetric(horizontal: 5),
        ),
      );
  void _comment(BuildContext context) {
    final input = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          22,
          18,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Comments',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 260,
              child: widget.id == null
                  ? const Center(child: Text('Comments are unavailable.'))
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('posts')
                          .doc(widget.id)
                          .collection('comments')
                          .orderBy('createdAt')
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Text(
                              'Could not load comments: ${snapshot.error}');
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.data!.docs.isEmpty) {
                          return const Center(child: Text('No comments yet.'));
                        }
                        final currentUid =
                            FirebaseAuth.instance.currentUser?.uid;
                        return ListView(
                          children: snapshot.data!.docs.map((comment) {
                            final commentData = comment.data();
                            final authorId =
                                commentData['authorId']?.toString() ?? '';
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                commentData['text']?.toString() ?? '',
                              ),
                              subtitle: Text(
                                commentData['authorName']?.toString() ??
                                    'ConnectBook member',
                              ),
                              trailing:
                                  authorId.isEmpty || authorId == currentUid
                                      ? null
                                      : PopupMenuButton<String>(
                                          tooltip: 'Comment safety actions',
                                          onSelected: (action) {
                                            if (action == 'report') {
                                              reportCommunityContent(
                                                ctx,
                                                targetType: 'comment',
                                                targetId: comment.id,
                                                targetUid: authorId,
                                                parentId: widget.id,
                                              );
                                            } else if (action == 'block') {
                                              blockCommunityUser(
                                                ctx,
                                                userId: authorId,
                                                displayName:
                                                    commentData['authorName']
                                                            ?.toString() ??
                                                        'this account',
                                              );
                                            }
                                          },
                                          itemBuilder: (context) => const [
                                            PopupMenuItem(
                                              value: 'report',
                                              child: Text('Report comment'),
                                            ),
                                            PopupMenuItem(
                                              value: 'block',
                                              child: Text('Block author'),
                                            ),
                                          ],
                                        ),
                            );
                          }).toList(),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: input,
              decoration: const InputDecoration(hintText: 'Write a comment…'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                final user = FirebaseAuth.instance.currentUser;
                if (user == null) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Sign in to comment.')),
                  );
                  return;
                }
                if (widget.id != null && input.text.trim().isNotEmpty) {
                  try {
                    await FirebaseFirestore.instance
                        .collection('posts')
                        .doc(widget.id)
                        .collection('comments')
                        .add({
                      'text': input.text.trim(),
                      'authorId': user.uid,
                      'createdAt': FieldValue.serverTimestamp(),
                    });
                  } on FirebaseException catch (error) {
                    if (!ctx.mounted) return;
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(
                          error.code == 'permission-denied'
                              ? 'Accept the Community Rules in Profile > Safety Center before commenting.'
                              : error.message ?? 'Comment could not be sent.',
                        ),
                      ),
                    );
                    return;
                  }
                }
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
              },
              child: const Text('Send comment'),
            ),
          ],
        ),
      ),
    );
  }
}

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});
  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  final amount = TextEditingController();
  final phone = TextEditingController();
  String network = 'MTN Mobile Money';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Your wallet')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(colors: [blue, purple]),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Available balance',
                    style: TextStyle(color: Colors.white70),
                  ),
                  SizedBox(height: 8),
                  WalletBalance(
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  SizedBox(height: 18),
                  Text('Earn  •  Save  •  Grow'),
                ],
              ),
            ),
            const SizedBox(height: 25),
            const Text(
              'Withdraw to mobile money',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount (GHS)',
                prefixText: '₵ ',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: network,
              decoration:
                  const InputDecoration(labelText: 'Mobile money network'),
              items: const [
                'MTN Mobile Money',
                'Telecel Cash',
                'AT Money',
              ].map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => network = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration:
                  const InputDecoration(labelText: 'Mobile money number'),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _requestWithdrawal,
              style: FilledButton.styleFrom(
                backgroundColor: mint,
                foregroundColor: ink,
                padding: const EdgeInsets.all(16),
              ),
              child: const Text('Request withdrawal'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Withdrawal requests are reviewed securely. Connect a payment provider and server function before accepting live transactions.',
              style: TextStyle(color: Color(0xFF9EADD6), fontSize: 12),
            ),
          ],
        ),
      );
  Future<void> _requestWithdrawal() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _notice('Please sign in before requesting a withdrawal.');
      return;
    }
    final value = double.tryParse(amount.text);
    if (value == null || value <= 0 || phone.text.trim().length < 8) {
      _notice('Enter a valid amount and mobile money number.');
      return;
    }
    try {
      await FirebaseFirestore.instance.collection('withdrawalRequests').add({
        'uid': user.uid,
        'amount': value,
        'currency': 'GHS',
        'network': network,
        'phone': phone.text.trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _notice('Your withdrawal request was submitted for review.');
    } catch (_) {
      _notice('Could not submit request. Please try again.');
    }
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class CreatePage extends StatefulWidget {
  const CreatePage({super.key});
  @override
  State<CreatePage> createState() => _CreatePageState();
}

class _CreatePageState extends State<CreatePage> {
  final text = TextEditingController();
  bool busy = false;
  String get _displayName {
    try {
      return FirebaseAuth.instance.currentUser?.displayName ?? 'Your profile';
    } catch (_) {
      return 'Your profile';
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create a post')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person)),
                const SizedBox(width: 12),
                Text(
                  _displayName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: text,
              maxLines: 7,
              decoration: const InputDecoration(
                hintText: "What's on your mind?",
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            const Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  avatar: Icon(Icons.image, color: mint),
                  label: Text('Photo'),
                ),
                ActionChip(
                  avatar: Icon(Icons.video_collection, color: Colors.pink),
                  label: Text('Video'),
                ),
                ActionChip(
                  avatar: Icon(Icons.poll, color: Colors.orange),
                  label: Text('Poll'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: busy ? null : _publish,
              icon: const Icon(Icons.send),
              label: Text(busy ? 'Publishing…' : 'Publish post'),
            ),
          ],
        ),
      );
  Future<void> _publish() async {
    if (text.text.trim().isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to publish a post.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      await FirebaseFirestore.instance.collection('posts').add({
        'uid': user.uid,
        'authorName': user.displayName ?? 'ConnectBook member',
        'text': text.text.trim(),
        'likes': 0,
        'comments': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        setState(() => busy = false);
        Navigator.pop(context);
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.code == 'permission-denied'
                  ? 'Accept the Community Rules in Profile > Safety Center before posting.'
                  : error.message ?? 'Post could not be published.',
            ),
          ),
        );
      }
    }
  }
}

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final username = TextEditingController();
  final displayName = TextEditingController();
  final bio = TextEditingController();
  final location = TextEditingController();
  final website = TextEditingController();
  String visibility = 'public';
  bool loading = true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    username.dispose();
    displayName.dispose();
    bio.dispose();
    location.dispose();
    website.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final client = supabaseClient;
    if (client == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    try {
      final profile =
          await SupabaseProfileRepository(client).getCurrentProfile();
      if (!mounted) return;
      username.text = profile?['username']?.toString() ?? '';
      displayName.text = profile?['display_name']?.toString() ?? '';
      bio.text = profile?['bio']?.toString() ?? '';
      location.text = profile?['location']?.toString() ?? '';
      website.text = profile?['website']?.toString() ?? '';
      visibility = profile?['visibility']?.toString() ?? 'public';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save() async {
    final client = supabaseClient;
    if (client == null) return;
    setState(() => busy = true);
    try {
      await SupabaseProfileRepository(client).updateCurrentProfile({
        'username': username.text.trim().isEmpty ? null : username.text.trim(),
        'display_name': displayName.text.trim(),
        'bio': bio.text.trim(),
        'location': location.text.trim(),
        'website': website.text.trim(),
        'visibility': visibility,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  TextField(
                    controller: displayName,
                    decoration:
                        const InputDecoration(labelText: 'Display name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: username,
                    decoration: const InputDecoration(labelText: 'Username'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bio,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Bio'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: location,
                    decoration: const InputDecoration(labelText: 'Location'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: website,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Website'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: visibility,
                    decoration:
                        const InputDecoration(labelText: 'Profile visibility'),
                    items: const [
                      DropdownMenuItem(
                        value: 'public',
                        child: Text('Public'),
                      ),
                      DropdownMenuItem(
                        value: 'followers',
                        child: Text('Followers'),
                      ),
                      DropdownMenuItem(
                        value: 'private',
                        child: Text('Private'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => visibility = value);
                    },
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : _save,
                    child: Text(busy ? 'Saving...' : 'Save profile'),
                  ),
                ],
              ),
      );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {}
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AuthPage()),
            ),
            icon: const Icon(Icons.login),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 12),
          const CircleAvatar(
            radius: 48,
            backgroundImage: NetworkImage(
              'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=300',
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              user?.displayName ?? 'Welcome to ConnectBook',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          Center(
            child: Text(
              user?.email ?? 'Connect • Share • Learn • Earn',
              style: const TextStyle(color: Color(0xFF9EADD6)),
            ),
          ),
          const SizedBox(height: 24),
          if (user == null)
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AuthPage()),
              ),
              child: const Text('Sign up or log in'),
            ),
          if (supabaseClient?.auth.currentUser != null)
            _profileItem(
              context,
              Icons.edit_outlined,
              'Edit profile',
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EditProfilePage()),
              ),
            ),
          _profileItem(
            context,
            Icons.account_balance_wallet,
            'My wallet',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WalletPage()),
            ),
          ),
          _profileItem(
            context,
            Icons.settings,
            'Settings',
            () => openFeature(context, 'Settings'),
          ),
          _profileItem(
            context,
            Icons.health_and_safety_outlined,
            'Safety Center',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CommunitySafetyPage(),
              ),
            ),
          ),
          _profileItem(
            context,
            Icons.policy_outlined,
            'Terms and privacy',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const TermsAndPrivacyPage(),
              ),
            ),
          ),
          if (user != null)
            _profileItem(
              context,
              Icons.delete_forever_outlined,
              'Delete account',
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DeleteAccountPage(),
                ),
              ),
            ),
          _profileItem(
            context,
            Icons.gavel_outlined,
            'Firebase moderation',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FirebaseModerationPage(),
              ),
            ),
          ),
          _profileItem(
            context,
            Icons.admin_panel_settings,
            'Admin dashboard',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminPage()),
            ),
          ),
          _profileItem(
            context,
            Icons.analytics_outlined,
            'Supabase admin dashboard',
            () {
              final client = supabaseClient;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SupabaseAdminDashboardPage(
                    repository:
                        client == null ? null : SupabaseAdminRepository(client),
                  ),
                ),
              );
            },
          ),
          if (user != null)
            _profileItem(context, Icons.logout, 'Log out', () async {
              await FirebaseAuth.instance.signOut();
              final client = supabaseClient;
              if (client?.auth.currentUser != null) {
                await SupabaseAuthRepository(client!).signOut();
              }
            }),
        ],
      ),
    );
  }
}

Widget _profileItem(
  BuildContext context,
  IconData icon,
  String label,
  VoidCallback callback,
) =>
    Card(
      color: panel,
      child: ListTile(
        leading: Icon(icon, color: blue),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right),
        onTap: callback,
      ),
    );

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  bool signup = true, busy = false;
  bool communityRulesAccepted = false;
  bool termsAccepted = false;
  bool get _useSupabase => isSupabaseConfigured;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ConnectBook account')),
        body: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            const SizedBox(height: 20),
            const Center(
              child: Text(
                'Welcome to ConnectBook',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 24),
            if (signup) ...[
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Your name'),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            if (signup && !_useSupabase) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: communityRulesAccepted,
                onChanged: busy
                    ? null
                    : (value) => setState(
                          () => communityRulesAccepted = value ?? false,
                        ),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'I agree to follow the ConnectBook Community Rules.',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: termsAccepted,
                onChanged: busy
                    ? null
                    : (value) => setState(() => termsAccepted = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'I accept the ConnectBook Terms of Use and Privacy Notice.',
                ),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CommunityRulesPage(),
                  ),
                ),
                child: const Text('Read the Community Rules'),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const TermsAndPrivacyPage(),
                  ),
                ),
                child: const Text('Read Terms of Use and Privacy Notice'),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: busy ? null : _submit,
              child: Text(
                busy
                    ? 'Please wait…'
                    : signup
                        ? 'Create account'
                        : 'Log in',
              ),
            ),
            TextButton(
              onPressed: () => setState(() => signup = !signup),
              child: Text(
                signup
                    ? 'Already a member? Log in'
                    : 'New here? Create an account',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _useSupabase
                  ? 'Supabase Email/Password authentication'
                  : 'Firebase Email/Password sign-in must be enabled in your Firebase project.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF9EADD6),
                fontSize: 12,
              ),
            ),
            if (_useSupabase)
              TextButton(
                onPressed: busy ? null : _sendPasswordReset,
                child: const Text('Forgot password?'),
              ),
          ],
        ),
      );
  Future<void> _submit() async {
    if (signup &&
        !_useSupabase &&
        (!communityRulesAccepted || !termsAccepted)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Accept the Community Rules and Terms of Use to sign up.',
          ),
        ),
      );
      return;
    }
    try {
      setState(() => busy = true);
      if (_useSupabase) {
        final client = supabaseClient!;
        final repository = SupabaseAuthRepository(client);
        if (signup) {
          await repository.signUp(
            email: email.text.trim(),
            password: password.text,
            displayName: name.text.trim(),
          );
        } else {
          await repository.signIn(
            email: email.text.trim(),
            password: password.text,
          );
        }
        if (mounted) Navigator.pop(context);
        return;
      }
      final auth = FirebaseAuth.instance;
      if (signup) {
        final result = await auth.createUserWithEmailAndPassword(
          email: email.text.trim(),
          password: password.text,
        );
        await result.user?.updateDisplayName(name.text.trim());
        await FirebaseFirestore.instance
            .collection('users')
            .doc(result.user!.uid)
            .set({
          'displayName': name.text.trim(),
          'createdAt': FieldValue.serverTimestamp(),
        });
        await FirebaseFirestore.instance
            .collection('users')
            .doc(result.user!.uid)
            .collection('consents')
            .doc(communityRulesConsentId)
            .set({
          'version': communityRulesVersion,
          'acceptedAt': FieldValue.serverTimestamp(),
        });
        await FirebaseFirestore.instance
            .collection('users')
            .doc(result.user!.uid)
            .collection('consents')
            .doc(termsConsentId)
            .set({
          'version': termsOfUseVersion,
          'acceptedAt': FieldValue.serverTimestamp(),
        });
      } else {
        await auth.signInWithEmailAndPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
      if (mounted) Navigator.pop(context);
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message ?? 'Sign-in failed')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _useSupabase
                  ? 'Could not complete Supabase authentication.'
                  : 'Set up Firebase to use sign-in.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final emailAddress = email.text.trim();
    if (emailAddress.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email address first.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      await SupabaseAuthRepository(supabaseClient!)
          .sendPasswordReset(emailAddress);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('If the account exists, a reset email was sent.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class DirectoryPage extends StatelessWidget {
  const DirectoryPage({
    super.key,
    required this.title,
    required this.icon,
    required this.description,
  });
  final String title, description;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 64, color: blue),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF9EADD6)),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Sign in and connect your Firebase project to make this space your own.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF8190BA)),
                ),
              ],
            ),
          ),
        ),
      );
}

bool hasConnectBookOwnerAccess(Map<String, dynamic>? claims) =>
    claims?['admin'] == true;

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  late Future<bool> _ownerAccess;

  @override
  void initState() {
    super.initState();
    _ownerAccess = _checkOwnerAccess();
  }

  Future<bool> _checkOwnerAccess() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final token = await user.getIdTokenResult(true);
    return hasConnectBookOwnerAccess(token.claims);
  }

  void _refreshAccess() {
    setState(() => _ownerAccess = _checkOwnerAccess());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Super admin control center'),
          actions: [
            IconButton(
              onPressed: _refreshAccess,
              tooltip: 'Refresh owner access',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<bool>(
          future: _ownerAccess,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _OwnerAccessMessage(
                message: 'Could not verify owner access: ${snapshot.error}',
                onRetry: _refreshAccess,
              );
            }
            if (snapshot.data != true) {
              return _OwnerAccessMessage(
                message: FirebaseAuth.instance.currentUser == null
                    ? 'Sign in with the designated owner account.'
                    : 'Owner access is required. Ask a trusted administrator to verify the account’s admin claim.',
              );
            }
            final owner = FirebaseAuth.instance.currentUser;
            if (owner == null) {
              return const _OwnerAccessMessage(
                message: 'Your sign-in expired. Sign in again to continue.',
              );
            }
            return _SuperAdminDashboard(owner: owner);
          },
        ),
      );
}

class _OwnerAccessMessage extends StatelessWidget {
  const _OwnerAccessMessage({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.admin_panel_settings_outlined, size: 48),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      );
}

class _SuperAdminDashboard extends StatefulWidget {
  const _SuperAdminDashboard({required this.owner});

  final User owner;

  @override
  State<_SuperAdminDashboard> createState() => _SuperAdminDashboardState();
}

class _SuperAdminDashboardState extends State<_SuperAdminDashboard> {
  late Future<_OwnerDashboardMetrics> _metrics;

  @override
  void initState() {
    super.initState();
    _metrics = _loadMetrics();
  }

  Future<int> _countDocuments(Query<Map<String, dynamic>> query) async {
    final snapshot = await query.count().get();
    return snapshot.count ?? 0;
  }

  Future<_OwnerDashboardMetrics> _loadMetrics() async {
    final db = FirebaseFirestore.instance;
    final counts = await Future.wait<int>([
      _countDocuments(db.collection('users')),
      _countDocuments(db.collection('posts')),
      _countDocuments(
        db.collection('reports').where('status', isEqualTo: 'open'),
      ),
      _countDocuments(
        db.collection('userModeration').where(
              'status',
              isEqualTo: 'suspended',
            ),
      ),
    ]);
    return _OwnerDashboardMetrics(
      memberProfiles: counts[0],
      posts: counts[1],
      openReports: counts[2],
      suspendedAccounts: counts[3],
    );
  }

  void _refreshMetrics() {
    setState(() => _metrics = _loadMetrics());
  }

  Future<void> _openModerationQueue() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FirebaseModerationPage()),
    );
    if (mounted) _refreshMetrics();
  }

  Future<void> _rejectWithdrawal(
    BuildContext context,
    String requestId,
  ) async {
    final reasonController = TextEditingController();
    try {
      final reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reject withdrawal request?'),
          content: TextField(
            controller: reasonController,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason',
              hintText: 'Explain why this request is rejected.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, reasonController.text.trim()),
              child: const Text('Reject request'),
            ),
          ],
        ),
      );
      if (reason == null || !context.mounted) return;
      if (reason.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a reason before rejecting.')),
        );
        return;
      }

      await FirebaseFunctions.instance
          .httpsCallable('rejectWithdrawalRequest')
          .call({
        'requestId': requestId,
        'reason': reason,
      });
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Withdrawal request rejected.')),
      );
      _refreshMetrics();
    } on FirebaseFunctionsException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.message ?? 'Could not reject the withdrawal request.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not reject the request: $error')),
      );
    } finally {
      reasonController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            color: panel,
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.verified_user_outlined),
              ),
              title: Text(widget.owner.displayName ?? 'ConnectBook owner'),
              subtitle: Text(widget.owner.email ?? 'Owner account'),
              trailing: const Chip(label: Text('OWNER')),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Platform overview',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: _refreshMetrics,
                tooltip: 'Refresh platform metrics',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          FutureBuilder<_OwnerDashboardMetrics>(
            future: _metrics,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                  color: panel,
                  child: ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: const Text('Metrics unavailable'),
                    subtitle: Text('${snapshot.error}'),
                    trailing: IconButton(
                      onPressed: _refreshMetrics,
                      tooltip: 'Retry',
                      icon: const Icon(Icons.refresh),
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final metrics = snapshot.data!;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ownerMetric(
                    'Member profiles',
                    metrics.memberProfiles,
                    Icons.people_outline,
                  ),
                  _ownerMetric('Posts', metrics.posts, Icons.article_outlined),
                  _ownerMetric(
                    'Open reports',
                    metrics.openReports,
                    Icons.flag_outlined,
                  ),
                  _ownerMetric(
                    'Suspended accounts',
                    metrics.suspendedAccounts,
                    Icons.person_off_outlined,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Card(
            color: panel,
            child: ListTile(
              leading: const Icon(Icons.shield_outlined, color: blue),
              title: const Text('Safety and moderation'),
              subtitle: const Text(
                'Review reports and apply existing moderation controls.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openModerationQueue,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Pending withdrawal requests',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'ConnectBook does not transfer money. This console cannot mark a request paid; use a verified payment integration before recording completed transfers.',
            style: TextStyle(color: Color(0xFF9EADD6)),
          ),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('withdrawalRequests')
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                  color: panel,
                  child: ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: const Text('Withdrawal requests unavailable'),
                    subtitle: Text('${snapshot.error}'),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.docs.isEmpty) {
                return const Card(
                  color: panel,
                  child: ListTile(
                    leading: Icon(Icons.check_circle_outline),
                    title: Text('No pending withdrawal requests'),
                  ),
                );
              }
              return Column(
                children: snapshot.data!.docs.map((document) {
                  final data = document.data();
                  final amount = data['amount'];
                  final phone = data['phone'];
                  final network = data['network'];
                  return Card(
                    color: panel,
                    child: ListTile(
                      title: Text(
                        '₵${amount is num ? amount : '—'} · ${network is String ? network : 'Mobile Money'}',
                      ),
                      subtitle: Text(
                        '${phone is String ? phone : 'No phone provided'} · Request ${document.id}',
                      ),
                      trailing: TextButton(
                        onPressed: () =>
                            _rejectWithdrawal(context, document.id),
                        child: const Text('Reject'),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Owner access is verified from the Firebase Auth admin custom claim. Role assignment and payment completion are not performed by this client.',
            style: TextStyle(color: Color(0xFF9EADD6), fontSize: 12),
          ),
        ],
      );
}

class _OwnerDashboardMetrics {
  const _OwnerDashboardMetrics({
    required this.memberProfiles,
    required this.posts,
    required this.openReports,
    required this.suspendedAccounts,
  });

  final int memberProfiles;
  final int posts;
  final int openReports;
  final int suspendedAccounts;
}

Widget _ownerMetric(String title, int value, IconData icon) => SizedBox(
      width: 168,
      child: Card(
        color: panel,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: blue),
              const SizedBox(height: 12),
              Text(
                '$value',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              Text(title, style: const TextStyle(color: Color(0xFF9EADD6))),
            ],
          ),
        ),
      ),
    );

void openFeature(BuildContext context, String name) {
  if (name == 'More') {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            'Shorts',
            'Marketplace',
            'Groups',
            'Jobs',
            'Live',
            'Events',
            'Search',
            'Admin dashboard',
            'Business & Monetization',
          ]
              .map(
                (item) => ListTile(
                  title: Text(item),
                  leading: const Icon(Icons.arrow_forward, color: blue),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (item == 'Search') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SearchPage(),
                        ),
                      );
                    } else if (item == 'Admin dashboard') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AdminPage(),
                        ),
                      );
                    } else if (item == 'Business & Monetization') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const MonetizationHubPage()),
                      );
                    } else {
                      openFeature(context, item);
                    }
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
    return;
  }
  if (name == 'Search') {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SearchPage()),
    );
    return;
  }
  if (name == 'Admin dashboard') {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminPage()),
    );
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => DataHubPage(feature: name)),
  );
}

class FeaturePage extends StatelessWidget {
  const FeaturePage({
    super.key,
    required this.title,
    required this.icon,
    required this.detail,
  });
  final String title, detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: blue.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Icon(icon, size: 46, color: blue),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 9),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(color: Color(0xFFB2C0E7), fontSize: 15),
                ),
                const SizedBox(height: 18),
                const Text(
                  'This feature space is ready to connect to your Firebase data and media backend.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF7E8AAF), fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
}
