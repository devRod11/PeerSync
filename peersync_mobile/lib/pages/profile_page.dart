import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/push/push_notification_service.dart';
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
  bool _profileLoading = false;
  bool _emailChangePending = false;
  bool _pushLoading = false;

  late String _displayName;
  late String _email;


  String? _calendarError;

  bool get _isStudent =>
      widget.user.role.toLowerCase() == 'student';

  @override
  void initState() {
    super.initState();

    _displayName = widget.user.displayName ?? '';
    _email = widget.user.email ?? '';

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

  Future<void> _showEditProfileDialog() async {
    final nameController = TextEditingController(
      text: _displayName,
    );

    final emailController = TextEditingController(
      text: _email,
    );

    final formKey = GlobalKey<FormState>();

    bool loading = false;
    String? errorMessage;

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              if (loading) return;

              if (!formKey.currentState!.validate()) return;

              final newName = nameController.text.trim();
              final newEmail = emailController.text.trim().toLowerCase();

              final nameChanged = newName != _displayName.trim();
              final emailChanged = newEmail != _email.trim().toLowerCase();

              if (!nameChanged && !emailChanged) {
                Navigator.pop(dialogContext);
                return;
              }

              setDialogState(() {
                loading = true;
                errorMessage = null;
              });

              try {
                final firebaseUser = FirebaseAuth.instance.currentUser;

                if (firebaseUser == null) {
                  throw Exception('No authenticated account found.');
                }

                if (emailChanged) {
                  await firebaseUser.verifyBeforeUpdateEmail(newEmail);

                  if (mounted) {
                    setState(() {
                      _emailChangePending = true;
                    });
                  }
                }

                if (nameChanged) {
                  await ApiService.updateMyProfile(
                    displayName: newName,
                  );

                  await firebaseUser.updateDisplayName(newName);
                }

                if (!dialogContext.mounted) return;

                Navigator.pop(
                  dialogContext,
                  emailChanged ? 'verification' : 'updated',
                );
              } on FirebaseAuthException catch (error) {
                setDialogState(() {
                  loading = false;
                  errorMessage = error.code == 'email-already-in-use'
                      ? 'This email address is already in use.'
                      : error.code == 'invalid-email'
                          ? 'Enter a valid email address.'
                          : error.code == 'requires-recent-login'
                              ? 'Please sign in again before changing your email.'
                              : 'Unable to process your request. Please try again.';
                });
              } catch (error) {
                setDialogState(() {
                  loading = false;
                  errorMessage = error.toString();
                });
              }
            }

            return AlertDialog(
              title: const Text('Edit Profile'),
              content: SizedBox(
                width: 380,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        enabled: !loading,
                        decoration: const InputDecoration(
                          labelText: 'Display name',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().length < 2) {
                            return 'Enter at least 2 characters.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: emailController,
                        enabled: !loading,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null ||
                              !RegExp(
                                r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                              ).hasMatch(value.trim())) {
                            return 'Enter a valid email address.';
                          }

                          return null;
                        },
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: loading
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: loading ? null : submit,
                  child: loading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save changes'),
                ),
              ],
            );
          },
        );
      },
    );
    final savedName = nameController.text.trim();

    nameController.dispose();
    emailController.dispose();

    if (!mounted || result == null) return;

    setState(() {
      _displayName = savedName;
    });

    if (result == 'verification') {
      _showMessage(
        'A verification link has been sent to your new email address. '
        'Verify it, then return here to synchronize your profile.',
      );
    }
    if (result == 'updated') {
      _showMessage('Your display name has been updated.');
    }
  }

  Future<void> _enableBrowserNotifications() async {
    if (_pushLoading) return;

    setState(() {
      _pushLoading = true;
    });

    try {
      await PushNotificationService.initialize(
        role: widget.user.role,
        requestPermission: true,
      );

      if (!mounted) return;

      if (PushNotificationService.isEnabled) {
        _showMessage('Browser notifications have been enabled.');
      } else {
        _showMessage(
          PushNotificationService.lastError ??
              'Notifications could not be enabled. '
                  'Check your browser permission and VAPID configuration.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pushLoading = false;
        });
      }
    }
  }

  Future<void> _syncVerifiedEmail() async {
    if (_profileLoading) return;

    setState(() {
      _profileLoading = true;
    });

    try {
      final firebaseUser = FirebaseAuth.instance.currentUser;

      if (firebaseUser == null) {
        throw Exception('No authenticated account found.');
      }

      await firebaseUser.reload();

      final refreshedUser = FirebaseAuth.instance.currentUser;

      if (refreshedUser == null || !refreshedUser.emailVerified) {
        _showMessage(
          'Your new email address has not been verified yet.',
        );
        return;
      }

      final updatedProfile = await ApiService.updateMyProfile(
        syncVerifiedEmail: true,
      );

      setState(() {
        _email = updatedProfile['email']?.toString() ?? _email;
        _displayName =
            updatedProfile['displayName']?.toString() ?? _displayName;
        _emailChangePending = false;
      });

      _showMessage('Your verified email address has been updated.');
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to synchronize your email address: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _profileLoading = false;
        });
      }
    }
  }

  // ------------------------------------------------------------
  // PASSWORD & SECURITY
  // ------------------------------------------------------------

  String _getPasswordErrorMessage(String code) {
    switch (code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Your current password is incorrect.';

      case 'weak-password':
        return 'Your new password is too weak. Use a stronger password.';

      case 'requires-recent-login':
        return 'Your session has expired. Please sign out and sign in again before changing your password.';

      case 'network-request-failed':
        return 'Network error. Check your internet connection and try again.';

      case 'too-many-requests':
        return 'Too many attempts. Please wait before trying again.';

      case 'user-disabled':
        return 'This account has been disabled.';

      case 'user-not-found':
        return 'The authenticated account could not be found.';

      default:
        return 'Unable to change your password. Please try again.';
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    final formKey = GlobalKey<FormState>();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool loading = false;
    String? errorMessage;

    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submitPasswordChange() async {
              if (loading) return;

              if (!formKey.currentState!.validate()) {
                return;
              }

              final currentPassword =
                  currentPasswordController.text;
              final newPassword = newPasswordController.text;

              setDialogState(() {
                loading = true;
                errorMessage = null;
              });

              try {
                final firebaseUser =
                    FirebaseAuth.instance.currentUser;

                if (firebaseUser == null ||
                    firebaseUser.email == null) {
                  throw FirebaseAuthException(
                    code: 'user-not-found',
                  );
                }

                final credential =
                    EmailAuthProvider.credential(
                  email: firebaseUser.email!,
                  password: currentPassword,
                );

                // Verify the current password first.
                await firebaseUser.reauthenticateWithCredential(
                  credential,
                );

                // Update the password in Firebase Authentication.
                await firebaseUser.updatePassword(newPassword);

                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } on FirebaseAuthException catch (error) {
                String message;

                if (error.code == 'provider-not-supported') {
                  message =
                      'This account does not use email and password authentication.';
                } else {
                  message = _getPasswordErrorMessage(error.code);
                }

                setDialogState(() {
                  errorMessage = message;
                  loading = false;
                });
              } catch (_) {
                setDialogState(() {
                  errorMessage =
                      'An unexpected error occurred. Please try again.';
                  loading = false;
                });
              }
            }

            return AlertDialog(
              title: const Text('Change Password'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enter your current password and choose a new password for your account.',
                      ),

                      const SizedBox(height: 16),

                      const FieldLabel('Current password'),

                      TextFormField(
                        controller: currentPasswordController,
                        obscureText: obscureCurrent,
                        enabled: !loading,
                        decoration: InputDecoration(
                          hintText: 'Enter current password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: obscureCurrent
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () {
                              setDialogState(() {
                                obscureCurrent = !obscureCurrent;
                              });
                            },
                            icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter your current password.';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 12),

                      const FieldLabel('New password'),

                      TextFormField(
                        controller: newPasswordController,
                        obscureText: obscureNew,
                        enabled: !loading,
                        decoration: InputDecoration(
                          hintText: 'Enter new password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: obscureNew
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () {
                              setDialogState(() {
                                obscureNew = !obscureNew;
                              });
                            },
                            icon: Icon(
                              obscureNew
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter a new password.';
                          }

                          if (value.length < 6) {
                            return 'Use at least 6 characters.';
                          }

                          if (value == currentPasswordController.text) {
                            return 'Your new password must be different.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 12),

                      const FieldLabel('Confirm new password'),

                      TextFormField(
                        controller: confirmPasswordController,
                        obscureText: obscureConfirm,
                        enabled: !loading,
                        decoration: InputDecoration(
                          hintText: 'Confirm new password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: obscureConfirm
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () {
                              setDialogState(() {
                                obscureConfirm = !obscureConfirm;
                              });
                            },
                            icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Confirm your new password.';
                          }

                          if (value != newPasswordController.text) {
                            return 'Passwords do not match.';
                          }

                          return null;
                        },
                      ),

                      if (errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],

                      const SizedBox(height: 8),

                      const Text(
                        'Your password is securely managed by Firebase Authentication.',
                        style: subStyle,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: loading
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: loading ? null : submitPasswordChange,
                  child: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Update Password'),
                ),
              ],
            );
          },
        );
      },
    );

    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();

    if (changed == true && mounted) {
      _showMessage('Your password has been updated successfully.');
    }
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

    final displayName = _displayName.trim().isNotEmpty
      ? _displayName.trim()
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
                  _getInitials(_displayName),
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
                      _email.isNotEmpty ? _email : 'No email available',
                      style: subStyle,
                    ),
                    Text(accountRole, style: subStyle),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit profile',
                onPressed: _profileLoading ? null : _showEditProfileDialog,
                icon: const Icon(Icons.edit_outlined),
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
                _email.isNotEmpty ? _email : 'Not available',
              ),
              DetailLine('Account role', accountRole),
              DetailLine(
                'Account status',
                widget.user.isActive ? 'Active' : 'Inactive',
              ),
            ],
          ),
        ),

        if (_emailChangePending)
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Email verification pending',
                  style: titleStyle,
                ),
                const SizedBox(height: 6),
                const Text(
                  'After verifying your new email address, refresh it here '
                  'to synchronize your PeerSync profile.',
                  style: subStyle,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: 'Refresh verified email',
                    onPressed: () {
                      if (!_profileLoading) {
                        _syncVerifiedEmail();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

        if (student) _buildCalendarSection(),

        const SectionHeading('Notifications'),

        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
                          'activity and account role.',
                          style: subStyle,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (kIsWeb) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: _pushLoading
                        ? 'Enabling notifications...'
                        : 'Enable browser notifications',
                    onPressed: _pushLoading
                        ? () {}
                        : _enableBrowserNotifications,
                  ),
                ),
              ],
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