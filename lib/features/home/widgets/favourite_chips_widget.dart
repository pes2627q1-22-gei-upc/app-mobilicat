import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Data model representing a favourite place chip.
class FavouritePlace {
  const FavouritePlace({required this.label, required this.icon});

  /// Name of the place (e.g. "Casa", "Universitat").
  final String label;

  /// Representative icon.
  final IconData icon;
}

/// Horizontal scrollable row of favourite place chips
/// ("Casa", "Universitat"...) with a "+ Afegir" action chip at the end.
class FavouriteChipsWidget extends StatelessWidget {
  const FavouriteChipsWidget({super.key, this.onPlaceTap, this.onAddTap});

  final ValueChanged<FavouritePlace>? onPlaceTap;
  final VoidCallback? onAddTap;

  static const List<FavouritePlace> _defaultPlaces = [
    FavouritePlace(label: 'Casa', icon: Icons.home),
    FavouritePlace(label: 'Universitat', icon: Icons.account_balance),
    FavouritePlace(label: 'Feina', icon: Icons.work),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          ..._defaultPlaces.map(_buildWhiteChip),
          const SizedBox(width: 8),
          _buildAddChip(),
        ],
      ),
    );
  }

  Widget _buildWhiteChip(FavouritePlace place) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onPlaceTap?.call(place),
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.borderLight, width: 1.1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(12),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(place.icon, size: 17, color: AppTheme.primaryDark),
                const SizedBox(width: 7),
                Text(
                  place.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryDark,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddChip() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onAddTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: AppTheme.primaryDark,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryDark.withAlpha(50),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_circle_outline, size: 17, color: Colors.white),
              SizedBox(width: 6),
              Text(
                'Afegir',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
