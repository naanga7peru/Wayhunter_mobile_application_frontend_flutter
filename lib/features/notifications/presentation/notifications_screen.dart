import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/friends/data/trip_invitations_api.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/features/notifications/data/notifications_api.dart';
import 'package:wayhunter_mobile/features/notifications/domain/notification_models.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';

const notificationsRoute = 'notifications.home';

// =====================================================
// NOTIFICATION CATEGORY DESIGN
// =====================================================

IconData _categoryIcon(NotificationCategory? category) {
  return switch (category) {
    NotificationCategory.trip => Icons.map_outlined,
    NotificationCategory.safety => Icons.shield_outlined,
    NotificationCategory.social => Icons.people_outline,
    NotificationCategory.hunter => Icons.gps_fixed_rounded,
    NotificationCategory.game => Icons.sports_esports_outlined,
    NotificationCategory.coins => Icons.monetization_on_outlined,
    NotificationCategory.voucher => Icons.confirmation_number_outlined,
    null => Icons.notifications_none_rounded,
  };
}

Color _categoryColor(NotificationCategory? category) {
  return switch (category) {
    NotificationCategory.trip => AuthBlue.blue,
    NotificationCategory.safety => const Color(0xFF158568),
    NotificationCategory.social => const Color(0xFF0088B5),
    NotificationCategory.hunter => AuthBlue.darkGold,
    NotificationCategory.game => const Color(0xFF6940A5),
    NotificationCategory.coins => AuthBlue.darkGold,
    NotificationCategory.voucher => const Color(0xFFC17A25),
    null => AuthBlue.blue,
  };
}

// =====================================================
// MAIN NOTIFICATION SCREEN
// =====================================================

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.plans,
    required this.invitations,
  });

  final NotificationsApi api;
  final TripPlansApi plans;
  final TripInvitationsApi invitations;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _unreadOnly = false;

  Future<void> _details(InboxItem item) async {
    final id = item.tripPlanId;

    await showDialog<void>(
      context: context,
      builder: (_) => _NotificationDetails(
        load: () async {
          if (id == null) return null;

          widget.api.requireCurrent();

          final plan = await widget.plans.get(id);

          widget.api.requireCurrent();

          if (DateUtils.dateOnly(
            DateTime.now(),
          ).isAfter(plan.information.end)) {
            return null;
          }

          return TripSummary(info: plan.information);
        },
      ),
    );
  }

  void _openPreferences() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: AuthBlue.pale,
          body: NotificationPreferencesScreen(api: widget.api),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthBlueBackground(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _NotificationHeader(
                    title: 'Notifications',
                    subtitle: 'Stay connected',
                    onSettings: _openPreferences,
                  ),
                ),

                const SizedBox(height: 14),

                const _AnimatedNotificationBell(),

                const SizedBox(height: 12),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: _NotificationFilter(
                    unreadOnly: _unreadOnly,
                    onChanged: (value) {
                      setState(() {
                        _unreadOnly = value;
                      });
                    },
                  ),
                ),

                const SizedBox(height: 14),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          backgroundColor: AuthBlue.pale,
                          appBar: AppBar(title: const Text('Trip invitations')),
                          body: FriendsScreen(api: widget.invitations),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.mail_outline_rounded),
                    label: const Text('Pending trip invitations'),
                  ),
                ),

                const SizedBox(height: 12),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                    child: _ServerPanel<InboxPage>(
                      label: 'notifications',
                      read: widget.api.inbox,
                      content: (context, page, run) {
                        final items = _unreadOnly
                            ? page.items
                                  .where((item) => !item.isRead)
                                  .toList(growable: false)
                            : page.items;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Your updates',
                                    style: TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),

                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF4D7),
                                    borderRadius: BorderRadius.circular(30),
                                    border: Border.all(color: AuthBlue.gold),
                                  ),
                                  child: Text(
                                    '${page.unreadCount} unread',
                                    style: const TextStyle(
                                      color: AuthBlue.darkGold,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 14),

                            if (items.isEmpty)
                              _NotificationEmpty(
                                title: _unreadOnly
                                    ? 'No unread notifications'
                                    : 'No notifications',
                                message: _unreadOnly
                                    ? 'You are all caught up.'
                                    : 'Your new updates will appear here.',
                              ),

                            for (int index = 0; index < items.length; index++)
                              Padding(
                                key: ValueKey(items[index].eventId),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _NotificationEntrance(
                                  index: index,
                                  child: _NotificationCard(
                                    item: items[index],
                                    onDetails: () => _details(items[index]),
                                    onMarkRead:
                                        items[index].isRead || run == null
                                        ? null
                                        : () => run(
                                            () => widget.api.markRead(
                                              items[index].eventId,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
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

// =====================================================
// PREMIUM CHAMPAGNE HEADER
// =====================================================

class _NotificationHeader extends StatelessWidget {
  const _NotificationHeader({
    required this.title,
    required this.subtitle,
    this.onSettings,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFFFF5DA), Color(0xFFDBEEFF)],
        ),
        border: Border.all(color: AuthBlue.gold, width: 1.1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22D4AF37),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          _NotificationIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AuthBlue.darkGold,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          if (onSettings != null)
            _NotificationIconButton(
              icon: Icons.settings_outlined,
              tooltip: 'Notification preferences',
              onPressed: onSettings!,
            )
          else
            const SizedBox(width: 42),
        ],
      ),
    );
  }
}

class _NotificationIconButton extends StatelessWidget {
  const _NotificationIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 42,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AuthBlue.blue,
          side: const BorderSide(color: AuthBlue.gold, width: 0.9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: Icon(icon, size: 21),
      ),
    );
  }
}

// =====================================================
// ANIMATED GOLDEN NOTIFICATION BELL
// =====================================================

class _AnimatedNotificationBell extends StatefulWidget {
  const _AnimatedNotificationBell();

  @override
  State<_AnimatedNotificationBell> createState() =>
      _AnimatedNotificationBellState();
}

class _AnimatedNotificationBellState extends State<_AnimatedNotificationBell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final time = _controller.value;

            final swing = time < 0.30
                ? math.sin(time * math.pi * 20) * 0.14 * (1 - time / 0.30)
                : 0.0;

            final pulse = (math.sin(time * math.pi * 2) + 1) / 2;

            return Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.92),
                border: Border.all(color: AuthBlue.gold, width: 1.8),
                boxShadow: [
                  BoxShadow(
                    color: AuthBlue.gold.withValues(alpha: 0.18 + pulse * 0.15),
                    blurRadius: 18 + pulse * 12,
                    spreadRadius: 2 + pulse * 3,
                  ),
                ],
              ),
              child: Center(
                child: Transform.rotate(
                  angle: swing,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              ),
            );
          },
          child: ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AuthBlue.lightGold, AuthBlue.gold, AuthBlue.darkGold],
            ).createShader(bounds),
            child: const Icon(
              Icons.notifications_rounded,
              size: 52,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================
// ALL / UNREAD FILTER
// =====================================================

class _NotificationFilter extends StatelessWidget {
  const _NotificationFilter({
    required this.unreadOnly,
    required this.onChanged,
  });

  final bool unreadOnly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 280);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuthBlue.gold.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          for (final unread in [false, true])
            Expanded(
              child: Semantics(
                selected: unreadOnly == unread,
                button: true,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onChanged(unread),
                    child: AnimatedContainer(
                      duration: duration,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: unreadOnly == unread
                            ? const LinearGradient(
                                colors: [AuthBlue.cyan, AuthBlue.blue],
                              )
                            : null,
                      ),
                      child: Text(
                        unread ? 'Unread' : 'All notifications',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: unreadOnly == unread
                              ? Colors.white
                              : AuthBlue.navy,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================
// NOTIFICATION ENTRANCE ANIMATION
// =====================================================

class _NotificationEntrance extends StatelessWidget {
  const _NotificationEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : Duration(milliseconds: 350 + math.min(index, 5) * 70),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

// =====================================================
// REAL NOTIFICATION CARD
// =====================================================

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.onDetails,
    this.onMarkRead,
  });

  final InboxItem item;
  final VoidCallback onDetails;
  final VoidCallback? onMarkRead;

  @override
  Widget build(BuildContext context) {
    final accent = _categoryColor(item.category);

    final local = item.createdAtUtc.toLocal();

    final localizations = MaterialLocalizations.of(context);

    final date = localizations.formatMediumDate(local);

    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: item.isRead
              ? const [Colors.white, Color(0xFFF1F9FF)]
              : const [Colors.white, Color(0xFFFFF6DD)],
        ),
        border: Border.all(
          color: item.isRead ? const Color(0xFFCEE1EF) : AuthBlue.gold,
          width: item.isRead ? 1 : 1.4,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12314F70),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  color: accent.withValues(alpha: 0.11),
                ),
                child: Icon(
                  _categoryIcon(item.category),
                  color: accent,
                  size: 25,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      '$date | $time',
                      style: const TextStyle(
                        color: Color(0xFF536B7A),
                        fontSize: 11,
                      ),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      item.isRead ? 'Read' : 'Unread',
                      style: TextStyle(
                        color: item.isRead
                            ? const Color(0xFF536B7A)
                            : AuthBlue.darkGold,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),

              if (!item.isRead)
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: const BoxDecoration(
                    color: AuthBlue.gold,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x55D4AF37), blurRadius: 8),
                    ],
                  ),
                ),
            ],
          ),

          const SizedBox(height: 9),

          Divider(color: AuthBlue.gold.withValues(alpha: 0.20)),

          Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: onDetails,
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('View details'),
                style: TextButton.styleFrom(
                  foregroundColor: AuthBlue.blue,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              if (!item.isRead)
                TextButton.icon(
                  onPressed: onMarkRead,
                  icon: const Icon(Icons.done_all_rounded, size: 17),
                  label: const Text('Mark as read'),
                  style: TextButton.styleFrom(
                    foregroundColor: AuthBlue.darkGold,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// =====================================================
// NOTIFICATION PREFERENCES SCREEN
// =====================================================

class NotificationPreferencesScreen extends StatelessWidget {
  const NotificationPreferencesScreen({super.key, required this.api});

  final NotificationsApi api;

  @override
  Widget build(BuildContext context) {
    return AuthBlueBackground(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _NotificationHeader(
                    title: 'Notification Preferences',
                    subtitle: 'Manage your updates',
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _PreferencesHero(),

                        const SizedBox(height: 20),

                        const AuthGlassCard(
                          child: Text(
                            'Choose which categories may send push notifications. Your inbox remains available.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AuthBlue.navy,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        _ServerPanel<List<NotificationPreference>>(
                          label: 'preferences',
                          read: api.preferences,
                          content: (_, choices, run) {
                            if (choices.isEmpty) {
                              return const _NotificationEmpty(
                                title: 'No notification preferences available',
                                message:
                                    'Preferences will appear when available.',
                              );
                            }

                            return AuthGlassCard(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                children: [
                                  for (
                                    int index = 0;
                                    index < choices.length;
                                    index++
                                  ) ...[
                                    _PreferenceTile(
                                      preference: choices[index],
                                      onChanged: run == null
                                          ? null
                                          : (enabled) => run(
                                              () => api.updatePreference(
                                                choices[index].category,
                                                enabled,
                                              ),
                                            ),
                                    ),

                                    if (index < choices.length - 1)
                                      Divider(
                                        color: AuthBlue.gold.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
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

class _PreferencesHero extends StatelessWidget {
  const _PreferencesHero();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Image.asset(
          'assets/images/branding/wayhunter_logo.png',
          width: 210,
          height: 100,
          fit: BoxFit.contain,
          semanticLabel: 'Official Wayhunter logo',
          errorBuilder: (_, _, _) => const Icon(
            Icons.settings_outlined,
            size: 64,
            color: AuthBlue.blue,
          ),
        ),

        const SizedBox(height: 12),

        const Text(
          'Make it yours',
          style: TextStyle(
            color: AuthBlue.navy,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

class _PreferenceTile extends StatelessWidget {
  const _PreferenceTile({required this.preference, this.onChanged});

  final NotificationPreference preference;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = _categoryColor(preference.category);

    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      secondary: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          _categoryIcon(preference.category),
          color: accent,
          size: 24,
        ),
      ),
      title: Text(
        preference.category.label,
        style: const TextStyle(
          color: AuthBlue.navy,
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        preference.pushEnabled ? 'Enabled' : 'Disabled',
        style: TextStyle(
          color: preference.pushEnabled
              ? AuthBlue.darkGold
              : const Color(0xFF64748B),
          fontSize: 11,
        ),
      ),
      value: preference.pushEnabled,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: AuthBlue.gold,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: const Color(0xFFCBD5E1),
    );
  }
}

// =====================================================
// REAL SERVER READ / WRITE HANDLING
// =====================================================

typedef _RunWrite = void Function(Future<void> Function());

class _ServerPanel<T extends Object> extends StatefulWidget {
  const _ServerPanel({
    required this.label,
    required this.read,
    required this.content,
  });

  final String label;

  final Future<T> Function() read;

  final Widget Function(BuildContext, T, _RunWrite?) content;

  @override
  State<_ServerPanel<T>> createState() => _ServerPanelState<T>();
}

class _ServerPanelState<T extends Object> extends State<_ServerPanel<T>> {
  T? _data;
  ApiException? _error;

  bool _busy = false;
  bool _unexpectedError = false;

  @override
  void initState() {
    super.initState();

    _load();
  }

  Future<void> _load([Future<void> Function()? write]) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _unexpectedError = false;
    });

    try {
      if (write != null) {
        await write();
      }

      final result = await widget.read();

      if (!mounted) return;

      setState(() {
        _data = result;
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error;

        if (error.kind == ApiError.unauthorized ||
            error.kind == ApiError.forbidden) {
          _data = null;
        }
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _unexpectedError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  String _errorMessage(ApiException error) {
    return switch (error.kind) {
      ApiError.unauthorized ||
      ApiError.forbidden => 'Your account cannot access this information.',

      ApiError.unavailable ||
      ApiError.server => 'The notification service is unavailable.',

      ApiError.network ||
      ApiError.timeout => 'Check your connection and try again.',

      ApiError.notFound => 'This item is no longer available.',

      _ =>
        'The request could not be confirmed. Refresh before making another change.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final error = _error;

    final hasError = error != null || _unexpectedError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy) ...[
          _NotificationLoading(label: 'Loading ${widget.label}'),

          const SizedBox(height: 14),
        ],

        if (hasError) ...[
          _NotificationError(
            title: 'Could not refresh ${widget.label}',
            message: error != null
                ? _errorMessage(error)
                : 'An unexpected error occurred. Please try again.',
            onRetry: () {
              _load();
            },
          ),

          const SizedBox(height: 14),
        ] else if (!_busy) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                _load();
              },
              icon: const Icon(Icons.refresh_rounded, size: 19),
              label: const Text('Refresh'),
              style: TextButton.styleFrom(foregroundColor: AuthBlue.blue),
            ),
          ),

          const SizedBox(height: 5),
        ],

        if (data != null)
          widget.content(
            context,
            data,
            _busy || hasError
                ? null
                : (write) {
                    _load(write);
                  },
          ),
      ],
    );
  }
}

// =====================================================
// PREMIUM LOADING STATE
// =====================================================

class _NotificationLoading extends StatelessWidget {
  const _NotificationLoading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return AuthGlassCard(
      child: Column(
        children: [
          const SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              color: AuthBlue.gold,
              strokeWidth: 3,
            ),
          ),

          const SizedBox(height: 16),

          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// PREMIUM EMPTY STATE
// =====================================================

class _NotificationEmpty extends StatelessWidget {
  const _NotificationEmpty({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return AuthGlassCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5DA),
              shape: BoxShape.circle,
              border: Border.all(color: AuthBlue.gold),
            ),
            child: const Icon(
              Icons.notifications_none_rounded,
              color: AuthBlue.darkGold,
              size: 40,
            ),
          ),

          const SizedBox(height: 18),

          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 10),

          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF536B7A),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// PREMIUM API ERROR STATE
// =====================================================

class _NotificationError extends StatelessWidget {
  const _NotificationError({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AuthGlassCard(
      padding: const EdgeInsets.all(23),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Colors.white, Color(0xFFFFEDD0)],
                ),
                border: Border.all(color: AuthBlue.gold, width: 1.3),
              ),
              child: const Icon(
                Icons.sync_problem_rounded,
                color: AuthBlue.darkGold,
                size: 39,
              ),
            ),
          ),

          const SizedBox(height: 19),

          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 12),

          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF536B7A),
              fontSize: 14,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 24),

          AuthAnimatedPrimaryButton(label: 'Retry', onPressed: onRetry),
        ],
      ),
    );
  }
}

// =====================================================
// REAL NOTIFICATION DETAILS
// =====================================================

class _NotificationDetails extends StatefulWidget {
  const _NotificationDetails({required this.load});

  final Future<Widget?> Function() load;

  @override
  State<_NotificationDetails> createState() => _NotificationDetailsState();
}

class _NotificationDetailsState extends State<_NotificationDetails> {
  late final _detail = widget.load();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFFF7FCFF),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AuthBlue.gold, width: 1.2),
      ),
      scrollable: true,
      title: const Row(
        children: [
          Icon(Icons.notifications_outlined, color: AuthBlue.darkGold),

          SizedBox(width: 10),

          Expanded(
            child: Text(
              'Notification details',
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
      content: FutureBuilder<Widget?>(
        future: _detail,
        builder: (_, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _NotificationLoading(
              label: 'Checking notification destination',
            );
          }

          return snapshot.data ??
              const Text(
                'This notification destination is unavailable.',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 14,
                  height: 1.5,
                ),
              );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AuthBlue.blue),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
