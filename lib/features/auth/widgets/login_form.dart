import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/hover_builder.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import '../data/demo_accounts.dart';
import 'auth_field.dart';
import 'forgot_password_dialog.dart';

/// The single sign-in form (access is attribute-based, decided server-side
/// after sign-in): identifier + password, "keep me
/// signed in", forgot password and the submit button with loading /
/// success states. Errors shake the form and show a banner.
class LoginForm extends StatefulWidget {
  const LoginForm({super.key, required this.onSignedIn, this.onRequestAccess});

  /// Key of the sign-in button (for tests / integration drivers).
  static const submitKey = Key('login-submit');

  final ValueChanged<AuthSession> onSignedIn;

  /// "New client?" link — e.g. open the Book-a-Haul flow.
  final VoidCallback? onRequestAccess;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

enum _Status { idle, busy, success }

class _LoginFormState extends State<LoginForm> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  late final AnimationController _shakeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  bool _remember = false;
  _Status _status = _Status.idle;
  String? _error;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;

  bool get _busy => _status != _Status.idle;

  @override
  void dispose() {
    _entrance.dispose();
    _shakeCtrl.dispose();
    _id.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      _shakeCtrl.forward(from: 0);
      return;
    }
    setState(() {
      _status = _Status.busy;
      _error = null;
    });
    try {
      final session = await AuthRepository.instance.signIn(
        identifier: _id.text.trim(),
        password: _password.text,
        remember: _remember,
      );
      if (!mounted) return;
      setState(() => _status = _Status.success);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;
      widget.onSignedIn(session);
      _password.clear();
      setState(() => _status = _Status.idle);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.idle;
        _error = e.message;
      });
      _shakeCtrl.forward(from: 0);
      _password.clear();
      _passwordFocus.requestFocus();
    }
  }

  /// Quick access: signs straight in as one of the local accounts.
  Future<void> _quickSignIn(DemoAccount a) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _status = _Status.busy;
      _error = null;
      _id.text = a.identifiers.first;
    });
    try {
      final session = await AuthRepository.instance.signIn(
        identifier: a.identifiers.first,
        password: a.password,
        remember: false,
      );
      if (!mounted) return;
      setState(() => _status = _Status.success);
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      widget.onSignedIn(session);
      setState(() => _status = _Status.idle);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.idle;
        _error = e.message;
      });
    }
  }

  /// Staggered fade/slide for the [i]-th block of the form.
  Widget _stagger(int i, Widget child) {
    return AnimatedBuilder(
      animation: _entrance,
      builder: (context, child) {
        final start = (i * 0.08).clamp(0.0, 0.6);
        final t = Interval(
          start,
          start + 0.4,
          curve: Curves.easeOutCubic,
        ).transform(_entrance.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    var i = 0;
    return AnimatedBuilder(
      animation: _shakeCtrl,
      builder: (context, child) {
        final t = _shakeCtrl.value;
        return Transform.translate(
          offset: Offset(math.sin(t * math.pi * 6) * 10 * (1 - t), 0),
          child: child,
        );
      },
      child: Form(
        key: _formKey,
        autovalidateMode: _autovalidate,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _stagger(
                i++,
                Text('SIGN IN', style: AppText.micro(color: BrandColors.lime)),
              ),
              const SizedBox(height: 14),
              _stagger(
                i++,
                Text(
                  'Welcome back.',
                  style: AppText.heading(40, color: Colors.white),
                ),
              ),
              const SizedBox(height: 28),
              const SizedBox(height: 14),
              _stagger(
                i++,
                Text(
                  "Sign in with your email or Employee ID. You'll see the "
                  'tools your account has access to.',
                  style: AppText.body(
                    color: BrandColors.textOnDarkMuted,
                    size: 14.5,
                  ).copyWith(height: 1.5),
                ),
              ),
              const SizedBox(height: 30),
              _stagger(
                i++,
                AuthField(
                  label: 'Email or Employee ID',
                  hint: 'you@company.com  or  EWS-0001',
                  controller: _id,
                  icon: Icons.person_outline_rounded,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  onSubmitted: (_) => _passwordFocus.requestFocus(),
                  validator: AuthValidators.identifier,
                ),
              ),
              const SizedBox(height: 20),
              _stagger(
                i++,
                AuthField(
                  label: 'Password',
                  hint: '••••••••',
                  controller: _password,
                  focusNode: _passwordFocus,
                  icon: Icons.lock_outline_rounded,
                  isPassword: true,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  validator: AuthValidators.password,
                ),
              ),
              const SizedBox(height: 16),
              _stagger(
                i++,
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  children: [
                    _RememberToggle(
                      value: _remember,
                      label: 'Keep me signed in on this device',
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _remember = v),
                    ),
                    _TextLink(
                      label: 'Forgot password?',
                      onTap: _busy
                          ? null
                          : () => showForgotPasswordDialog(
                              context,
                              initialIdentifier: _id.text.trim(),
                            ),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: _ErrorBanner(message: _error!),
                      ),
              ),
              const SizedBox(height: 26),
              _stagger(
                i++,
                _SubmitButton(
                  key: LoginForm.submitKey,
                  status: _status,
                  onPressed: _submit,
                ),
              ),
              const SizedBox(height: 26),
              _stagger(
                i++,
                _QuickAccess(enabled: !_busy, onPick: _quickSignIn),
              ),
              const SizedBox(height: 26),
              _stagger(i++, _Footnote(onRequestAccess: widget.onRequestAccess)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RememberToggle extends StatelessWidget {
  const _RememberToggle({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final bool value;
  final String label;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      label: label,
      child: HoverBuilder(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        builder: (context, hovered) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: value ? BrandColors.lime : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: value || hovered
                        ? BrandColors.lime
                        : Colors.white.withValues(alpha: 0.3),
                    width: 1.4,
                  ),
                ),
                child: AnimatedScale(
                  scale: value ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: BrandColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  style: AppText.body(
                    color: Colors.white.withValues(alpha: 0.85),
                    size: 14,
                  ).copyWith(height: 1.3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            color: hovered ? Colors.white : BrandColors.lime,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            decoration: hovered
                ? TextDecoration.underline
                : TextDecoration.none,
            decorationColor: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: kAuthError.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kAuthError.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: kAuthError,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    super.key,
    required this.status,
    required this.onPressed,
  });

  final _Status status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final success = status == _Status.success;
    return Semantics(
      button: true,
      label: 'Sign in',
      child: HoverBuilder(
        onTap: status == _Status.idle ? onPressed : null,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 60,
          decoration: BoxDecoration(
            gradient: success
                ? BrandColors.limeGradient
                : (hovered ? null : BrandColors.limeGradient),
            color: hovered && !success ? Colors.white : null,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: BrandColors.lime.withValues(
                  alpha: hovered ? 0.45 : 0.25,
                ),
                blurRadius: hovered ? 30 : 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: switch (status) {
              _Status.busy => const SizedBox(
                key: ValueKey('busy'),
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.8,
                  color: BrandColors.ink,
                ),
              ),
              _Status.success => Row(
                key: const ValueKey('ok'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: BrandColors.ink,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'SIGNED IN',
                    style: AppText.micro(
                      color: BrandColors.ink,
                      size: 13,
                      weight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              _Status.idle => Row(
                key: const ValueKey('idle'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'SIGN IN',
                    style: AppText.micro(
                      color: BrandColors.ink,
                      size: 13,
                      weight: FontWeight.w900,
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: hovered ? 16 : 10,
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: BrandColors.ink,
                    size: 20,
                  ),
                ],
              ),
            },
          ),
        ),
      ),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote({this.onRequestAccess});

  final VoidCallback? onRequestAccess;

  @override
  Widget build(BuildContext context) {
    final muted = AppText.body(
      color: BrandColors.textOnDarkMuted,
      size: 13.5,
    ).copyWith(height: 1.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('New client?  ', style: muted),
            _TextLink(
              label: 'Book a haul to get started',
              onTap: onRequestAccess,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Staff and driver accounts are issued by your administrator.',
          style: muted,
        ),
        const SizedBox(height: 18),
        Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
        const SizedBox(height: 18),
        Row(
          children: [
            const Icon(
              Icons.verified_user_outlined,
              size: 16,
              color: BrandColors.lime,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Encrypted connection · sessions end after 30 minutes idle '
                '· all sign-ins are audit-logged.',
                style: AppText.body(
                  color: BrandColors.textOnDarkMuted,
                  size: 12,
                ).copyWith(height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One-tap entry to every dashboard using the local accounts.
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.enabled, required this.onPick});

  final bool enabled;
  final ValueChanged<DemoAccount> onPick;

  static const _entries = [
    ('Super Admin', Icons.admin_panel_settings_rounded, 'EWS-0001'),
    ('Operations', Icons.local_shipping_rounded, 'EWS-0102'),
    ('Finance', Icons.account_balance_wallet_rounded, 'EWS-0203'),
    ('Driver', Icons.badge_rounded, 'DRV-0142'),
    ('Client', Icons.apartment_rounded, 'plant@client-demo.test'),
  ];

  static const quickKey = ValueKey<String>('quick-access');

  @override
  Widget build(BuildContext context) {
    return Column(
      key: quickKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Divider(color: Colors.white.withValues(alpha: 0.1)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'QUICK ACCESS',
                style: AppText.micro(color: BrandColors.lime, size: 10),
              ),
            ),
            Expanded(
              child: Divider(color: Colors.white.withValues(alpha: 0.1)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _entries)
              _QuickChip(
                label: e.$1,
                icon: e.$2,
                onTap: enabled
                    ? () => onPick(
                        kDemoAccounts.firstWhere(
                          (a) => a.identifiers.contains(e.$3),
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.icon, this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: HoverBuilder(
        onTap: onTap,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: hovered
                ? BrandColors.lime
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: hovered
                  ? BrandColors.lime
                  : Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: hovered ? BrandColors.ink : BrandColors.lime,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: hovered ? BrandColors.ink : Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
