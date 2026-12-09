import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_gate.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/profile/data/my_password_api.dart';
import 'package:wayhunter_mobile/features/profile/presentation/password_change_screen.dart';
import 'package:wayhunter_mobile/features/notifications/data/notifications_api.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';

const settingsRoute = 'settings.home';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.permissions,
    required this.notifications,
    this.password,
  });

  final DevicePermissions permissions;
  final NotificationsApi notifications;
  final MyPasswordApi? password;

  void _open(BuildContext context, Widget body) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) {
          if (body is PasswordChangeScreen) {
            return body;
          }

          if (body is NotificationPreferencesScreen) {
            return Scaffold(backgroundColor: AuthBlue.pale, body: body);
          }

          if (body is _InfoScreen) {
            return Scaffold(
              backgroundColor: AuthBlue.pale,
              appBar: AppBar(
                backgroundColor: AuthBlue.pale,
                foregroundColor: AuthBlue.navy,
                centerTitle: true,
                title: Image.asset(
                  'assets/images/branding/wayhunter_logo.png',
                  width: 145,
                  height: 48,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
              body: body,
            );
          }

          return Scaffold(
            backgroundColor: AuthBlue.pale,
            appBar: AppBar(
              backgroundColor: AuthBlue.pale,
              foregroundColor: AuthBlue.navy,
              centerTitle: true,
              title: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                width: 145,
                height: 48,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
            ),
            body: Theme(
              data: Theme.of(context).copyWith(
                colorScheme: ColorScheme.fromSeed(seedColor: AuthBlue.blue),
              ),
              child: AuthBlueBackground(child: body),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthBrand(compact: true),
              const SizedBox(height: 18),
              const Text(
                'Settings',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              AuthGlassCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (label, icon, screen) in <(String, IconData, Widget)>[
                      (
                        'Security and password',
                        Icons.lock_outline,
                        password == null
                            ? const _AccountSecurity()
                            : PasswordChangeScreen(api: password!),
                      ),
                      ('Language', Icons.language, const _LanguageSettings()),
                      (
                        'Privacy & Permissions',
                        Icons.privacy_tip_outlined,
                        _PrivacySettings(permissions: permissions),
                      ),
                      (
                        'My contacts',
                        Icons.contacts_outlined,
                        const _InfoScreen(
                          title: 'My contacts',
                          icon: Icons.person_outline,
                          message: 'Contact access is managed on your device.',
                        ),
                      ),
                      (
                        'Notification preferences',
                        Icons.notifications_outlined,
                        NotificationPreferencesScreen(api: notifications),
                      ),
                      ('Help & About', Icons.info_outline, const _HelpAbout()),
                      (
                        'About Wayhunter',
                        Icons.explore_outlined,
                        const _InfoScreen(
                          title: 'About Wayhunter',
                          icon: Icons.explore_outlined,
                          message:
                              'Trip planning, local discoveries and location challenges across Sri Lanka.',
                        ),
                      ),
                      (
                        'Delete account',
                        Icons.warning_amber_outlined,
                        const _InfoScreen(
                          title: 'Delete account?',
                          icon: Icons.warning_amber_outlined,
                          message:
                              'Account deletion requests are unavailable from this app.',
                        ),
                      ),
                    ])
                      ListTile(
                        dense: true,
                        leading: Icon(icon, color: AuthBlue.blue),
                        title: Text(label),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(context, screen),
                      ),
                    const Divider(height: 1),
                    const AuthSignOutTile(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _InfoScreen extends StatelessWidget {
  const _InfoScreen({
    required this.title,
    required this.icon,
    required this.message,
  });
  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            AuthGlassCard(
              child: Column(
                children: [
                  Icon(icon, color: AuthBlue.blue, size: 45),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontWeight: FontWeight.w900,
                      fontSize: 23,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AuthBlue.navy),
                  ),
                ],
              ),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: authPrimaryStyle(),
              child: const Text('Back to settings'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AccountSecurity extends StatelessWidget {
  const _AccountSecurity();

  @override
  Widget build(BuildContext context) => const TripContent(
    title: 'Account & Security',
    children: [
      WayhunterSurfaceCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Password recovery'),
          subtitle: Text(
            'To reset a forgotten password, sign out and choose Forgot Password on Sign In.',
          ),
        ),
      ),
      WayhunterUnavailableView(
        title: 'Change password unavailable',
        message:
            'Changing the password from a signed-in session is unavailable.',
      ),
      WayhunterUnavailableView(
        title: 'Account deletion unavailable',
        message: 'Account deletion cannot be requested from this app.',
      ),
    ],
  );
}

class _LanguageSettings extends StatelessWidget {
  const _LanguageSettings();

  @override
  Widget build(BuildContext context) => const TripContent(
    title: 'Language settings',
    children: [
      Text('App interface: English'),
      WayhunterUnavailableView(
        title: 'Tamil and Sinhala unavailable',
        message: 'The app interface is currently available in English only.',
      ),
    ],
  );
}

class _PrivacySettings extends StatefulWidget {
  const _PrivacySettings({required this.permissions});
  final DevicePermissions permissions;

  @override
  State<_PrivacySettings> createState() => _PrivacySettingsState();
}

class _PrivacySettingsState extends State<_PrivacySettings> {
  List<DevicePermissionStatus>? _statuses;
  bool _checking = false;
  bool _failed = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _failed = false;
      _statuses = null;
    });
    try {
      final statuses = await Future.wait(
        DevicePermission.values.map(widget.permissions.check),
      );
      if (mounted) setState(() => _statuses = statuses);
    } on DeviceUnavailableException {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String _permissionLabel(DevicePermission permission) => switch (permission) {
    DevicePermission.location => 'Location',
    DevicePermission.camera => 'Camera',
    DevicePermission.microphone => 'Microphone',
  };

  String _statusLabel(DevicePermissionStatus status) => switch (status) {
    DevicePermissionStatus.granted => 'Allowed on this device',
    DevicePermissionStatus.denied => 'Denied on this device',
    DevicePermissionStatus.permanentlyDenied => 'Blocked on this device',
    DevicePermissionStatus.unavailable => 'Device status unavailable',
  };

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Privacy & Permissions',
    children: [
      const WayhunterHeader(title: 'Device permissions'),
      const Text(
        'Check the permissions reported by this device. To change a permission, use your device settings.',
      ),
      if (_checking)
        const WayhunterLoadingView(label: 'Checking device permissions'),
      if (_failed)
        WayhunterErrorView(
          title: 'Could not check device permissions',
          onRetry: _check,
        )
      else
        WayhunterButton.secondary(
          label: 'Check device permissions',
          onPressed: _checking ? null : _check,
        ),
      if (_statuses case final statuses?)
        WayhunterSurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, permission) in DevicePermission.values.indexed)
                ListTile(
                  title: Text(_permissionLabel(permission)),
                  subtitle: Text(_statusLabel(statuses[index])),
                ),
            ],
          ),
        ),
      const WayhunterUnavailableView(
        title: 'Trip GPS consent unavailable here',
        message:
            'Trip GPS sharing requires separate consent for a specific session. Accepting a trip invitation does not enable sharing.',
      ),
      const WayhunterUnavailableView(
        title: 'Account privacy and contact discovery unavailable',
        message:
            'Profile visibility and contact access cannot be changed here.',
      ),
    ],
  );
}

class _HelpAbout extends StatelessWidget {
  const _HelpAbout();

  @override
  Widget build(BuildContext context) => const TripContent(
    title: 'Help & About',
    children: [
      WayhunterSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            WayhunterHeader(title: 'Wayhunter'),
            Text(
              'Plan trips in Traveller, review invitations in Friends, and manage notification preferences from Settings.',
            ),
            Text('For a forgotten password, use Forgot Password on Sign In.'),
          ],
        ),
      ),
      WayhunterUnavailableView(title: 'In-app support unavailable'),
    ],
  );
}
