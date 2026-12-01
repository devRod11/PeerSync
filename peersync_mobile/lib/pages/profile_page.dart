import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/authenticated_user.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';

class ProfilePage extends StatefulWidget {
  final AuthenticatedUser user;

  const ProfilePage({
    super.key,
    required this.user,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _calendarConnected = false;
  bool _calendarLoading = false;
  bool _calendarStatusLoaded = false;


  String? _calendarError;

  bool get _isStudent =>
      widget.user.role.toLowerCase() == 'student';

  @override
  void initState() {
    super.initState();

    if (_isStudent) {
      _refreshCalendarStatus();
    }
  }

  String _getInitials(String? name) {
    if (name == null || name.trim().isEmpty) {
      return 'U';
    }

    final parts = name.trim().split(RegExp(r'\s+'));

    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  // ------------------------------------------------------------
  // PASSWORD & SECURITY
  // ------------------------------------------------------------

  Future<void> _showChangePasswordDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change Password'),
        content: const Text(
          'DEMO MODE: Changing your account password '
          'is unavailable in this demonstration. '
          'This option is displayed for interface '
          'demonstration purposes only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // GOOGLE CALENDAR
  // ------------------------------------------------------------

  Future<void> _refreshCalendarStatus({
    bool showMessage = false,
  }) async {
    if (_calendarLoading) return;

    setState(() {
      _calendarLoading = true;
      _calendarError = null;
    });

    try {
      final response = await ApiService.getGoogleCalendarStatus();

      if (!mounted) return;

      setState(() {
        _calendarConnected = response['connected'] == true;
        _calendarStatusLoaded = true;
      });

      if (_calendarConnected && showMessage) {
        _showMessage('Google Calendar is connected.');
        await _syncCalendar();
      } else if (showMessage) {
        _showMessage('Google Calendar is not connected yet.');
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _calendarError = error.toString();
      });

      if (showMessage) {
        _showMessage(
          'Unable to check Google Calendar status.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _calendarLoading = false;
        });
      }
    }
  }

  Future<void> _connectCalendar() async {
    setState(() {
      _calendarLoading = true;
      _calendarError = null;
    });

    try {
      final authorizationUrl =
          await ApiService.getGoogleCalendarAuthorizationUrl();

      final uri = Uri.parse(authorizationUrl);

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        throw Exception(
          'Could not open the Google authorization page.',
        );
      }

      if (!mounted) return;

      _showMessage(
        'Complete Google authorization in your browser. '
        'Return here and tap Refresh Status.',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _calendarError = error.toString();
        });

        _showMessage('Unable to connect Google Calendar.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _calendarLoading = false;
        });
      }
    }
  }

  Future<void> _syncCalendar() async {
    if (!_calendarConnected) {
      _showMessage(
        'Connect Google Calendar before synchronizing deadlines.',
      );
      return;
    }

    setState(() {
      _calendarLoading = true;
      _calendarError = null;
    });

    try {
      final response = await ApiService.syncGoogleCalendar();

      if (!mounted) return;

      final message = response['message']?.toString() ??
          'Calendar synchronization request completed.';

      _showMessage(message);
    } catch (error) {
      if (mounted) {
        setState(() {
          _calendarError = error.toString();
        });

        _showMessage('Calendar synchronization failed.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _calendarLoading = false;
        });
      }
    }
  }

  Future<void> _disconnectCalendar() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disconnect Google Calendar?'),
        content: const Text(
          'PeerSync will no longer be able to access or '
          'synchronize your Google Calendar. Existing '
          'calendar events may remain in your Google account.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _calendarLoading = true;
      _calendarError = null;
    });

    try {
      await ApiService.disconnectGoogleCalendar();

      if (!mounted) return;

      setState(() {
        _calendarConnected = false;
        _calendarStatusLoaded = true;
      });

      _showMessage('Google Calendar disconnected.');
    } catch (error) {
      if (mounted) {
        setState(() {
          _calendarError = error.toString();
        });

        _showMessage('Unable to disconnect Google Calendar.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _calendarLoading = false;
        });
      }
    }
  }

  Widget _buildCalendarSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Google Calendar'),

        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Tooltip(
                    message: 'Connect Google Calendar to synchronize '
                        'your project tasks and milestone deadlines.',
                    child: Icon(
                      Icons.calendar_month_outlined,
                      size: 30,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Deadline synchronization',
                          style: titleStyle,
                        ),
                        Text(
                          _calendarConnected
                              ? 'Your Google Calendar is connected.'
                              : 'Connect your Google account to '
                                  'synchronize project deadlines.',
                          style: subStyle,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _calendarConnected
                        ? Icons.check_circle
                        : Icons.info_outline,
                    color: _calendarConnected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),

              const SizedBox(height: 12),

              Text(
                !_calendarStatusLoaded
                    ? 'Checking connection status...'
                    : _calendarConnected
                        ? 'Status: Connected'
                        : 'Status: Not connected',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
              ),

              if (_calendarError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _calendarError!,
                  style: const TextStyle(
                    color: Colors.red,
                    fontSize: 12,
                  ),
                ),
              ],

              const SizedBox(height: 12),

              if (_calendarLoading)
                const Center(
                  child: CircularProgressIndicator(),
                )
              else if (!_calendarConnected) ...[
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: 'Connect Google Calendar',
                    onPressed: _connectCalendar,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlineButtonX(
                    label: 'Refresh Status',
                    onPressed: () => _refreshCalendarStatus(
                      showMessage: true,
                    ),
                  ),
                ),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: 'Sync Deadlines',
                    onPressed: _syncCalendar,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlineButtonX(
                    label: 'Refresh Status',
                    onPressed: () => _refreshCalendarStatus(),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: _disconnectCalendar,
                    child: const Text(
                      'Disconnect Google Calendar',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // PROFILE SCREEN
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final student = _isStudent;

    final displayName =
        widget.user.displayName?.trim().isNotEmpty == true
            ? widget.user.displayName!.trim()
            : 'User';

    final accountRole = student ? 'Student' : 'Professor';

    return PageBody(
      children: [
        const ScreenHeading(
          title: 'Profile & settings',
          detail: 'Manage your account and preferences.',
        ),

        InfoCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: const Color(0xFFDCE5F2),
                child: Text(
                  _getInitials(widget.user.displayName),
                  style: const TextStyle(
                    color: ink,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: titleStyle),
                    Text(
                      widget.user.email ?? 'No email available',
                      style: subStyle,
                    ),
                    Text(accountRole, style: subStyle),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SectionHeading('Account information'),

        InfoCard(
          child: Column(
            children: [
              DetailLine('Display name', displayName),
              DetailLine(
                'Email address',
                widget.user.email ?? 'Not available',
              ),
              DetailLine('Account role', accountRole),
              DetailLine(
                'Account status',
                widget.user.isActive ? 'Active' : 'Inactive',
              ),
            ],
          ),
        ),

        if (student) _buildCalendarSection(),

        const SectionHeading('Notifications'),

        InfoCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 28,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification delivery',
                      style: titleStyle,
                    ),
                    SizedBox(height: 4),
                    Text(
                      'PeerSync delivers supported in-app, push, '
                      'and email notifications based on project '
                      'activity and account role. Notification '
                      'preferences are not configurable from '
                      'this screen.',
                      style: subStyle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SectionHeading('Appearance'),

        InfoCard(
          child: Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.dark_mode_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text('Dark mode'),
              subtitle: const Text(
                'Use a darker color theme throughout PeerSync.',
              ),
              value: AppThemeController.instance.isDarkMode,
              onChanged: (enabled) {
                AppThemeController.instance.setDarkMode(enabled);
              },
            ),
          ),
        ),
        
        const SectionHeading('Account'),  

        InfoCard(
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.lock_outline,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text(
                'Password & security',
                style: titleStyle,
              ),
              subtitle: const Text(
                'Change your account password',
                style: subStyle,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _showChangePasswordDialog,
            ),
          ),
        ),
      ],
    );
  }
}