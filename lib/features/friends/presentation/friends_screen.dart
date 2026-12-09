import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/features/friends/data/trip_invitations_api.dart';
import 'package:wayhunter_mobile/features/friends/data/user_follows_api.dart';
import 'package:wayhunter_mobile/features/friends/presentation/social_friends_screen.dart';
import 'package:wayhunter_mobile/features/friends/domain/trip_invitation.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const friendsRoute = 'friends.home';
const tripFriendsRoute = 'friends.trip';

String _invitationError(ApiException error) => switch (error.kind) {
  ApiError.unauthorized => 'Sign in again to access trip invitations.',
  ApiError.forbidden =>
    'This account is not allowed to perform that invitation action.',
  ApiError.notFound => 'The trip or invitation is no longer available.',
  ApiError.conflict =>
    'The invitation may have changed, or the recipient is not eligible.',
  ApiError.server || ApiError.unavailable =>
    'Trip invitations are unavailable from the server right now.',
  ApiError.network || ApiError.timeout =>
    'The server response could not be confirmed. Check your connection.',
  _ => 'The server could not confirm this invitation request.',
};

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.api,
    this.trip,
    this.socialApi,
  });

  final TripInvitationsApi api;
  final TripPlanRef? trip;
  final UserFollowsApi? socialApi;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _recipient = TextEditingController();
  final _senderProfiles = <String, Future<PublicFollowProfile>>{};
  UserFollowsApi? _profileApi;
  List<TripInvitation>? _pending;
  String? _loadError;
  String? _sendMessage;
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();
    if (services != null && _profileApi == null) {
      _profileApi = UserFollowsApi(services.api, services.session);
    }
  }

  Future<PublicFollowProfile>? _senderProfile(String id) {
    final api = _profileApi;
    return api == null
        ? null
        : _senderProfiles.putIfAbsent(id, () => api.profile(id));
  }

  @override
  void dispose() {
    _recipient.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _pending = null;
      _loadError = null;
    });
    try {
      final pending = await widget.api.pending();
      if (mounted) setState(() => _pending = pending);
    } on ApiException catch (error) {
      if (mounted) setState(() => _loadError = _invitationError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final id = _recipient.text.trim();
    if (!isInvitationGuid(id) || id.toLowerCase() == widget.api.ownerId) {
      setState(
        () => _sendMessage = 'Enter the User ID of another Wayhunter account.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _sendMessage = null;
    });
    try {
      await widget.api.send(widget.trip!, UserRef(id));
      if (!mounted) return;
      _recipient.clear();
      setState(
        () => _sendMessage =
            'Invitation sent. The server confirmed it is pending.',
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _sendMessage = _invitationError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _open(TripInvitation item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
          body: _InvitationDetails(
            api: widget.api,
            item: item,
            senderProfile: _senderProfile(item.sender.id),
          ),
        ),
      ),
    );
    if (mounted) await _load();
  }

  Widget _invitation(TripInvitation item, {required bool sent}) =>
      _InvitationEntrance(
        child: AuthGlassCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 8,
            ),
            leading: sent
                ? const Icon(Icons.outgoing_mail, color: AuthBlue.blue)
                : _InvitationAvatar(profile: _senderProfile(item.sender.id)),
            title: sent
                ? Text(item.recipient.id)
                : _InvitationSenderName(
                    senderId: item.sender.id,
                    profile: _senderProfile(item.sender.id),
                  ),
            subtitle: Text(
              sent
                  ? 'Last confirmed: ${item.status.label}'
                  : 'Trip invitation · ${item.status.label}',
            ),
            trailing: const Icon(Icons.chevron_right, color: AuthBlue.gold),
            onTap: _sending ? null : () => _open(item),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.trip != null && widget.socialApi != null) {
      return _TripFriendsScreen(
        trip: widget.trip!,
        invitations: widget.api,
        socialApi: widget.socialApi!,
      );
    }
    if (widget.trip == null && widget.socialApi != null) {
      return SocialFriendsScreen(api: widget.socialApi!);
    }
    final trip = widget.trip;
    final pending = _pending;
    return PopScope(
      canPop: !_sending,
      child: AuthBlueBackground(
        child: TripContent(
          title: 'Trip invitations',
          children: [
            const AuthBrand(compact: true),
            const Text(
              'Plan together with people you trust.',
              style: TextStyle(color: AuthBlue.navy, fontSize: 16),
            ),
            if (trip == null)
              const SizedBox.shrink()
            else ...[
              const WayhunterHeader(title: 'Invite to this trip'),
              const Text(
                'Enter a known Wayhunter User ID. The server checks eligibility before sending.',
              ),
              WayhunterTextField(
                label: 'Recipient User ID',
                controller: _recipient,
                enabled: !_sending,
              ),
              WayhunterButton.primary(
                label: 'Send invitation',
                onPressed: _sending ? null : _send,
              ),
              if (_sending)
                const WayhunterLoadingView(label: 'Sending invitation'),
              if (_sendMessage case final message?)
                Semantics(liveRegion: true, child: Text(message)),
              const WayhunterHeader(title: 'Invitations sent here'),
              const Text(
                'Only receipts confirmed in this sign-in session are shown. A trip participant roster is unavailable.',
              ),
              for (final item in widget.api.sentFor(trip))
                _invitation(item, sent: true),
            ],
            const Text(
              'Pending trip invitations',
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (_loading)
              const WayhunterLoadingView(label: 'Loading invitations')
            else if (_loadError case final error?)
              WayhunterErrorView(
                title: 'Could not load invitations',
                message: error,
                onRetry: _load,
              )
            else if (pending != null) ...[
              if (pending.isEmpty)
                const WayhunterEmptyView(title: 'No pending trip invitations'),
              for (final item in pending) _invitation(item, sent: false),
              WayhunterButton.secondary(
                label: 'Refresh invitations',
                onPressed: _load,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Selects real accounts from the signed-in user's Following list and sends
/// each invitation through the saved-trip invitation endpoint.
class _TripFriendsScreen extends StatefulWidget {
  const _TripFriendsScreen({
    required this.trip,
    required this.invitations,
    required this.socialApi,
  });

  final TripPlanRef trip;
  final TripInvitationsApi invitations;
  final UserFollowsApi socialApi;

  @override
  State<_TripFriendsScreen> createState() => _TripFriendsScreenState();
}

class _TripFriendsScreenState extends State<_TripFriendsScreen> {
  final _search = TextEditingController();
  FollowPage? _following;
  final Set<String> _selected = {};
  String? _error;
  String? _message;
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.socialApi.list('following');
      if (mounted) setState(() => _following = response);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = _invitationError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    if (_sending || _selected.isEmpty) return;
    setState(() {
      _sending = true;
      _message = null;
      _error = null;
    });
    var sent = 0;
    final failed = <String>[];
    for (final id in _selected.toList()) {
      try {
        await widget.invitations.send(widget.trip, UserRef(id));
        sent++;
      } on ApiException {
        failed.add(id);
      }
    }
    if (mounted) {
      setState(() {
        if (failed.isEmpty) {
          _message =
              '$sent invitation${sent == 1 ? '' : 's'} confirmed by the server.';
          _selected.clear();
        } else {
          _error =
              '$sent sent; ${failed.length} could not be confirmed. Retry the remaining selection.';
          _selected.removeWhere((id) => !failed.contains(id));
        }
      });
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final all = _following?.items ?? const <FollowPerson>[];
    final query = _search.text.trim().toLowerCase();
    final people = all
        .where((person) => person.name.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      body: AuthBlueBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back, color: AuthBlue.navy),
                    ),
                    const Expanded(child: AuthBrand(compact: true)),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'TRAVELLER',
                  style: TextStyle(
                    color: AuthBlue.blue,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
                const Text(
                  'Add Friends',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Text(
                  'Choose people to invite to this trip.',
                  style: TextStyle(color: AuthBlue.navy),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: AuthGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.people_outline, color: AuthBlue.blue),
                            SizedBox(width: 10),
                            Text(
                              'Friends',
                              style: TextStyle(
                                color: AuthBlue.navy,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _search,
                          enabled: !_sending,
                          onChanged: (_) => setState(() {}),
                          decoration: authInputDecoration(
                            'Search your friends',
                            Icons.search,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_loading) const LinearProgressIndicator(),
                        if (_error != null)
                          TextButton.icon(
                            onPressed: _sending ? null : _load,
                            icon: const Icon(Icons.refresh),
                            label: Text('$_error  Retry'),
                          ),
                        Expanded(
                          child: _loading
                              ? const SizedBox.shrink()
                              : people.isEmpty
                              ? Center(
                                  child: Text(
                                    all.isEmpty
                                        ? 'You are not following anyone yet.'
                                        : 'No matching people.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AuthBlue.navy,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: people.length,
                                  separatorBuilder: (_, _) => const Divider(
                                    height: 1,
                                    color: AuthBlue.mist,
                                  ),
                                  itemBuilder: (context, index) {
                                    final person = people[index];
                                    final selected = _selected.contains(
                                      person.id,
                                    );
                                    return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: const CircleAvatar(
                                        backgroundColor: AuthBlue.mist,
                                        child: Icon(
                                          Icons.person_outline,
                                          color: AuthBlue.blue,
                                        ),
                                      ),
                                      title: Text(
                                        person.name,
                                        style: const TextStyle(
                                          color: AuthBlue.navy,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      subtitle: const Text('Following'),
                                      trailing: Icon(
                                        selected
                                            ? Icons.check_circle
                                            : Icons.circle_outlined,
                                        color: selected
                                            ? AuthBlue.blue
                                            : AuthBlue.navy,
                                      ),
                                      onTap: _sending
                                          ? null
                                          : () => setState(() {
                                              selected
                                                  ? _selected.remove(person.id)
                                                  : _selected.add(person.id);
                                            }),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _message!,
                      style: const TextStyle(color: AuthBlue.navy),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _sending || _selected.isEmpty ? null : _send,
                  style: authPrimaryStyle(),
                  icon: const Icon(Icons.send_outlined),
                  label: Text(
                    _sending
                        ? 'Sending invitations…'
                        : 'Send Invitations${_selected.isEmpty ? '' : ' (${_selected.length})'}',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InvitationDetails extends StatefulWidget {
  const _InvitationDetails({
    required this.api,
    required this.item,
    required this.senderProfile,
  });
  final TripInvitationsApi api;
  final TripInvitation item;
  final Future<PublicFollowProfile>? senderProfile;

  @override
  State<_InvitationDetails> createState() => _InvitationDetailsState();
}

class _InvitationDetailsState extends State<_InvitationDetails> {
  InvitationDecision? _decision;
  String? _error;
  bool _busy = false;

  Future<void> _decide(InvitationAction action) async {
    if (_busy || _decision != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.decide(widget.item, action);
      if (mounted) setState(() => _decision = result);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = _invitationError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final status = _decision?.status ?? item.status;
    final owner = widget.api.ownerId;
    final actions = status != InvitationStatus.pending
        ? <InvitationAction>[]
        : [
            if (item.recipient.id == owner) ...[
              InvitationAction.accept,
              InvitationAction.reject,
            ],
            if (item.sender.id == owner) InvitationAction.cancel,
          ];
    return PopScope(
      canPop: !_busy,
      child: AuthBlueBackground(
        child: TripContent(
          title: 'Invitation details',
          children: [
            const AuthBrand(compact: true),
            _InvitationEntrance(
              child: AuthGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _InvitationAvatar(
                          profile: widget.senderProfile,
                          size: 54,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Invited by',
                                style: TextStyle(color: AuthBlue.blue),
                              ),
                              _InvitationSenderName(
                                senderId: item.sender.id,
                                profile: widget.senderProfile,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Chip(
                      label: Text(status.label),
                      backgroundColor: const Color(0xFFFFF5D9),
                      side: const BorderSide(color: AuthBlue.gold),
                    ),
                    const Divider(height: 26),
                    const Text(
                      'Trip reference',
                      style: TextStyle(color: AuthBlue.blue),
                    ),
                    SelectableText(
                      item.plan.id,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Received',
                      style: TextStyle(color: AuthBlue.blue),
                    ),
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(item.createdAtUtc.toLocal()),
                      style: const TextStyle(color: AuthBlue.navy),
                    ),
                  ],
                ),
              ),
            ),
            if (_decision?.memberId case final member?) ...[
              AuthGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Trip membership confirmed',
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SelectableText('Member ID $member'),
                    const Text('GPS sharing requires separate consent.'),
                  ],
                ),
              ),
            ],
            if (_busy) const WayhunterLoadingView(label: 'Updating invitation'),
            if (_error case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            for (final action in actions)
              action == InvitationAction.accept
                  ? WayhunterButton.primary(
                      label: action.label,
                      onPressed: _busy ? null : () => _decide(action),
                    )
                  : WayhunterButton.secondary(
                      label: action == InvitationAction.reject
                          ? 'Decline invitation'
                          : action.label,
                      onPressed: _busy ? null : () => _decide(action),
                    ),
          ],
        ),
      ),
    );
  }
}

class _InvitationEntrance extends StatelessWidget {
  const _InvitationEntrance({required this.child});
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

class _InvitationSenderName extends StatelessWidget {
  const _InvitationSenderName({required this.senderId, required this.profile});
  final String senderId;
  final Future<PublicFollowProfile>? profile;

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicFollowProfile>(
    future: profile,
    builder: (context, snapshot) => Text(
      snapshot.hasData ? snapshot.data!.person.name : senderId,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: AuthBlue.navy,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _InvitationAvatar extends StatelessWidget {
  const _InvitationAvatar({required this.profile, this.size = 44});
  final Future<PublicFollowProfile>? profile;
  final double size;

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicFollowProfile>(
    future: profile,
    builder: (context, snapshot) {
      final name = snapshot.data?.person.name ?? '';
      final url = snapshot.data?.avatarUrl;
      final uri = url == null ? null : Uri.tryParse(url);
      final validImage =
          uri != null && (uri.scheme == 'https' || uri.scheme == 'http');
      final initials = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AuthBlue.pale,
          border: Border.all(color: AuthBlue.gold, width: 2),
          boxShadow: const [
            BoxShadow(color: Color(0x33438CD5), blurRadius: 10),
          ],
        ),
        child: ClipOval(
          child: validImage
              ? Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Center(child: Text(initials)),
                )
              : Center(
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
        ),
      );
    },
  );
}
