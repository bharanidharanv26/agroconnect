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

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  late Future<Map<String, int>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchAdminCounts();
  }

  void _reload() => setState(() => _future = _repo.fetchAdminCounts());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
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
        final counts = snapshot.data ?? const <String, int>{};
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Admin dashboard'),
                subtitle: context.tr(
                  'Approve farmers, watch orders, and keep deliveries moving.',
                ),
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 4
                      : constraints.maxWidth >= 560
                          ? 3
                          : 2;
                  final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.agriculture_outlined,
                          label: context.tr('Farmers pending'),
                          value: counts['farmersPending'] ?? 0,
                          color: AppColors.warning,
                          onTap: () => context.go('/admin/farmers'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.verified_outlined,
                          label: context.tr('Farmers approved'),
                          value: counts['farmersApproved'] ?? 0,
                          color: AppColors.primaryDark,
                          onTap: () => context.go('/admin/farmers'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.receipt_long_outlined,
                          label: context.tr('Active orders'),
                          value: counts['ordersActive'] ?? 0,
                          color: AppColors.info,
                          onTap: () => context.go('/admin/orders'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.local_shipping_outlined,
                          label: context.tr('Deliveries to assign'),
                          value: counts['deliveriesPending'] ?? 0,
                          color: AppColors.danger,
                          onTap: () => context.go('/admin/deliveries'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.people_outline_rounded,
                          label: context.tr('Users'),
                          value: counts['users'] ?? 0,
                          color: AppColors.primaryDark,
                          onTap: () => context.push('/admin/users'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.inventory_2_outlined,
                          label: context.tr('Products'),
                          value: counts['products'] ?? 0,
                          color: AppColors.primary,
                          onTap: () => context.go('/admin/orders'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.support_agent_rounded,
                          label: context.tr('Open tickets'),
                          value: counts['ticketsOpen'] ?? 0,
                          color: AppColors.warning,
                          onTap: () => context.push('/admin/support'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _AdminStat(
                          icon: Icons.receipt_outlined,
                          label: context.tr('All orders'),
                          value: counts['orders'] ?? 0,
                          color: AppColors.inkMuted,
                          onTap: () => context.go('/admin/orders'),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Admin tools'),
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
                        OutlinedButton.icon(
                          onPressed: () => context.go('/admin/farmers'),
                          icon: const Icon(Icons.agriculture_outlined),
                          label: Text(context.tr('Verify farmers')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/admin/deliveries'),
                          icon: const Icon(Icons.local_shipping_outlined),
                          label: Text(context.tr('Assign deliveries')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/admin/pincodes'),
                          icon: const Icon(Icons.location_on_outlined),
                          label: Text(context.tr('Serviceable pincodes')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/admin/support'),
                          icon: const Icon(Icons.support_agent_rounded),
                          label: Text(context.tr('Support tickets')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/admin/payments'),
                          icon: const Icon(Icons.payments_outlined),
                          label: Text(context.tr('Payments and payouts')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/admin/audit'),
                          icon: const Icon(Icons.policy_outlined),
                          label: Text(context.tr('Audit log')),
                        ),
                      ],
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

class _AdminStat extends StatelessWidget {
  const _AdminStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final int value;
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
              '$value',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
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

class AdminFarmersScreen extends ConsumerStatefulWidget {
  const AdminFarmersScreen({super.key});

  @override
  ConsumerState<AdminFarmersScreen> createState() => _AdminFarmersScreenState();
}

class _AdminFarmersScreenState extends ConsumerState<AdminFarmersScreen> {
  late Future<List<FarmerProfile>> _future;
  String _filter = 'pending';
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchFarmersForAdmin();
  }

  void _reload() => setState(() => _future = _repo.fetchFarmersForAdmin());

  Future<void> _decide(FarmerProfile farmer, String status) async {
    String? note;
    if (status == 'rejected') {
      note = await showReasonDialog(
        context,
        title: context.tr('Why is this farm rejected?'),
        confirmLabel: context.tr('Reject'),
        hint: context.tr('Tell the farmer what to fix'),
      );
      if (note == null) return;
    }
    setState(() => _busy = true);
    try {
      await _repo.reviewFarmerVerification(farmer.id, status, note: note);
      if (mounted) {
        showAppSnack(
          context,
          status == 'approved'
              ? context.tr('Farm approved.')
              : context.tr('Farm rejected.'),
        );
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _viewDocuments(FarmerProfile farmer) async {
    try {
      final paths = await _repo.listVerificationDocuments(farmer.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(farmer.farmName),
          content: SizedBox(
            width: 520,
            child: paths.isEmpty
                ? Text(context.tr('No documents uploaded by this farmer yet.'))
                : FutureBuilder<List<String>>(
                    future: Future.wait(
                      paths.map((p) => _repo.signedUrl('farmer-verification', p)),
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const SizedBox(
                          height: 120,
                          child: LoadingView(),
                        );
                      }
                      if (snapshot.hasError) {
                        return Text(
                          appErrorMessage(context, snapshot.error!),
                        );
                      }
                      final urls = snapshot.data ?? const [];
                      return SizedBox(
                        height: 420,
                        child: ListView.separated(
                          itemCount: urls.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) => ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            child: Image.network(
                              urls[index],
                              fit: BoxFit.contain,
                              height: 260,
                              errorBuilder: (_, _, _) => Text(
                                context.tr('Document {n} could not be shown.', params: {
                                  'n': '${index + 1}',
                                }),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.tr('Close')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<FarmerProfile>>(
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
        final all = snapshot.data ?? const <FarmerProfile>[];
        final farmers = _filter == 'all'
            ? all
            : all.where((f) => f.verificationStatus == _filter).toList();
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Farmers'),
                subtitle: context.tr(
                  'Check the documents, then approve or reject each farm.',
                ),
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in {
                    'pending': context.tr('Pending'),
                    'approved': context.tr('Approved'),
                    'rejected': context.tr('Rejected'),
                    'all': context.tr('All'),
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _filter == entry.key,
                      onSelected: (_) => setState(() => _filter = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (farmers.isEmpty)
                EmptyView(
                  icon: Icons.agriculture_outlined,
                  title: context.tr('No farmers in this list'),
                )
              else
                for (final farmer in farmers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  farmer.farmName,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              StatusChip(
                                status: farmer.verificationStatus,
                                labelOverride: statusLabel(
                                  context,
                                  farmer.verificationStatus,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              farmer.ownerName,
                              farmer.ownerEmail,
                              farmer.ownerPhone,
                            ].whereType<String>().join(' • '),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              farmer.village,
                              farmer.taluk,
                              farmer.city,
                              farmer.district,
                              farmer.pincode,
                            ].whereType<String>().join(', '),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                          if (farmer.description != null &&
                              farmer.description!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(farmer.description!),
                          ],
                          if (farmer.verificationNote != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              '${context.tr('Note')}: ${farmer.verificationNote}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.danger),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _viewDocuments(farmer),
                                icon: const Icon(Icons.description_outlined, size: 18),
                                label: Text(context.tr('Documents')),
                              ),
                              if (farmer.verificationStatus != 'approved')
                                FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _decide(farmer, 'approved'),
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                  label: Text(context.tr('Approve')),
                                ),
                              if (farmer.verificationStatus != 'rejected')
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _decide(farmer, 'rejected'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.danger,
                                    side: const BorderSide(color: AppColors.danger),
                                  ),
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  label: Text(context.tr('Reject')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
