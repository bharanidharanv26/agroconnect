import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_ops_screens.dart';
import '../../features/admin/admin_screens.dart';
import '../../features/admin/admin_settings_screens.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/common/account_screen.dart';
import '../../features/common/common_screens.dart';
import '../../features/common/shells.dart';
import '../../features/customer/cart_screen.dart';
import '../../features/customer/checkout_screen.dart';
import '../../features/customer/marketplace_screen.dart';
import '../../features/customer/orders_screen.dart';
import '../../features/customer/product_detail_screen.dart';
import '../../features/delivery/delivery_screens.dart';
import '../../features/farmer/farmer_dashboard.dart';
import '../../features/farmer/farmer_orders.dart';
import '../../features/farmer/farmer_products.dart';
import '../../features/system_status/presentation/system_status_screen.dart';
import '../services/backend_providers.dart';

/// App routes for every role.
///
/// `/` shows the setup screen when Supabase is missing, the login screen when
/// no one is signed in, and the role home after sign-in.
final appRouterProvider = Provider<GoRouter>((ref) {
  final backendStatus = ref.watch(backendStatusProvider);
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        name: 'gate',
        builder: (context, state) => const AuthGate(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        name: 'forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        name: 'reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),

      // ---------------------------------------------------------------------
      // Customer
      // ---------------------------------------------------------------------
      ShellRoute(
        builder: (context, state, child) => RoleGuard(
          allowedRole: 'customer',
          child: CustomerShell(location: state.uri.path, child: child),
        ),
        routes: [
          GoRoute(
            path: '/customer',
            name: 'marketplace',
            builder: (context, state) => const MarketplaceScreen(),
          ),
          GoRoute(
            path: '/customer/cart',
            name: 'cart',
            builder: (context, state) => CartScreen(
              onShop: () => context.go('/customer'),
            ),
          ),
          GoRoute(
            path: '/customer/orders',
            name: 'customer-orders',
            builder: (context, state) => const CustomerOrdersScreen(),
          ),
          GoRoute(
            path: '/customer/account',
            name: 'customer-account',
            builder: (context, state) => const AccountScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/customer/checkout',
        name: 'checkout',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'customer',
          child: CheckoutScreen(),
        ),
      ),
      GoRoute(
        path: '/customer/orders/:orderId',
        name: 'customer-order-detail',
        builder: (context, state) => RoleGuard(
          allowedRole: 'customer',
          child: CustomerOrderDetailScreen(
            orderId: state.pathParameters['orderId']!,
          ),
        ),
      ),
      GoRoute(
        path: '/customer/addresses',
        name: 'customer-addresses',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'customer',
          child: AddressesScreen(),
        ),
      ),
      GoRoute(
        path: '/product/:productId',
        name: 'product-detail',
        builder: (context, state) => RoleGuard(
          child: ProductDetailScreen(productId: state.pathParameters['productId']!),
        ),
      ),

      // ---------------------------------------------------------------------
      // Farmer
      // ---------------------------------------------------------------------
      ShellRoute(
        builder: (context, state, child) => RoleGuard(
          allowedRole: 'farmer',
          child: FarmerShell(location: state.uri.path, child: child),
        ),
        routes: [
          GoRoute(
            path: '/farmer',
            name: 'farmer-dashboard',
            builder: (context, state) => const FarmerDashboardScreen(),
          ),
          GoRoute(
            path: '/farmer/products',
            name: 'farmer-products',
            builder: (context, state) => const FarmerProductsScreen(),
          ),
          GoRoute(
            path: '/farmer/orders',
            name: 'farmer-orders',
            builder: (context, state) => const FarmerOrdersScreen(),
          ),
          GoRoute(
            path: '/farmer/account',
            name: 'farmer-account',
            builder: (context, state) => const AccountScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/farmer/products/new',
        name: 'farmer-product-new',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'farmer',
          child: ProductFormScreen(),
        ),
      ),
      GoRoute(
        path: '/farmer/products/:productId',
        name: 'farmer-product-edit',
        builder: (context, state) => RoleGuard(
          allowedRole: 'farmer',
          child: ProductFormScreen(productId: state.pathParameters['productId']),
        ),
      ),
      GoRoute(
        path: '/farmer/orders/:farmerOrderId',
        name: 'farmer-order-detail',
        builder: (context, state) => RoleGuard(
          allowedRole: 'farmer',
          child: FarmerOrderDetailScreen(
            farmerOrderId: state.pathParameters['farmerOrderId']!,
          ),
        ),
      ),

      // ---------------------------------------------------------------------
      // Delivery partner
      // ---------------------------------------------------------------------
      ShellRoute(
        builder: (context, state, child) => RoleGuard(
          allowedRole: 'delivery_partner',
          child: DeliveryShell(location: state.uri.path, child: child),
        ),
        routes: [
          GoRoute(
            path: '/delivery',
            name: 'delivery-home',
            builder: (context, state) => const DeliveryHomeScreen(),
          ),
          GoRoute(
            path: '/delivery/account',
            name: 'delivery-account',
            builder: (context, state) => const DeliveryAccountScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/delivery/job/:deliveryId',
        name: 'delivery-detail',
        builder: (context, state) => RoleGuard(
          allowedRole: 'delivery_partner',
          child: DeliveryDetailScreen(
            deliveryId: state.pathParameters['deliveryId']!,
          ),
        ),
      ),

      // ---------------------------------------------------------------------
      // Admin
      // ---------------------------------------------------------------------
      ShellRoute(
        builder: (context, state, child) => RoleGuard(
          allowedRole: 'admin',
          child: AdminShell(location: state.uri.path, child: child),
        ),
        routes: [
          GoRoute(
            path: '/admin',
            name: 'admin-dashboard',
            builder: (context, state) => const AdminDashboardScreen(),
          ),
          GoRoute(
            path: '/admin/farmers',
            name: 'admin-farmers',
            builder: (context, state) => const AdminFarmersScreen(),
          ),
          GoRoute(
            path: '/admin/orders',
            name: 'admin-orders',
            builder: (context, state) => const AdminOrdersScreen(),
          ),
          GoRoute(
            path: '/admin/deliveries',
            name: 'admin-deliveries',
            builder: (context, state) => const AdminDeliveriesScreen(),
          ),
          GoRoute(
            path: '/admin/more',
            name: 'admin-more',
            builder: (context, state) => const AdminMoreScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/admin/users',
        name: 'admin-users',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'admin',
          child: AdminUsersScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/pincodes',
        name: 'admin-pincodes',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'admin',
          child: AdminPincodesScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/support',
        name: 'admin-support',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'admin',
          child: AdminSupportScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/payments',
        name: 'admin-payments',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'admin',
          child: AdminPaymentsScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/audit',
        name: 'admin-audit',
        builder: (context, state) => const RoleGuard(
          allowedRole: 'admin',
          child: AdminAuditScreen(),
        ),
      ),

      // ---------------------------------------------------------------------
      // Shared
      // ---------------------------------------------------------------------
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const RoleGuard(child: NotificationsScreen()),
      ),
      GoRoute(
        path: '/support',
        name: 'support',
        builder: (context, state) => const RoleGuard(child: SupportScreen()),
      ),
    ],
    errorBuilder: (context, state) =>
        SystemStatusScreen(backendStatus: backendStatus),
  );
  ref.onDispose(router.dispose);
  return router;
});
