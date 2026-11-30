import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/a11y/app_a11y.dart';
import '../core/utils/error_messages.dart';
import '../legal/legal_documents.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../widgets/legal_document_dialog.dart';
import '../widgets/shared_widgets.dart';

class LoginPage extends StatefulWidget {
  final ValueChanged<String> onLogin;
  final VoidCallback? onLoginAttemptStarted;
  final ValueChanged<bool>? onLoginAttemptFinished;
  final bool initialLegalAcceptanceRequired;
  final String? initialAuthenticatedRole;

  const LoginPage({
    super.key,
    required this.onLogin,
    this.onLoginAttemptStarted,
    this.onLoginAttemptFinished,
    this.initialLegalAcceptanceRequired = false,
    this.initialAuthenticatedRole,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String role = 'Professor';
  bool remember = true;
  bool showPassword = false;
  bool isLoading = false;
  bool isSendingReset = false;
  bool userAgreementChecked = false;
  bool privacyPolicyChecked = false;
  bool requiresLegalAcceptance = false;
  String? pendingAuthenticatedRole;

/*
Future<void> _printAuthenticatedIdToken(String role) async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    debugPrint('No authenticated user found.');
    return;
  }

  final idToken = await user.getIdToken(true);

  if (idToken == null || idToken.isEmpty) {
    debugPrint('Firebase ID token is empty.');
    return;
  }

  final parts = idToken.split('.');

  debugPrint('$role Firebase ID Token retrieved.');
  debugPrint('Token length: ${idToken.length}');
  debugPrint('JWT sections: ${parts.length}');
  debugPrint('Token complete: ${parts.length == 3}');

  try {
    await Clipboard.setData(
      ClipboardData(text: idToken),
    );

    debugPrint('$role Firebase ID token copied to clipboard.');
  } on PlatformException catch (e) {
    debugPrint('Clipboard access failed: ${e.message}');
  }
}*/

  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final passwordFocusNode = FocusNode();

  String? errorMessage;
  late final Future<void> _rememberPreferenceFuture;

  @override
  void initState() {
    super.initState();
    requiresLegalAcceptance = widget.initialLegalAcceptanceRequired;
    pendingAuthenticatedRole = widget.initialAuthenticatedRole;

    if (requiresLegalAcceptance &&
        pendingAuthenticatedRole != null) {
      role = pendingAuthenticatedRole!;
      errorMessage =
          'Please agree to the User Agreement and acknowledge the Privacy Policy to continue.';
    }
    _rememberPreferenceFuture = _loadRememberPreference();
  }

  Future<void> _loadRememberPreference() async {
    final preferences = await SharedPreferences.getInstance();
    final savedValue = preferences.getBool('peersync_remember_me');

    if (mounted && savedValue != null) {
      setState(() {
        remember = savedValue;
      });
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    passwordFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    AppA11y.announce(context, message);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _completeLegalAcceptance() async {
    if (!userAgreementChecked || !privacyPolicyChecked) {
      setState(() {
        errorMessage =
            'Please agree to the User Agreement and acknowledge the Privacy Policy.';
      });
      AppA11y.announce(context, errorMessage!);
      return;
    }

    if (pendingAuthenticatedRole == null) {
      setState(() {
        errorMessage = 'Your login session has expired. Please sign in again.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      await ApiService.saveLegalAcceptance(
        userAgreementAccepted: true,
        privacyPolicyAcknowledged: true,
      );

      if (!mounted) return;

      final authenticatedRole = pendingAuthenticatedRole!;

      setState(() {
        requiresLegalAcceptance = false;
        pendingAuthenticatedRole = null;
        userAgreementChecked = false;
        privacyPolicyChecked = false;
      });

      widget.onLogin(authenticatedRole);
    } catch (e) {
      if (!mounted) return;

      final message = friendlyErrorMessage(e);

      setState(() {
        errorMessage = message;
      });

      AppA11y.announce(context, message);
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _signIn() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (requiresLegalAcceptance) {
      await _completeLegalAcceptance();
      return;
    }

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        errorMessage = 'Please enter your email and password.';
      });
      AppA11y.announce(context, 'Please enter your email and password.');
      return;
    }

    widget.onLoginAttemptStarted?.call();

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    var loginSucceeded = false;
    User? authenticatedUser;

    try {
      // Save this device's Remember Me preference before authenticating.
      await _rememberPreferenceFuture;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('peersync_remember_me', remember);

      // 1. Authenticate through Firebase Authentication.
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final firebaseUser = credential.user;
      authenticatedUser = firebaseUser;

      if (firebaseUser == null) {
        throw Exception('Unable to retrieve authenticated user.');
      }

      // 2. Retrieve the corresponding Firestore user document.
      final userDocument = await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUser.uid)
          .get();

      if (!userDocument.exists) {
        await FirebaseAuth.instance.signOut();
        throw Exception('User profile not found in PeerSync.');
      }

      final userData = userDocument.data()!;

      // 3. Check whether the account is active.
      if (userData['isActive'] != true) {
        await FirebaseAuth.instance.signOut();
        throw Exception(
          'Your account is inactive. Contact your administrator.',
        );
      }

      // 4. Verify the actual Firestore role.
      final accountRole = (userData['role'] as String? ?? '')
          .trim()
          .toLowerCase();

      final selectedRole = role.toLowerCase();

      if (accountRole != selectedRole) {
        await FirebaseAuth.instance.signOut();

        throw Exception(
          'The credentials provided could not be verified. '
          'Please check your login information and try again.',
        );
      }

      if (!mounted) return;

      // Professor OTP is intentionally postponed during this development stage.
      // Both valid roles can proceed after Firebase and Firestore validation.
      final authenticatedRole = accountRole == 'professor'
          ? 'Professor'
          : 'Student';

      final acceptance = await ApiService.getLegalAcceptance();
      if (acceptance['accepted'] == true) {
        loginSucceeded = true;
        widget.onLogin(authenticatedRole);
      } else {
        setState(() {
          requiresLegalAcceptance = true;
          pendingAuthenticatedRole = authenticatedRole;
          userAgreementChecked = false;
          privacyPolicyChecked = false;
          errorMessage =
              'Please agree to the User Agreement and acknowledge the Privacy Policy to continue.';
        });
      }
    } on FirebaseAuthException catch (e) {
      if (authenticatedUser != null && !loginSucceeded) {
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {
          // Preserve the original authentication error for the user.
        }
      }

      if (!mounted) return;

      final message = switch (e.code) {
        'invalid-email' => 'Please enter a valid email address.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' => 'Invalid email or password.',
        'user-disabled' => 'This account has been disabled.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        'network-request-failed' =>
          'Network error. Check your internet connection.',
        _ => friendlyErrorMessage(e),
      };

      setState(() {
        errorMessage = message;
      });
      AppA11y.announce(context, message);
    } catch (e) {
      if (authenticatedUser != null && !loginSucceeded) {
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {
          // Preserve the original profile or validation error.
        }
      }

      if (!mounted) return;

      final message = friendlyErrorMessage(e);
      setState(() {
        errorMessage = message;
      });
      AppA11y.announce(context, message);
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
        widget.onLoginAttemptFinished?.call(loginSucceeded);
      }
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = emailController.text.trim();

    if (email.isEmpty) {
      _showMessage('Please enter your registered email address first.');
      return;
    }

    if (!email.contains('@')) {
      _showMessage('Please enter a valid email address.');
      return;
    }

    setState(() {
      isSendingReset = true;
    });

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email,
      );

      if (!mounted) return;

      _showMessage(
        'If an account exists for this email, a password reset link will be sent.',
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      final message = switch (e.code) {
        'invalid-email' => 'Please enter a valid email address.',
        'too-many-requests' =>
          'Too many reset attempts. Please try again later.',
        'network-request-failed' =>
          'Network error. Check your internet connection.',
        _ => 'Unable to send the reset email. Please try again later.',
      };

      _showMessage(message);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Something went wrong. Please try again later.');
    } finally {
      if (mounted) {
        setState(() {
          isSendingReset = false;
        });
      }
    }
  }

  Future<void> _showUserAgreement() {
    return showLegalDocumentDialog(
      context: context,
      title: userAgreementTitle,
      content: userAgreementText,
    );
  }

  Future<void> _showPrivacyPolicy() {
    return showLegalDocumentDialog(
      context: context,
      title: privacyPolicyTitle,
      content: privacyPolicyText,
    );
  }

  @override
  Widget build(BuildContext context) {
    final emailLabel = 'Email or ${role.toLowerCase()} ID';
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 38, 26, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),

              Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: const ExcludeSemantics(
                      child: Text(
                        'P',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'PeerSync',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Learn together. Progress together.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 48),

              Semantics(
                header: true,
                child: Text(
                    'Welcome Back',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
              ),
              
            const SizedBox(height: 5),
            const Text(
              'Sign in to continue to your workspace.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 23),
            const FieldLabel('Access as'),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Professor', label: Text('Professor')),
                ButtonSegment(value: 'Student', label: Text('Student')),
              ],
              selected: {role},
              onSelectionChanged: requiresLegalAcceptance
                  ? null
                  : (v) {
                      setState(() {
                        role = v.first;
                        errorMessage = null;
                      });
                    },
              showSelectedIcon: false,
            ),

              const SizedBox(height: 16),

              // The visible label above the field is excluded from the
              // semantics tree and re-attached to the field itself, so a
              // screen reader announces the label exactly once.
              ExcludeSemantics(child: FieldLabel(emailLabel)),

              Semantics(
                label: emailLabel,
                child: TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  enabled: !isLoading && !requiresLegalAcceptance,
                  onSubmitted: (_) => passwordFocusNode.requestFocus(),
                  decoration: const InputDecoration(
                    hintText: 'name@school.edu',
                  ),
                ),
              ),

              const SizedBox(height: 13),

              const ExcludeSemantics(child: FieldLabel('Password')),

              Semantics(
                label: 'Password',
                child: TextField(
                  controller: passwordController,
                  focusNode: passwordFocusNode,
                  obscureText: !showPassword,
                  enabled: !isLoading && !requiresLegalAcceptance,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (!isLoading) _signIn();
                  },
                  decoration: InputDecoration(
                    hintText: 'Enter password',
                    suffixIcon: IconButton(
                      tooltip: showPassword ? 'Hide password' : 'Show password',
                      onPressed: () {
                        setState(() {
                          showPassword = !showPassword;
                        });
                      },
                      icon: Icon(
                        showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 8),

              Row(
                children: [
                  MergeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: remember,
                          onChanged: requiresLegalAcceptance
                            ? null
                            : (v) {
                                setState(() {
                                  remember = v ?? false;
                                });
                              },
                        ),
                        ExcludeSemantics(
                          child: Text(
                            'Remember me',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: (isLoading || isSendingReset || requiresLegalAcceptance)
                      ? null
                      : _sendPasswordReset,
                    child: isSendingReset
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Forgot password?',
                          style: TextStyle(fontSize: 13),
                        ),
                  ),
                ],
              ),

              if (errorMessage != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  label: 'Error: $errorMessage',
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.error),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 18,
                            color: colors.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorMessage!,
                              style: TextStyle(
                                color: colors.onErrorContainer,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              const SizedBox(height: 8),

              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: _showUserAgreement,
                    child: const Text(
                      'User Agreement',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  Text(
                    '•',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  TextButton(
                    onPressed: _showPrivacyPolicy,
                    child: const Text(
                      'Privacy Policy',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),

              if (requiresLegalAcceptance) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: userAgreementChecked,
                  onChanged: isLoading
                      ? null
                      : (value) {
                          setState(() {
                            userAgreementChecked = value ?? false;
                          });
                        },
                  title: const Text(
                    'I have read and agree to the User Agreement.',
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),

                CheckboxListTile(
                  value: privacyPolicyChecked,
                  onChanged: isLoading
                      ? null
                      : (value) {
                          setState(() {
                            privacyPolicyChecked = value ?? false;
                          });
                        },
                  title: const Text(
                    'I have read and acknowledge the Privacy Policy.',
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
              ],
              const SizedBox(height: 8),
              PrimaryButton(
                label: isLoading
                    ? (requiresLegalAcceptance ? 'Saving…' : 'Signing in…')
                    : (requiresLegalAcceptance ? 'Accept & Continue' : 'Sign in as $role'),
                enabled: !isLoading &&
                    (!requiresLegalAcceptance ||
                        (userAgreementChecked && privacyPolicyChecked)),
                onPressed: _signIn,
              ),
              const SizedBox(height: 40),

              Center(
                child: Text(
                  'PeerSync Academic Workspace · v5.0',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
