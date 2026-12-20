import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/models.dart';
import '../../core/providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/utils/validators.dart';
import '../../shared/widgets/ui.dart';

class FarmerDashboardScreen extends ConsumerStatefulWidget {
  const FarmerDashboardScreen({super.key});

  @override
  ConsumerState<FarmerDashboardScreen> createState() =>
      _FarmerDashboardScreenState();
}

class _FarmerDashboardScreenState extends ConsumerState<FarmerDashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final farmerAsync = ref.watch(currentFarmerProvider);
    return profileAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(
        message: appErrorMessage(context, error),
        onRetry: () => ref.invalidate(currentProfileProvider),
      ),
      data: (profile) {
        if (profile == null) return const LoadingView();
        if (!profile.isFarmer) {
          return _FarmerRegistration(profile: profile);
        }
        return farmerAsync.when(
          loading: () => const LoadingView(),
          error: (error, _) => ErrorView(
            message: appErrorMessage(context, error),
            onRetry: () => ref.invalidate(currentFarmerProvider),
          ),
          data: (farmer) {
            if (farmer == null) {
              return _FarmerRegistration(profile: profile);
            }
            return _FarmerHome(farmer: farmer);
          },
        );
      },
    );
  }
}

/// Shown to a customer until they register their farm.
class _FarmerRegistration extends ConsumerStatefulWidget {
  const _FarmerRegistration({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_FarmerRegistration> createState() => _FarmerRegistrationState();
}

class _FarmerRegistrationState extends ConsumerState<_FarmerRegistration> {
  final _formKey = GlobalKey<FormState>();
  final _farmName = TextEditingController();
  final _district = TextEditingController();
  final _taluk = TextEditingController();
  final _village = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  final _description = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_farmName, _district, _taluk, _village, _city, _pincode, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).registerFarmer(
        farmName: _farmName.text,
        district: _district.text,
        taluk: _taluk.text,
        village: _village.text,
        city: _city.text,
        pincode: _pincode.text,
        description: _description.text,
      );
      ref.invalidate(currentProfileProvider);
      ref.invalidate(currentFarmerProvider);
      if (mounted) {
        showAppSnack(
          context,
          context.tr('Farm registered. Our team will review it shortly.'),
        );
        context.go('/farmer');
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PagePadding(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: context.tr('Register your farm'),
              subtitle: context.tr(
                'Sell your produce directly to customers. An admin will verify your farm before your products go live.',
              ),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _farmName,
                      decoration: InputDecoration(
                        labelText: context.tr('Farm name'),
                        prefixIcon: const Icon(Icons.agriculture_outlined),
                      ),
                      validator: (v) => validateRequired(v, field: context.tr('Farm name')),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _district,
                            decoration: InputDecoration(labelText: context.tr('District')),
                            validator: (v) =>
                                validateRequired(v, field: context.tr('District')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _taluk,
                            decoration: InputDecoration(
                              labelText: context.tr('Taluk (optional)'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _village,
                            decoration: InputDecoration(
                              labelText: context.tr('Village (optional)'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _city,
                            decoration: InputDecoration(
                              labelText: context.tr('City / town (optional)'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _pincode,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('Pincode'),
                        helperText: context.tr('Farm pincode, used for pickup planning'),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? null : validatePincode(v),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      maxLines: 3,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        labelText: context.tr('About your farm (optional)'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(context.tr('Register farm')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _FarmerHomeData = ({
  List<FarmerOrder> orders,
  List<Product> products,
  List<ServiceablePincode> pincodes,
  List<String> coverage,
  List<String> documents,
});

class _FarmerHome extends ConsumerStatefulWidget {
  const _FarmerHome({required this.farmer});

  final FarmerProfile farmer;

  @override
  ConsumerState<_FarmerHome> createState() => _FarmerHomeState();
}

class _FarmerHomeState extends ConsumerState<_FarmerHome> {
  late Future<_FarmerHomeData> _future;
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_FarmerHomeData> _load() async {
    final farmer = widget.farmer;
    final results = await Future.wait([
      _repo.fetchFarmerOrders(farmer.id),
      _repo.fetchFarmerProducts(farmer.id),
      _repo.fetchServiceablePincodes(),
      _repo.fetchFarmerCoverage(farmer.id),
      _repo.listVerificationDocuments(farmer.id),
    ]);
    return (
      orders: results[0] as List<FarmerOrder>,
      products: results[1] as List<Product>,
      pincodes: results[2] as List<ServiceablePincode>,
      coverage: results[3] as List<String>,
      documents: results[4] as List<String>,
    );
  }

  void _reload() {
    ref.invalidate(currentFarmerProvider);
    setState(() => _future = _load());
  }

  Future<void> _uploadDocument() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await picked.readAsBytes();
      await _repo.uploadVerificationDocument(widget.farmer.id, bytes, picked.name);
      if (mounted) showAppSnack(context, context.tr('Document uploaded.'));
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resubmit() async {
    setState(() => _busy = true);
    try {
      await _repo.resubmitFarmerVerification();
      if (mounted) showAppSnack(context, context.tr('Sent for review again.'));
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePincode(String pincode, bool enabled) async {
    setState(() => _busy = true);
    try {
      await _repo.setFarmerCoverage(widget.farmer.id, pincode, enabled);
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final farmer = widget.farmer;
    return FutureBuilder<_FarmerHomeData>(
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
        final data = snapshot.data!;
        final pendingOrders = data.orders
            .where((o) => o.status == 'pending')
            .length;
        final activeOrders = data.orders
            .where((o) => ![
                  'completed',
                  'rejected',
                  'cancelled',
                  'failed',
                ].contains(o.status))
            .length;
        final lowStock = data.products
            .where((p) => p.isActive && p.stock <= 5)
            .length;

        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: farmer.farmName,
                subtitle: '${farmer.district} • ${context.tr('Farmer dashboard')}',
              ),
              const SizedBox(height: 16),
              _VerificationBanner(
                farmer: farmer,
                busy: _busy,
                documents: data.documents.length,
                onUpload: _uploadDocument,
                onResubmit: _resubmit,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final columns = width >= 760 ? 4 : 2;
                  final cardWidth = (width - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: _StatCard(
                          icon: Icons.receipt_long_outlined,
                          label: context.tr('New orders'),
                          value: '$pendingOrders',
                          color: AppColors.warning,
                          onTap: () => context.go('/farmer/orders'),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _StatCard(
                          icon: Icons.local_shipping_outlined,
                          label: context.tr('Active orders'),
                          value: '$activeOrders',
                          color: AppColors.info,
                          onTap: () => context.go('/farmer/orders'),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _StatCard(
                          icon: Icons.inventory_2_outlined,
                          label: context.tr('Products'),
                          value: '${data.products.length}',
                          color: AppColors.primaryDark,
                          onTap: () => context.go('/farmer/products'),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _StatCard(
                          icon: Icons.warning_amber_outlined,
                          label: context.tr('Low stock'),
                          value: '$lowStock',
                          color: AppColors.danger,
                          onTap: () => context.go('/farmer/products'),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Quick actions'),
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: farmer.isApproved
                              ? () => context.push('/farmer/products/new')
                              : null,
                          icon: const Icon(Icons.add_rounded),
                          label: Text(context.tr('Add product')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/farmer/products'),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: Text(context.tr('Manage products')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/farmer/orders'),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: Text(context.tr('View orders')),
                        ),
                      ],
                    ),
                    if (!farmer.isApproved) ...[
                      const SizedBox(height: 10),
                      Text(
                        context.tr(
                          'You can add products after an admin approves your farm.',
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SectionHeader(
                title: context.tr('Delivery areas'),
                subtitle: context.tr(
                  'Customers can order from you only when their pincode is switched on here.',
                ),
              ),
              const SizedBox(height: 12),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: data.pincodes.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          context.tr('No serviceable pincodes are configured yet.'),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    : Column(
                        children: [
                          for (final sp in data.pincodes)
                            SwitchListTile(
                              value: data.coverage.contains(sp.pincode),
                              onChanged: _busy
                                  ? null
                                  : (value) => _togglePincode(sp.pincode, value),
                              title: Text('${sp.pincode} • ${sp.district}'),
                              subtitle: sp.city == null ? null : Text(sp.city!),
                              secondary: const Icon(
                                Icons.location_on_outlined,
                                color: AppColors.primaryDark,
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VerificationBanner extends StatelessWidget {
  const _VerificationBanner({
    required this.farmer,
    required this.busy,
    required this.documents,
    required this.onUpload,
    required this.onResubmit,
  });

  final FarmerProfile farmer;
  final bool busy;
  final int documents;
  final VoidCallback onUpload;
  final VoidCallback onResubmit;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final Color soft;
    final IconData icon;
    final String title;
    final String body;
    switch (farmer.verificationStatus) {
      case 'approved':
        color = AppColors.primaryDark;
        soft = AppColors.successSoft;
        icon = Icons.verified_rounded;
        title = context.tr('Your farm is verified');
        body = context.tr('Your products are visible to customers.');
      case 'rejected':
        color = AppColors.danger;
        soft = AppColors.dangerSoft;
        icon = Icons.error_outline_rounded;
        title = context.tr('Verification was rejected');
        body = farmer.verificationNote ??
            context.tr('Fix the issue, then send your farm for review again.');
      default:
        color = AppColors.warning;
        soft = AppColors.warningSoft;
        icon = Icons.hourglass_top_rounded;
        title = context.tr('Verification is pending');
        body = context.tr(
          'Upload a farm proof document (Aadhaar, land record, or FSSAI licence photo). An admin will review it.',
        );
    }
    final pending = farmer.verificationStatus == 'pending';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800, color: color),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!farmer.isApproved) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : onUpload,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(context.tr('Upload document')),
                ),
                if (farmer.isRejected)
                  FilledButton(
                    onPressed: busy ? null : onResubmit,
                    child: Text(context.tr('Send for review again')),
                  ),
                Text(
                  context.tr(
                    '{count} document(s) uploaded',
                    params: {'count': '$documents'},
                  ),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
          ],
          if (pending && documents == 0) ...[
            const SizedBox(height: 8),
            Text(
              context.tr('Upload at least one document so the admin can verify you.'),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.warning, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
