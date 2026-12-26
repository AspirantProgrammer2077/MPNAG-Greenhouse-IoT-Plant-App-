import 'package:flutter/material.dart';

typedef Destination = ({IconData icon, IconData selectedIcon, String label});

const List<Destination> kDestinations = [
  (icon: Icons.yard_outlined, selectedIcon: Icons.yard, label: 'Greenhouse'),
  (
    icon: Icons.show_chart_outlined,
    selectedIcon: Icons.show_chart,
    label: 'Climate',
  ),
  (
    icon: Icons.water_drop_outlined,
    selectedIcon: Icons.water_drop,
    label: 'Watering',
  ),
  (
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    label: 'Settings',
  ),
];

/// A bottom bar on phones and a side rail on anything wider.
class AdaptiveNavigation extends StatelessWidget {
  const AdaptiveNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.child,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final Widget child;

  static const _railFrom = 720.0;
  static const _labelsFrom = 1100.0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < _railFrom) {
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: onSelected,
          destinations: [
            for (final item in kDestinations)
              NavigationDestination(
                icon: Icon(item.icon),
                selectedIcon: Icon(item.selectedIcon),
                label: item.label,
              ),
          ],
        ),
      );
    }
    final extended = width >= _labelsFrom;
    return Scaffold(
      body: Row(
        children: [
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            child: SafeArea(
              right: false,
              child: NavigationRail(
                extended: extended,
                minExtendedWidth: 200,
                labelType: extended
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                selectedIndex: selected,
                onDestinationSelected: onSelected,
                destinations: [
                  for (final item in kDestinations)
                    NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                    ),
                ],
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
