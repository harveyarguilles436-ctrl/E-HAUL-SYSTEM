import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';

const Color kAuthError = Color(0xFFFF6B6B);

/// Dark, rounded text field used on the sign-in panel.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.icon,
    this.hint,
    this.focusNode,
    this.validator,
    this.autofillHints,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.isPassword = false,
    this.enabled = true,
  });

  final String label;
  final String? hint;
  final TextEditingController controller;
  final IconData icon;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool isPassword;
  final bool enabled;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _obscure = true;
  bool _capsLock = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
    if (widget.isPassword) HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _focus.removeListener(_refresh);
    if (widget.focusNode == null) _focus.dispose();
    if (widget.isPassword) HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _refresh() {
    _checkCaps();
    setState(() {});
  }

  bool _onKey(KeyEvent _) {
    _checkCaps();
    return false;
  }

  void _checkCaps() {
    final caps = HardwareKeyboard.instance.lockModesEnabled.contains(
      KeyboardLockMode.capsLock,
    );
    if (caps != _capsLock && mounted) setState(() => _capsLock = caps);
  }

  OutlineInputBorder _border(Color c, [double w = 1.2]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: c, width: w),
  );

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: AppText.micro(
                  color: focused
                      ? BrandColors.lime
                      : BrandColors.textOnDarkMuted,
                  size: 10,
                ),
                child: Text(widget.label.toUpperCase()),
              ),
            ),
            if (widget.isPassword && _capsLock && focused)
              Row(
                children: [
                  const Icon(
                    Icons.keyboard_capslock_rounded,
                    size: 14,
                    color: Color(0xFFFFC857),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'CAPS LOCK ON',
                    style: AppText.micro(
                      color: const Color(0xFFFFC857),
                      size: 9,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          enabled: widget.enabled,
          validator: widget.validator,
          autofillHints: widget.autofillHints,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onSubmitted,
          obscureText: widget.isPassword && _obscure,
          enableSuggestions: !widget.isPassword,
          autocorrect: false,
          cursorColor: BrandColors.lime,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.28),
              fontWeight: FontWeight.w500,
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: focused ? 0.08 : 0.05),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 20,
            ),
            prefixIcon: Icon(
              widget.icon,
              size: 20,
              color: focused ? BrandColors.lime : BrandColors.textOnDarkMuted,
            ),
            suffixIcon: widget.isPassword
                ? IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: 20,
                      color: BrandColors.textOnDarkMuted,
                    ),
                  )
                : null,
            errorStyle: const TextStyle(
              color: kAuthError,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
            border: _border(Colors.white.withValues(alpha: 0.1)),
            enabledBorder: _border(Colors.white.withValues(alpha: 0.1)),
            disabledBorder: _border(Colors.white.withValues(alpha: 0.05)),
            focusedBorder: _border(BrandColors.lime, 1.6),
            errorBorder: _border(kAuthError.withValues(alpha: 0.7)),
            focusedErrorBorder: _border(kAuthError, 1.6),
          ),
        ),
      ],
    );
  }
}
