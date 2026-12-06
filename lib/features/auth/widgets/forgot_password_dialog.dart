import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import 'auth_field.dart';

/// Password recovery dialog. Accounts with an email on file get a reset
/// token; drivers are verified by their dispatcher (spec A1 and D1). The
/// server decides which applies from the account's attributes.
Future<void> showForgotPasswordDialog(
  BuildContext context, {
  String initialIdentifier = '',
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: BrandColors.ink.withValues(alpha: 0.6),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, _, _) =>
        _ForgotPasswordDialog(initialIdentifier: initialIdentifier),
    transitionBuilder: (context, anim, _, child) {
      final t = Curves.easeOutCubic.transform(anim.value);
      return Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.94 + 0.06 * t, child: child),
      );
    },
  );
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.initialIdentifier});

  final String initialIdentifier;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _form = GlobalKey<FormState>();
  late final _id = TextEditingController(text: widget.initialIdentifier);
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    await AuthRepository.instance.requestPasswordReset(
      identifier: _id.text.trim(),
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _sent = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Material(
          color: BrandColors.inkRaised,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                child: _sent ? _done() : _request(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _request() => Form(
    key: _form,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'RESET PASSWORD',
                style: AppText.micro(color: BrandColors.lime),
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Forgot your password?',
          style: AppText.heading(26, color: Colors.white),
        ),
        const SizedBox(height: 12),
        Text(
          'Enter your email or Employee ID. If it matches an active account, '
          "we'll send a one-time reset link to the email on file (valid for "
          '30 minutes). Drivers without an email are verified by their '
          'dispatcher.',
          style: AppText.body(color: BrandColors.textOnDarkMuted, size: 14.5),
        ),
        const SizedBox(height: 24),
        AuthField(
          label: 'Email or Employee ID',
          hint: 'you@company.com  or  EWS-0001',
          controller: _id,
          icon: Icons.person_outline_rounded,
          enabled: !_busy,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _submit(),
          validator: AuthValidators.identifier,
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: _busy
              ? const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: BrandColors.lime,
                    ),
                  ),
                )
              : PillButton(
                  label: 'SEND RESET',
                  showArrow: true,
                  onPressed: _submit,
                ),
        ),
      ],
    ),
  );

  Widget _done() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.elasticOut,
        builder: (context, t, child) => Transform.scale(scale: t, child: child),
        child: Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: BrandColors.limeGradient,
          ),
          child: Icon(Icons.mark_email_read, color: BrandColors.ink, size: 34),
        ),
      ),
      const SizedBox(height: 22),
      Text(
        'Request received',
        style: AppText.heading(24, color: Colors.white),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 12),
      Text(
        'If that account exists, a reset link is on its way to the email '
        'on file. Drivers: your dispatcher will contact you to verify.',
        style: AppText.body(color: BrandColors.textOnDarkMuted, size: 14.5),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 26),
      PillButton(
        label: 'BACK TO SIGN IN',
        variant: PillVariant.outlineDark,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}
