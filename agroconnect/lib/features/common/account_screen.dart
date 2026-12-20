import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/models.dart';
import '../../core/providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/app_helpers.dart';
import '../../shared/widgets/ui.dart';
import 'profile_settings.dart';

/// Account tab shared by customers, farmers, delivery partners, and admins.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    return profileAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(
        message: appErrorMessage(context, error),
        onRetry: () => ref.invalidate(currentProfileProvider),
      ),
      data: (profile) {
        if (profile == null) return const LoadingView();
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('My account'),
                subtitle: context.tr(
                  'Edit your details, manage addresses, and get help.',
                ),
              ),
              const SizedBox(height: 16),
              ProfileSettingsCard(profile: profile),
              const SizedBox(height: 16),
              if (profile.isCustomer) ...[
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      _AccountTile(
                        icon: Icons.location_on_outlined,
                        label: context.tr('My delivery addresses'),
                        onTap: () => context.push('/customer/addresses'),
                      ),
                      const Divider(height: 1),
                      _AccountTile(
                        icon: Icons.receipt_long_outlined,
                        label: context.tr('My orders'),
                        onTap: () => context.go('/customer/orders'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  children: [
                    _AccountTile(
                      icon: Icons.notifications_none_rounded,
                      label: context.tr('Notifications'),
                      onTap: () => context.push('/notifications'),
                    ),
                    const Divider(height: 1),
                    _AccountTile(
                      icon: Icons.support_agent_rounded,
                      label: context.tr('Help and support'),
                      onTap: () => context.push('/support'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const SignOutButton(),
            ],
          ),
        );
      },
    );
  }
}

class SignOutButton extends ConsumerStatefulWidget {
  const SignOutButton({super.key});

  @override
  ConsumerState<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends ConsumerState<SignOutButton> {
  bool _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).signOut();
      if (mounted) context.go('/login');
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _busy ? null : _signOut,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.danger,
        side: const BorderSide(color: AppColors.danger),
      ),
      icon: const Icon(Icons.logout_rounded, size: 19),
      label: Text(_busy ? context.tr('Signing out...') : context.tr('Sign out')),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      leading: Icon(icon, color: AppColors.primaryDark),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
      onTap: onTap,
    );
  }
}

/// Customer address book. Used from the account tab and from checkout.
class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({super.key});

  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  late Future<List<Address>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Address>> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return const [];
    return _repo.fetchAddresses(userId);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _add() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AddressDialog(
        customerId: userId,
        makeDefault: true,
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _edit(Address address) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AddressDialog(customerId: userId, address: address),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(Address address) async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('Delete address?'),
      message: context.tr('This address will be removed from your account.'),
      confirmLabel: context.tr('Delete'),
      destructive: true,
    );
    if (!ok) return;
    try {
      await _repo.deleteAddress(address.id);
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  Future<void> _makeDefault(Address address) async {
    try {
      await _repo.setDefaultAddress(address.id);
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('My delivery addresses')),
        actions: [
          IconButton(
            tooltip: context.tr('Add address'),
            onPressed: _add,
            icon: const Icon(Icons.add_location_alt_outlined),
          ),
        ],
      ),
      body: FutureBuilder<List<Address>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: _reload,
            );
          }
          final addresses = snapshot.data ?? const [];
          if (addresses.isEmpty) {
            return EmptyView(
              icon: Icons.location_off_outlined,
              title: context.tr('No addresses yet'),
              message: context.tr(
                'Add a delivery address to place your first order.',
              ),
              action: FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.tr('Add address')),
              ),
            );
          }
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: context.tr('Delivery addresses'),
                  subtitle: context.tr(
                    'Orders are delivered to the address you pick at checkout.',
                  ),
                  action: FilledButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.tr('Add')),
                  ),
                ),
                const SizedBox(height: 16),
                for (final address in addresses)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AddressListCard(
                      address: address,
                      trailing: PopupMenuButton<String>(
                        tooltip: context.tr('Address actions'),
                        onSelected: (value) {
                          if (value == 'edit') _edit(address);
                          if (value == 'default') _makeDefault(address);
                          if (value == 'delete') _delete(address);
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(context.tr('Edit')),
                          ),
                          if (!address.isDefault)
                            PopupMenuItem(
                              value: 'default',
                              child: Text(context.tr('Set as default')),
                            ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(context.tr('Delete')),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
