import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Top search bar widget ("On vols anar?") with location icon and avatar,
/// matching the mockup aesthetics.
class SearchBarWidget extends StatelessWidget {
  const SearchBarWidget({
    required this.onChanged,
    super.key,
    this.onAvatarTap,
    this.onTap,
  });

  /// Callback when user types text in the search bar.
  final ValueChanged<String> onChanged;

  /// When set, the bar does not accept text: tapping it calls [onTap]
  /// (used to open the route planner, as in Google Maps).
  final VoidCallback? onTap;

  /// Optional callback when user taps the avatar icon.
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: 54,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : AppTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDarkMode ? Colors.white24 : AppTheme.borderLight,
          width: 1.2,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          // Deep navy / white location pin icon
          Icon(
            Icons.location_on,
            color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
            size: 28,
          ),
          const SizedBox(width: 10),
          // Text input field (Catalan placeholder)
          Expanded(
            child: TextField(
              onChanged: onChanged,
              onTap: onTap,
              readOnly: onTap != null,
              showCursor: onTap == null,
              style: TextStyle(
                fontSize: 17,
                color: isDarkMode ? Colors.white : AppTheme.textPrimary,
                fontWeight: FontWeight.w400,
              ),
              decoration: InputDecoration(
                hintText: tr('On vols anar?'),
                hintStyle: TextStyle(
                  color: isDarkMode ? Colors.white54 : AppTheme.textMuted,
                  fontSize: 17,
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          // Circular user avatar button with deep navy / white ring
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onAvatarTap,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
                      width: 2.2,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.person,
                      color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
                      size: 24,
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
