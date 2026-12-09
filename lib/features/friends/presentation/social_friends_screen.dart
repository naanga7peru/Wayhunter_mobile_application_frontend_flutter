import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/friends/data/user_follows_api.dart';

class SocialFriendsScreen extends StatelessWidget {
  const SocialFriendsScreen({super.key, required this.api});
  final UserFollowsApi api;

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const AuthBrand(compact: true),
              const SizedBox(height: 16),
              const Text(
                'Friends',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Connect and plan trips together.',
                style: TextStyle(color: AuthBlue.navy),
              ),
              const SizedBox(height: 20),
              for (final (label, icon, kind) in [
                ('Followers', Icons.people_outline, 'followers'),
                ('Following', Icons.person_add_alt_outlined, 'following'),
                ('Find friends', Icons.search, 'search'),
                ('Friend requests', Icons.mail_outline, 'requests'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _SocialEntrance(
                    child: AuthGlassCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 6,
                        ),
                        leading: Icon(icon, color: AuthBlue.blue),
                        title: Text(
                          label,
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: AuthBlue.gold,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _PeopleScreen(
                              api: api,
                              kind: kind,
                              title: label,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              const AuthGlassCard(
                child: Text(
                  'Trip invitations are available from a saved trip.',
                  style: TextStyle(color: AuthBlue.navy),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PeopleScreen extends StatefulWidget {
  const _PeopleScreen({
    required this.api,
    required this.kind,
    required this.title,
  });
  final UserFollowsApi api;
  final String kind;
  final String title;
  @override
  State<_PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<_PeopleScreen> {
  final _search = TextEditingController();
  FollowPage? _result;
  String? _error;
  int _page = 1;
  int _offset = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.kind != 'search') _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    if (_loading) return;
    if (widget.kind == 'search' && _search.text.trim().length < 2) {
      setState(() => _error = 'Enter at least 2 characters to find friends.');
      return;
    }
    final next = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = widget.kind == 'search'
          ? await widget.api.search(_search.text, page: next)
          : await widget.api.list(widget.kind, page: next);
      if (mounted) {
        setState(() {
          _result = response;
          _page = next;
          _offset = 0;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _error = 'Could not load people. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(FollowPerson person) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PersonScreen(
          api: widget.api,
          person: person,
          request: widget.kind == 'requests',
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AuthBlueBackground(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, color: AuthBlue.navy),
                  ),
                  const Expanded(child: AuthBrand(compact: true)),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.title,
                style: const TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (widget.kind == 'search') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: authInputDecoration(
                          'Search people',
                          Icons.search,
                          hint: 'At least 2 characters',
                        ),
                        onSubmitted: (_) => _load(page: 1),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Search',
                      onPressed: _loading ? null : () => _load(page: 1),
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ],
                ),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: AuthGlassCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AuthBlue.navy),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _load(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, size) {
                    final people = _result?.items ?? [];
                    final visible = (size.maxHeight / 66).floor().clamp(1, 20);
                    return Column(
                      children: [
                        for (final person in people.skip(_offset).take(visible))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _SocialEntrance(
                              key: ValueKey(person.id),
                              child: AuthGlassCard(
                                padding: EdgeInsets.zero,
                                child: ListTile(
                                  dense: true,
                                  leading: _SocialAvatar(name: person.name),
                                  title: Text(
                                    person.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AuthBlue.navy,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    color: AuthBlue.gold,
                                  ),
                                  onTap: () => _open(person),
                                ),
                              ),
                            ),
                          ),
                        if (_result != null && people.isEmpty)
                          Expanded(
                            child: _SocialEmptyState(
                              message: switch (widget.kind) {
                                'followers' => 'No followers yet.',
                                'following' =>
                                  'You are not following anyone yet.',
                                'requests' => 'No friend requests right now.',
                                _ => 'No people match this search.',
                              },
                            ),
                          ),
                        if (_result == null && !_loading && _error == null)
                          const Expanded(
                            child: _SocialEmptyState(
                              message:
                                  'Search by name to find people on Wayhunter.',
                            ),
                          ),
                        const Spacer(),
                        if (people.isNotEmpty)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              TextButton(
                                onPressed: _offset > 0
                                    ? () => setState(
                                        () => _offset = (_offset - visible)
                                            .clamp(0, 20),
                                      )
                                    : _page > 1 && !_loading
                                    ? () => _load(page: _page - 1)
                                    : null,
                                child: const Text('Previous'),
                              ),
                              Text(
                                '$_page · ${_offset + 1}-${(_offset + visible).clamp(0, people.length)}',
                              ),
                              TextButton(
                                onPressed: _offset + visible < people.length
                                    ? () => setState(() => _offset += visible)
                                    : _result?.hasMore == true && !_loading
                                    ? () => _load(page: _page + 1)
                                    : null,
                                child: const Text('Next'),
                              ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PersonScreen extends StatefulWidget {
  const _PersonScreen({
    required this.api,
    required this.person,
    required this.request,
  });
  final UserFollowsApi api;
  final FollowPerson person;
  final bool request;
  @override
  State<_PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<_PersonScreen> {
  late Future<PublicFollowProfile> _profile = widget.api.profile(
    widget.person.id,
  );
  bool _busy = false;
  String? _error;

  Future<void> _act(Future<void> Function(String) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var saved = false;
    try {
      await action(widget.person.id);
      saved = true;
      if (!mounted) return;
      if (widget.request) {
        Navigator.pop(context);
      } else {
        final updated = await widget.api.profile(widget.person.id);
        if (mounted) setState(() => _profile = Future.value(updated));
      }
    } on ApiException {
      if (mounted) {
        setState(
          () => _error = saved
              ? 'Follow updated, but the profile could not refresh. Go back and reopen it.'
              : 'Could not update follow. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AuthBlueBackground(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Expanded(child: AuthBrand(compact: true)),
                ],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: FutureBuilder<PublicFollowProfile>(
                    future: _profile,
                    builder: (_, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return TextButton(
                          onPressed: () => setState(
                            () =>
                                _profile = widget.api.profile(widget.person.id),
                          ),
                          child: const Text('Could not load profile. Retry'),
                        );
                      }
                      final profile = snapshot.requireData;
                      return _SocialEntrance(
                        child: AuthGlassCard(
                          child: Column(
                            children: [
                              _SocialAvatar(
                                name: profile.person.name,
                                avatarUrl: profile.avatarUrl,
                                size: 82,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                profile.person.name,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: AuthBlue.navy,
                                ),
                              ),
                              if (profile.bio?.trim().isNotEmpty == true) ...[
                                const SizedBox(height: 8),
                                Text(
                                  profile.bio!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: AuthBlue.navy),
                                ),
                              ],
                              if (!widget.request) ...[
                                const SizedBox(height: 12),
                                Text(
                                  switch (profile.status) {
                                    'following' => 'Following',
                                    'pending' => 'Follow request sent',
                                    _ => 'Not following',
                                  },
                                  style: const TextStyle(
                                    color: AuthBlue.blue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (_error != null) ...[
                AuthGlassCard(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AuthBlue.navy),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (widget.request) ...[
                RoyalGoldButton(
                  label: 'Accept',
                  loading: _busy,
                  onPressed: _busy ? null : () => _act(widget.api.accept),
                ),
                const SizedBox(height: 8),
                AuthSecondaryButton(
                  label: 'Decline',
                  onPressed: _busy ? null : () => _act(widget.api.decline),
                ),
              ] else
                FutureBuilder<PublicFollowProfile>(
                  future: _profile,
                  builder: (_, snapshot) {
                    if (_busy) {
                      return const RoyalGoldButton(
                        label: 'Updating follow',
                        onPressed: null,
                        loading: true,
                      );
                    }
                    if (!snapshot.hasData) return const SizedBox.shrink();
                    final status = snapshot.data!.status;
                    final follows =
                        status == 'following' || status == 'pending';
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: RoyalGoldButton(
                        key: ValueKey(status),
                        onPressed: () => _act(
                          follows ? widget.api.unfollow : widget.api.follow,
                        ),
                        label: status == 'pending'
                            ? 'Cancel follow request'
                            : follows
                            ? 'Following · Unfollow'
                            : 'Follow',
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SocialAvatar extends StatelessWidget {
  const _SocialAvatar({required this.name, this.avatarUrl, this.size = 42});

  final String name;
  final String? avatarUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials = parts
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final url = avatarUrl?.trim();
    final uri = url == null ? null : Uri.tryParse(url);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AuthBlue.pale,
        border: Border.all(color: AuthBlue.gold, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x33438CD5), blurRadius: 10)],
      ),
      padding: const EdgeInsets.all(2),
      child: ClipOval(
        child: uri != null && (uri.scheme == 'https' || uri.scheme == 'http')
            ? Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _initials(initials),
              )
            : _initials(initials),
      ),
    );
  }

  Widget _initials(String initials) => Center(
    child: Text(
      initials.isEmpty ? '?' : initials,
      style: TextStyle(
        color: AuthBlue.navy,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.33,
      ),
    ),
  );
}

class _SocialEntrance extends StatelessWidget {
  const _SocialEntrance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: ImperialDesign.motionEnabled(context)
        ? const Duration(milliseconds: 240)
        : Duration.zero,
    curve: Curves.easeOutCubic,
    builder: (_, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 12 * (1 - value)),
        child: child,
      ),
    ),
    child: child,
  );
}

class _SocialEmptyState extends StatelessWidget {
  const _SocialEmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: AuthGlassCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people_outline, color: AuthBlue.blue, size: 36),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AuthBlue.navy),
          ),
        ],
      ),
    ),
  );
}
