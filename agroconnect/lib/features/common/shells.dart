import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/providers.dart';
import '../../shared/widgets/ui.dart';

/// Shared bottom navigation / rail for a role section.
class RoleShell extends StatelessWidget {
  const RoleShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.paths,
    required this.child,
  });

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final List<String> paths;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppShellScaffold(
      destinations: destinations,
      selectedIndex: selectedIndex,
      onSelect: (index) {
        if (index >= 0 && index < paths.length) context.go(paths[index]);
      },
      body: child,
    );
  }
}

class CustomerShell extends ConsumerWidget {
  const CustomerShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const paths = [
    '/customer',
    '/customer/cart',
    '/customer/orders',
    '/customer/account',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartCountProvider).value ?? 0;
    final index = paths.indexOf(location);
    return RoleShell(
      paths: paths,
      selectedIndex: index < 0 ? 0 : index,
      destinations: [
        ShellDestination(
          label: context.tr('Market'),
          icon: Icons.storefront_outlined,
          selectedIcon: Icons.storefront_rounded,
        ),
        ShellDestination(
          label: context.tr('Cart'),
          icon: Icons.shopping_cart_outlined,
          selectedIcon: Icons.shopping_cart_rounded,
          badgeCount: cartCount,
        ),
        ShellDestination(
          label: context.tr('Orders'),
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long_rounded,
        ),
        ShellDestination(
          label: context.tr('Account'),
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ],
      child: child,
    );
  }
}

class FarmerShell extends StatelessWidget {
  const FarmerShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const paths = [
    '/farmer',
    '/farmer/products',
    '/farmer/orders',
    '/farmer/account',
  ];

  @override
  Widget build(BuildContext context) {
    final index = paths.indexOf(location);
    return RoleShell(
      paths: paths,
      selectedIndex: index < 0 ? 0 : index,
      destinations: [
        ShellDestination(
          label: context.tr('Dashboard'),
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
        ),
        ShellDestination(
          label: context.tr('Products'),
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2_rounded,
        ),
        ShellDestination(
          label: context.tr('Orders'),
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long_rounded,
        ),
        ShellDestination(
          label: context.tr('Account'),
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ],
      child: child,
    );
  }
}

class DeliveryShell extends StatelessWidget {
  const DeliveryShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const paths = ['/delivery', '/delivery/account'];

  @override
  Widget build(BuildContext context) {
    final index = paths.indexOf(location);
    return RoleShell(
      paths: paths,
      selectedIndex: index < 0 ? 0 : index,
      destinations: [
        ShellDestination(
          label: context.tr('Deliveries'),
          icon: Icons.local_shipping_outlined,
          selectedIcon: Icons.local_shipping_rounded,
        ),
        ShellDestination(
          label: context.tr('Account'),
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ],
      child: child,
    );
  }
}

class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const paths = [
    '/admin',
    '/admin/farmers',
    '/admin/orders',
    '/admin/deliveries',
    '/admin/more',
  ];

  @override
  Widget build(BuildContext context) {
    final index = paths.indexOf(location);
    return RoleShell(
      paths: paths,
      selectedIndex: index < 0 ? 0 : index,
      destinations: [
        ShellDestination(
          label: context.tr('Dashboard'),
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
        ),
        ShellDestination(
          label: context.tr('Farmers'),
          icon: Icons.agriculture_outlined,
          selectedIcon: Icons.agriculture_rounded,
        ),
        ShellDestination(
          label: context.tr('Orders'),
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long_rounded,
        ),
        ShellDestination(
          label: context.tr('Deliveries'),
          icon: Icons.local_shipping_outlined,
          selectedIcon: Icons.local_shipping_rounded,
        ),
        ShellDestination(
          label: context.tr('More'),
          icon: Icons.more_horiz_rounded,
          selectedIcon: Icons.more_horiz_rounded,
        ),
      ],
      child: child,
    );
  }
}
