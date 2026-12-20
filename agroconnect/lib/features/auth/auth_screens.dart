import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/providers.dart';
import '../../core/services/backend_providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/utils/validators.dart';
import '../../shared/widgets/app_logo.dart';
import '../../shared/widgets/ui.dart';
import '../system_status/presentation/system_status_screen.dart';

String homePathForRole(String role) {
  switch (role) {
    case 'farmer':
      return '/farmer';
    case 'admin':
      return '/admin';
    case 'delivery_partner':
      return '/delivery';
    default:
      return '/customer';
  }
}

/// Root gate: shows backend setup when needed, otherwise routes by session/role.
class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({super.key});

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  bool _navigating = false;

  void _go(String path) {
    if (_navigating || !mounted) return;
    _navigating = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigating = false;
      if (mounted) context.go(path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final backend = ref.watch(backendStatusProvider);
    if (!backend.isReady) {
      return SystemStatusScreen(backendStatus: backend);
    }
    try {
      ref.watch(supabaseProvider);
    } catch (_) {
      // Used by widget tests and previews without an initialised client.
      return SystemStatusScreen(backendStatus: backend);
    }

    ref.listen<AsyncValue<AuthState>>(authStateProvider, (previous, next) {
      final event = next.value?.event;
      if (event == AuthChangeEvent.passwordRecovery) {
        context.go('/reset-password');
      } else if (event == AuthChangeEvent.signedOut) {
        context.go('/login');
      }
    });

    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const LoginScreen();
    }

    final profileAsync = ref.watch(currentProfileProvider);
    return profileAsync.when(
      loading: () => Scaffold(body: LoadingView(message: context.tr('Loading your account...'))),
      error: (error, _) => Scaffold(
        body: ErrorView(
          message: appErrorMessage(context, error),
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
      ),
      data: (profile) {
        if (profile == null) {
          return const LoginScreen();
        }
        _go(homePathForRole(profile.role));
        return Scaffold(body: LoadingView(message: context.tr('Opening your dashboard...')));
      },
    );
  }
}

/// Guards a route by login and optionally by role.
class RoleGuard extends ConsumerWidget {
  const RoleGuard({super.key, required this.child, this.allowedRole});

  final Widget child;
  final String? allowedRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(backendStatusProvider);
    if (!backend.isReady) return SystemStatusScreen(backendStatus: backend);
    try {
      ref.watch(supabaseProvider);
    } catch (_) {
      return SystemStatusScreen(backendStatus: backend);
    }

    final user = ref.watch(currentUserProvider);
    if (user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/login');
      });
      return const Scaffold(body: LoadingView());
    }

    final profileAsync = ref.watch(currentProfileProvider);
    return profileAsync.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (error, _) => Scaffold(
        body: ErrorView(
          message: appErrorMessage(context, error),
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
      ),
      data: (profile) {
        if (profile == null) {
          return const Scaffold(body: LoadingView());
        }
        if (allowedRole != null && profile.role != allowedRole) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.go(homePathForRole(profile.role));
          });
          return Scaffold(body: LoadingView(message: context.tr('Opening your dashboard...')));
        }
        return child;
      },
    );
  }
}

class _AuthFrame extends StatelessWidget {
  const _AuthFrame({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final hero = _AuthHero(wide: wide);
    final card = AppCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted, height: 1.45),
          ),
          const SizedBox(height: 22),
          child,
        ],
      ),
    );

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0F7EE), AppColors.canvas, Color(0xFFFCF8F0)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (wide)
                          AppLogo(size: 40, showTagline: true, tagline: context.l10n.tagline)
                        else
                          const SizedBox.shrink(),
                        const LanguageMenuButton(),
                      ],
                    ),
                    const SizedBox(height: 24),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 11, child: hero),
                          const SizedBox(width: 28),
                          Expanded(flex: 9, child: card),
                        ],
                      )
                    else ...[
                      AppLogo(size: 42, showTagline: true, tagline: context.l10n.tagline),
                      const SizedBox(height: 20),
                      card,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthHero extends StatelessWidget {
  const _AuthHero({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final points = [
      context.tr('Buy fresh produce directly from Tamil Nadu farmers.'),
      context.tr('Fair prices for farmers. No middlemen.'),
      context.tr('Doorstep delivery with Cash on Delivery.'),
    ];
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!wide)
            AppLogo(size: 40, showTagline: true, tagline: context.l10n.tagline, onDark: true),
          if (!wide) const SizedBox(height: 22),
          Text(
            context.tr('Fresh from Tamil Nadu farms to your kitchen.'),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('One simple marketplace for customers, farmers, and delivery partners.'),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Colors.white.withValues(alpha: 0.9),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          for (final point in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFFFFD08A), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      point,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.95),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).signIn(_email.text, _password.text);
      if (mounted) context.go('/');
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/');
      });
    }
    return _AuthFrame(
      title: context.tr('Sign in'),
      subtitle: context.tr('Use your email and password to continue.'),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: context.tr('Email'),
                prefixIcon: const Icon(Icons.mail_outline_rounded),
              ),
              validator: (v) => validateEmail(v),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _busy ? null : _submit(),
              decoration: InputDecoration(
                labelText: context.tr('Password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  tooltip: _obscure ? context.tr('Show password') : context.tr('Hide password'),
                ),
              ),
              validator: (v) => (v == null || v.isEmpty) ? context.tr('Enter your password') : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : () => context.push('/forgot-password'),
                child: Text(context.tr('Forgot password?')),
              ),
            ),
            const SizedBox(height: 4),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Text(context.tr('Sign in')),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _busy ? null : () => context.push('/register'),
              child: Text(context.tr('Create a new account')),
            ),
            const SizedBox(height: 14),
            Text(
              context.tr('Are you a farmer? Create a customer account first, then register your farm from your dashboard.'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final response = await AppRepository(ref.read(supabaseProvider)).signUp(
        email: _email.text,
        password: _password.text,
        fullName: _name.text,
        phone: _phone.text,
      );
      if (!mounted) return;
      if (response.session == null) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(context.tr('Check your email')),
            content: Text(context.tr(
              'We sent a confirmation link to {email}. Click the link, then sign in.',
              params: {'email': _email.text.trim()},
            )),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(context.tr('OK')),
              ),
            ],
          ),
        );
        if (mounted) context.go('/login');
      } else {
        context.go('/');
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: context.tr('Create account'),
      subtitle: context.tr('New accounts start as customer accounts. You can register your farm later.'),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.tr('Full name'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              validator: (v) => validateRequired(v, field: context.tr('Full name')),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.tr('Email'),
                prefixIcon: const Icon(Icons.mail_outline_rounded),
              ),
              validator: (v) => validateEmail(v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.tr('Mobile number (optional)'),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? null : validateIndianPhone(v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.tr('Password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
              ),
              validator: validatePassword,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirm,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _busy ? null : _submit(),
              decoration: InputDecoration(
                labelText: context.tr('Confirm password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
              validator: (v) => v != _password.text ? context.tr('Passwords do not match') : null,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Text(context.tr('Create account')),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy ? null : () => context.go('/login'),
              child: Text(context.tr('Already have an account? Sign in')),
            ),
          ],
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: context.tr('Reset password'),
      subtitle: context.tr('Enter your email. We will send a password reset link.'),
      child: _sent
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.mark_email_read_outlined, size: 48, color: AppColors.primary),
                const SizedBox(height: 12),
                Text(
                  context.tr('If an account exists for this email, a reset link was sent. Check your inbox and spam folder.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => context.go('/login'),
                  child: Text(context.tr('Back to sign in')),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: context.tr('Email'),
                      prefixIcon: const Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (v) => validateEmail(v),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(context.tr('Send reset link')),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy ? null : () => context.go('/login'),
                    child: Text(context.tr('Back to sign in')),
                  ),
                ],
              ),
            ),
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final repo = AppRepository(ref.read(supabaseProvider));
      await repo.updatePassword(_password.text);
      await repo.signOut();
      if (!mounted) return;
      showAppSnack(context, context.tr('Password updated. Please sign in.'));
      context.go('/login');
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    return _AuthFrame(
      title: context.tr('Set a new password'),
      subtitle: context.tr('Choose a strong password with at least 8 characters.'),
      child: user == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('This reset link is invalid or has expired. Request a new link.'), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/forgot-password'),
                  child: Text(context.tr('Request a new link')),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: context.tr('New password'),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: validatePassword,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: context.tr('Confirm new password'),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                    validator: (v) => v != _password.text ? context.tr('Passwords do not match') : null,
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                        : Text(context.tr('Update password')),
                  ),
                ],
              ),
            ),
    );
  }
}
