import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/core/widgets/profile_action.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';
import 'package:go_finance/features/social/pages/chat_page.dart';
import 'package:go_finance/features/social/pages/shared_savings_page.dart';
import 'package:go_finance/features/organization/pages/organization_list_page.dart';
import 'package:go_finance/features/governance/pages/cs_report_list_page.dart';

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _searchCtrl = TextEditingController();
  List<AppUserProfile> _searchResults = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _tab.addListener(() {
      if (!_tab.indexIsChanging && mounted) {
        context.read<SocialProvider>().refresh();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<SocialProvider>().refresh());
  }

  @override
  void dispose() {
    _tab.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _doSearch(String q) async {
    if (q.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _isSearching = true);
    final results =
        await context.read<SocialProvider>().searchUsers(q);
    if (!mounted) return;
    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final social = context.watch<SocialProvider>();

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Teman',
                      style: AppTextStyles.pageTitle
                          .copyWith(color: context.colors.textPrimary),
                    ),
                  ),
                  if (social.pendingIncoming.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: context.colors.negative,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${social.pendingIncoming.length} permintaan',
                        style: AppTextStyles.footnote
                            .copyWith(color: Colors.white),
                      ),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton(
                    tooltip: 'Pusat Bantuan',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const CsReportListPage()),
                    ),
                    icon: Icon(
                      Icons.support_agent_rounded,
                      color: context.colors.primaryText,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Muat ulang',
                    onPressed: social.isLoading ? null : social.refresh,
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: context.colors.primaryText,
                      size: 22,
                    ),
                  ),
                  const ProfileAction(),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                      color: context.colors.border,
                      width: AppSpacing.borderThin),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _doSearch,
                  style: AppTextStyles.inputText
                      .copyWith(color: context.colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Cari pengguna Go Finance…',
                    hintStyle: AppTextStyles.inputText
                        .copyWith(color: context.colors.mutedText),
                    prefixIcon: _isSearching
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.colors.primary,
                              ),
                            ),
                          )
                        : Icon(Icons.search_rounded,
                            color: context.colors.mutedText, size: 20),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 12),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close_rounded,
                                color: context.colors.mutedText, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchResults = []);
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Show search results when searching, otherwise show tabs
            if (_searchCtrl.text.isNotEmpty)
              Expanded(child: _SearchResultsList(
                results: _searchResults,
                friends: social.friends,
                outgoing: social.pendingOutgoing,
                searchError: social.searchError,
              ))
            else ...[
              TabBar(
                controller: _tab,
                labelColor: context.colors.primaryText,
                unselectedLabelColor: context.colors.mutedText,
                indicatorColor: context.colors.primary,
                labelStyle: AppTextStyles.sectionAction,
                tabs: [
                  Tab(text: 'Teman (${social.friends.length})'),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Flexible(
                          child: Text(
                            'Permintaan',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        if (social.pendingIncoming.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: context.colors.negative,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${social.pendingIncoming.length}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Tab(text: 'Tabungan'),
                  const Tab(text: 'Grup'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: [
                    _FriendsList(friends: social.friends),
                    _RequestsList(
                      incoming: social.pendingIncoming,
                      outgoing: social.pendingOutgoing,
                    ),
                    _SharedSavingsList(savings: social.sharedSavings),
                    const OrganizationListView(),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar:
          const AppBottomNav(currentIndex: NavTab.social),
    );
  }
}

// ─────────────────────────── Friend List Tab ───────────────────────────

class _FriendsList extends StatelessWidget {
  final List<AppUserProfile> friends;
  const _FriendsList({required this.friends});

  @override
  Widget build(BuildContext context) {
    final social = context.watch<SocialProvider>();
    if (friends.isEmpty) {
      if (social.friendsError != null) {
        return _EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Gagal memuat teman',
          subtitle: social.friendsError!,
        );
      }
      return _EmptyState(
        icon: Icons.people_outline_rounded,
        title: 'Belum ada teman',
        subtitle: 'Cari pengguna lain dan kirim permintaan pertemanan.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl * 3),
      separatorBuilder: (_, __) =>
          const SizedBox(height: AppSpacing.sm),
      itemCount: friends.length,
      itemBuilder: (ctx, i) => _FriendTile(friend: friends[i]),
    );
  }
}

/// Dialog konfirmasi bersama untuk menghapus teman (dipakai di FriendsPage & ChatPage).
Future<bool> confirmAndUnfriend(
  BuildContext context,
  AppUserProfile friend,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ctx.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      title: Text(
        'Hapus Teman?',
        style: AppTextStyles.sheetTitle.copyWith(
          color: ctx.colors.textPrimary,
        ),
      ),
      content: Text(
        'Yakin ingin menghapus ${friend.name} dari daftar teman? Kamu tetap bisa menambahkannya kembali nanti, dan riwayat pinjaman/tabungan bersama tetap tersimpan.',
        style: AppTextStyles.inputText.copyWith(
          color: ctx.colors.mutedText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(
            'Batal',
            style: AppTextStyles.billMeta.copyWith(
              color: ctx.colors.mutedText,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: ctx.colors.negative,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Hapus Teman'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return false;

  final social = context.read<SocialProvider>();
  final ok = await social.unfriend(friend.id);
  if (!context.mounted) return ok;

  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '${friend.name} dihapus dari daftar teman.'
              : (social.error ?? 'Gagal menghapus teman.'),
        ),
        backgroundColor: ok ? context.colors.primary : context.colors.negative,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  return ok;
}

class _FriendTile extends StatelessWidget {
  final AppUserProfile friend;
  const _FriendTile({required this.friend});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatPage(friend: friend),
      )),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius:
              BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(
              color: context.colors.border,
              width: AppSpacing.borderThin),
          boxShadow: [
            BoxShadow(
                color: context.colors.cardShadow,
                blurRadius: AppSpacing.sm,
                offset: const Offset(0, 1)),
          ],
        ),
        child: Row(
          children: [
            _Avatar(initials: friend.initials, size: 44),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    friend.name,
                    style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    friend.email,
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (friend.unreadCount > 0) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${friend.unreadCount}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded,
                  color: context.colors.mutedText, size: 20),
              color: context.colors.surface,
              onSelected: (val) async {
                if (val == 'unfriend') {
                  await confirmAndUnfriend(context, friend);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'unfriend',
                  child: Row(
                    children: [
                      Icon(Icons.person_remove_outlined,
                          color: context.colors.negative, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Hapus Teman',
                        style: AppTextStyles.inputText
                            .copyWith(color: context.colors.negative),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Requests Tab ────────────────────────────

class _RequestsList extends StatelessWidget {
  final List<FriendRequestModel> incoming;
  final List<FriendRequestModel> outgoing;
  const _RequestsList({required this.incoming, required this.outgoing});

  @override
  Widget build(BuildContext context) {
    final social = context.watch<SocialProvider>();
    if (incoming.isEmpty && outgoing.isEmpty) {
      if (social.requestsError != null) {
        return _EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Gagal memuat permintaan',
          subtitle: social.requestsError!,
        );
      }
      return _EmptyState(
        icon: Icons.person_add_outlined,
        title: 'Tidak ada permintaan',
        subtitle: 'Cari teman dan kirimkan permintaan pertemanan.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl * 3),
      children: [
        if (incoming.isNotEmpty) ...[
          Text('Masuk',
              style: AppTextStyles.sectionTitle
                  .copyWith(color: context.colors.textPrimary)),
          const SizedBox(height: AppSpacing.sm),
          ...incoming.map((r) => _RequestTile(request: r)),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (outgoing.isNotEmpty) ...[
          Text('Terkirim',
              style: AppTextStyles.sectionTitle
                  .copyWith(color: context.colors.textPrimary)),
          const SizedBox(height: AppSpacing.sm),
          ...outgoing.map((r) => _RequestTile(request: r)),
        ],
      ],
    );
  }
}

class _RequestTile extends StatelessWidget {
  final FriendRequestModel request;
  const _RequestTile({required this.request});

  @override
  Widget build(BuildContext context) {
    final social = context.read<SocialProvider>();
    final person = request.isIncoming ? request.fromUser : request.toUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(
              color: context.colors.border,
              width: AppSpacing.borderThin),
        ),
        child: Row(
          children: [
            _Avatar(initials: person.initials, size: 40),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(person.name,
                      style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary)),
                  Text(person.email,
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (request.isIncoming) ...[
              _SmallButton(
                label: 'Tolak',
                color: context.colors.negative,
                onTap: () => social.respondRequest(
                    requestId: request.id, accept: false),
              ),
              const SizedBox(width: 6),
              _SmallButton(
                label: 'Terima',
                color: context.colors.primary,
                onTap: () => social.respondRequest(
                    requestId: request.id, accept: true),
              ),
            ] else
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: context.colors.softSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Menunggu',
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText)),
              ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────── Shared Savings Tab ─────────────────────────

class _SharedSavingsList extends StatelessWidget {
  final List<SharedSavingModel> savings;
  const _SharedSavingsList({required this.savings});

  @override
  Widget build(BuildContext context) {
    if (savings.isEmpty) {
      return _EmptyState(
        icon: Icons.savings_outlined,
        title: 'Belum ada tabungan bersama',
        subtitle:
            'Buka chat dengan teman dan mulai perjalanan menabung bersama.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl * 3),
      separatorBuilder: (_, __) =>
          const SizedBox(height: AppSpacing.sm),
      itemCount: savings.length,
      itemBuilder: (ctx, i) => GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SharedSavingsDetailPage(saving: savings[i]),
        )),
        child: _SharedSavingCard(saving: savings[i]),
      ),
    );
  }
}

class _SharedSavingCard extends StatelessWidget {
  final SharedSavingModel saving;
  const _SharedSavingCard({required this.saving});

  @override
  Widget build(BuildContext context) {
    final pct = (saving.progress * 100).toStringAsFixed(0);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(
            color: context.colors.border,
            width: AppSpacing.borderThin),
        boxShadow: [
          BoxShadow(
              color: context.colors.cardShadow,
              blurRadius: AppSpacing.sm,
              offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.savings_rounded,
                  color: context.colors.primaryText, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(saving.title,
                    style: AppTextStyles.sectionTitle
                        .copyWith(color: context.colors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              if (saving.isCompleted)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.colors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('Selesai!',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                )
              else
                Text('$pct%',
                    style: AppTextStyles.billAmount.copyWith(
                        color: context.colors.primaryText)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: saving.progress,
              backgroundColor: context.colors.border,
              color: context.colors.primary,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rp ${saving.currentAmount.round()} / Rp ${saving.targetAmount.round()}',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
              ),
              Row(
                children: saving.members
                    .take(3)
                    .map((m) => Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: _Avatar(initials: m.name.isNotEmpty ? m.name[0].toUpperCase() : '?', size: 22),
                        ))
                    .toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────── Search Results ─────────────────────────────

class _SearchResultsList extends StatelessWidget {
  final List<AppUserProfile> results;
  final List<AppUserProfile> friends;
  final List<FriendRequestModel> outgoing;
  final String? searchError;
  const _SearchResultsList(
      {required this.results,
      required this.friends,
      required this.outgoing,
      this.searchError});

  @override
  Widget build(BuildContext context) {
    if (searchError != null) {
      return _EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Gagal mencari pengguna',
        subtitle: searchError!,
      );
    }
    if (results.isEmpty) {
      return _EmptyState(
        icon: Icons.person_search_outlined,
        title: 'Tidak ditemukan',
        subtitle: 'Coba nama lengkap atau email pengguna.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl * 3),
      separatorBuilder: (_, __) =>
          const SizedBox(height: AppSpacing.sm),
      itemCount: results.length,
      itemBuilder: (ctx, i) {
        final user = results[i];
        final isFriend = user.friendshipStatus == 'friend' ||
            friends.any((f) => f.id == user.id);
        final hasSent = user.friendshipStatus == 'pending_sent' ||
            outgoing.any((r) => r.toUser.id == user.id);
        return _SearchResultTile(
          user: user,
          isFriend: isFriend,
          hasSent: hasSent,
        );
      },
    );
  }
}

class _SearchResultTile extends StatefulWidget {
  final AppUserProfile user;
  final bool isFriend;
  final bool hasSent;
  const _SearchResultTile(
      {required this.user,
      required this.isFriend,
      required this.hasSent});

  @override
  State<_SearchResultTile> createState() => _SearchResultTileState();
}

class _SearchResultTileState extends State<_SearchResultTile> {
  bool _sent = false;
  bool _sending = false;

  @override
  Widget build(BuildContext context) {
    final effectivelySent = widget.hasSent || _sent;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(
            color: context.colors.border,
            width: AppSpacing.borderThin),
      ),
      child: Row(
        children: [
          _Avatar(initials: widget.user.initials, size: 40),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.user.name,
                    style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary)),
                Text(widget.user.email,
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (widget.isFriend)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.softSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Teman',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.primaryText)),
            )
          else if (effectivelySent)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.softSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Dikirim',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.mutedText)),
            )
          else
            _SmallButton(
              label: _sending
                  ? 'Mengirim...'
                  : widget.user.friendshipStatus == 'pending_received'
                      ? 'Masuk'
                      : 'Tambah',
              color: context.colors.primary,
              onTap: _sending
                  ? () {}
                  : () async {
                      if (widget.user.id.isEmpty) {
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: const Text(
                                  'ID pengguna tidak valid (kosong).'),
                              backgroundColor: context.colors.negative,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        return;
                      }
                      setState(() => _sending = true);
                      try {
                        await context
                            .read<SocialProvider>()
                            .sendFriendRequest(
                              widget.user.id,
                              email: widget.user.email,
                            );
                        if (!context.mounted) return;
                        setState(() {
                          _sending = false;
                          _sent = true;
                        });
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                  'Permintaan pertemanan dikirim ke ${widget.user.name}.'),
                              backgroundColor: context.colors.primary,
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                      } catch (e) {
                        if (!context.mounted) return;
                        setState(() => _sending = false);
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: Text('Gagal kirim permintaan: $e'),
                              backgroundColor: context.colors.negative,
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                      }
                    },
            ),
        ],
      ),
    );
  }
}

// ────────────────────── Shared Widgets ─────────────────────────────

class _Avatar extends StatelessWidget {
  final String initials;
  final double size;
  const _Avatar({required this.initials, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.colors.brandBg,
        shape: BoxShape.circle,
        border: Border.all(
            color: context.colors.primary.withValues(alpha: 0.3),
            width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: context.colors.primaryText,
          fontWeight: FontWeight.bold,
          fontSize: size * 0.37,
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _SmallButton(
      {required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _EmptyState(
      {required this.icon,
      required this.title,
      required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.pageHorizontal),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 64,
                color: context.colors.primaryText
                    .withValues(alpha: 0.3)),
            const SizedBox(height: AppSpacing.lg),
            Text(title,
                style: AppTextStyles.sectionTitle.copyWith(
                    color: context.colors.textPrimary),
                textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.sm),
            Text(subtitle,
                style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
