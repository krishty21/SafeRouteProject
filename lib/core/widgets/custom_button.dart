// lib/core/widgets/custom_button.dart
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

enum ButtonVariant { primary, secondary, text, danger }

// Internal — not exposed in the public API; avoids library_private_types_in_public_api.
enum _ButtonSize { regular, large }

class CustomButton extends StatelessWidget {
  const CustomButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = ButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = true,
    // ignore: library_private_types_in_public_api
    this.size = _ButtonSize.regular,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool isFullWidth;
  // ignore: library_private_types_in_public_api
  final _ButtonSize size;

  // Convenience constructors
  static CustomButton large({
    required String label,
    VoidCallback? onPressed,
    IconData? icon,
    bool isLoading = false,
    ButtonVariant variant = ButtonVariant.primary,
  }) =>
      CustomButton(
        label: label,
        onPressed: onPressed,
        icon: icon,
        isLoading: isLoading,
        variant: variant,
        size: _ButtonSize.large,
      );

  @override
  Widget build(BuildContext context) {
    final child = isLoading ? _buildLoading() : _buildChild();
    final vPad = size == _ButtonSize.large ? 18.0 : 15.0;

    Widget btn;
    switch (variant) {
      case ButtonVariant.primary:
        btn = ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: vPad),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor:
                AppColors.primary.withValues(alpha: 0.5),
          ),
          child: child,
        );
      case ButtonVariant.secondary:
        btn = OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: vPad),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
            side: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          child: child,
        );
      case ButtonVariant.text:
        btn = TextButton(
          onPressed: isLoading ? null : onPressed,
          child: child,
        );
      case ButtonVariant.danger:
        btn = ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: vPad),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
            backgroundColor: AppColors.error,
            foregroundColor: Colors.white,
          ),
          child: child,
        );
    }

    return isFullWidth ? SizedBox(width: double.infinity, child: btn) : btn;
  }

  Widget _buildChild() {
    if (icon != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Text(label),
        ],
      );
    }
    return Text(label);
  }

  Widget _buildLoading() {
    return SizedBox(
      height: 22,
      width: 22,
      child: CircularProgressIndicator(
        strokeWidth: 2.5,
        valueColor: AlwaysStoppedAnimation<Color>(
          variant == ButtonVariant.secondary
              ? AppColors.primary
              : Colors.white,
        ),
      ),
    );
  }
}