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
import '../../core/utils/currency.dart';
import '../../shared/widgets/ui.dart';
import '../common/account_screen.dart';

class DeliveryHomeScreen extends ConsumerStatefulWidget {
  const DeliveryHomeScreen({super.key});

  @override
  ConsumerState<DeliveryHomeScreen> createState() => _DeliveryHomeScreenState();
}

class _DeliveryHomeScreenState extends ConsumerState<DeliveryHomeScreen> {
  late Future<(DeliveryPartner?, List<DeliveryInfo>)> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(DeliveryPartner?, List<DeliveryInfo>)> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return (null, const <DeliveryInfo>[]);
    final partner = await _repo.fetchMyPartner(userId);
    if (partner == null) return (null, const <DeliveryInfo>[]);
    final deliveries = await _repo.fetchPartnerDeliveries(partner.id);
    return (partner, deliveries);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(DeliveryPartner?, List<DeliveryInfo>)>(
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
        final partner = snapshot.data?.$1;
        final deliveries = snapshot.data?.$2 ?? const <DeliveryInfo>[];
        if (partner == null) {
          return EmptyView(
            icon: Icons.local_shipping_outlined,
            title: context.tr('Delivery partner profile not found'),
            message: context.tr(
              'Ask an AgroConnect admin to add you as a delivery partner.',
            ),
          );
        }
        final active = deliveries
            .where((d) => !['delivered', 'failed', 'cancelled'].contains(d.status))
            .toList();
        final done = deliveries
            .where((d) => ['delivered', 'failed', 'cancelled'].contains(d.status))
            .toList();
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('My deliveries'),
                subtitle:
                    '${partner.fullName} • ${partner.serviceDistrict ?? context.tr('Tamil Nadu')}',
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('Active deliveries'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (active.isEmpty)
                AppCard(
                  child: Text(
                    context.tr('No active deliveries right now.'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                for (final delivery in active)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _DeliveryCard(
                      delivery: delivery,
                      onTap: () async {
                        await context.push('/delivery/job/${delivery.id}');
                        if (mounted) _reload();
                      },
                    ),
                  ),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  context.tr('Completed deliveries'),
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                for (final delivery in done)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _DeliveryCard(
                      delivery: delivery,
                      onTap: () async {
                        await context.push('/delivery/job/${delivery.id}');
                        if (mounted) _reload();
                      },
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({required this.delivery, required this.onTap});

  final DeliveryInfo delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final order = delivery.farmerOrder;
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order?.orderNumber ?? delivery.farmerOrderId,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  StatusChip(status: delivery.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 16, color: AppColors.inkMuted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      order?.customerName ?? '-',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_on_outlined, size: 16, color: AppColors.inkMuted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      addressLine(delivery.deliveryAddress),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.inkMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Collect on delivery'),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.inkMuted),
                    ),
                  ),
                  Text(
                    formatInr(order?.total ?? 0),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DeliveryDetailScreen extends ConsumerStatefulWidget {
  const DeliveryDetailScreen({super.key, required this.deliveryId});

  final String deliveryId;

  @override
  ConsumerState<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends ConsumerState<DeliveryDetailScreen> {
  late Future<DeliveryInfo?> _future;
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DeliveryInfo?> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return null;
    final partner = await _repo.fetchMyPartner(userId);
    if (partner == null) return null;
    final deliveries = await _repo.fetchPartnerDeliveries(partner.id);
    for (final delivery in deliveries) {
      if (delivery.id == widget.deliveryId) return delivery;
    }
    return null;
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _update(String status, {bool needsReason = false}) async {
    String? reason;
    if (needsReason) {
      reason = await showReasonDialog(
        context,
        title: context.tr('Why did the delivery fail?'),
        confirmLabel: context.tr('Confirm'),
      );
      if (reason == null) return;
    }
    setState(() => _busy = true);
    try {
      await _repo.updateDeliveryStatus(widget.deliveryId, status, reason: reason);
      if (mounted) {
        showAppSnack(context, context.tr('Delivery updated.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _actions(DeliveryInfo delivery) {
    switch (delivery.status) {
      case 'assigned':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('picked_up'),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(context.tr('Mark picked up')),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _update('failed', needsReason: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            icon: const Icon(Icons.error_outline_rounded),
            label: Text(context.tr('Report problem')),
          ),
        ];
      case 'picked_up':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('out_for_delivery'),
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(context.tr('Out for delivery')),
          ),
        ];
      case 'out_for_delivery':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('delivered'),
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: Text(context.tr('Mark delivered')),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _update('failed', needsReason: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            icon: const Icon(Icons.error_outline_rounded),
            label: Text(context.tr('Report problem')),
          ),
        ];
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Delivery details')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<DeliveryInfo?>(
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
          final delivery = snapshot.data;
          if (delivery == null) {
            return EmptyView(
              icon: Icons.search_off_rounded,
              title: context.tr('Delivery not found'),
              message: context.tr('This delivery is not assigned to you.'),
            );
          }
          final order = delivery.farmerOrder;
          final actions = _actions(delivery);
          return PagePadding(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                order?.orderNumber ?? '',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            StatusChip(status: delivery.status),
                          ],
                        ),
                        const SizedBox(height: 10),
                        InfoRow(
                          label: context.tr('Collect on delivery'),
                          value: formatInr(order?.total ?? 0),
                        ),
                        InfoRow(
                          label: context.tr('Delivery fee'),
                          value: formatInr(delivery.deliveryFee),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Pickup from farm'),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          addressLine(delivery.pickupAddress),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          context.tr('Deliver to customer'),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          order?.customerName ?? '',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (order?.customerPhone != null)
                          Text(
                            order!.customerPhone!,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        Text(
                          addressLine(delivery.deliveryAddress),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  if (order != null && order.items.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('Items'),
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          for (final item in order.items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '${formatQty(item.quantity)} ${unitLabel(context, item.unit)} × ${item.productName}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (delivery.failureReason != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${context.tr('Problem')}: ${delivery.failureReason}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.danger),
                    ),
                  ],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Wrap(spacing: 10, runSpacing: 10, children: actions),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Delivery partner account tab: shows partner details and sign out.
class DeliveryAccountScreen extends ConsumerWidget {
  const DeliveryAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const DeliveryPartnerAccount();
  }
}

class DeliveryPartnerAccount extends ConsumerWidget {
  const DeliveryPartnerAccount({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final future = ref.watch(currentUserProvider);
    if (future == null) return const LoadingView();
    return FutureBuilder<DeliveryPartner?>(
      future: AppRepository(ref.watch(supabaseProvider)).fetchMyPartner(future.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView();
        }
        final partner = snapshot.data;
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Partner details'),
                subtitle: context.tr('Your delivery partner profile.'),
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (partner == null)
                      Text(context.tr('No delivery partner profile found.'))
                    else ...[
                      InfoRow(label: context.tr('Name'), value: partner.fullName),
                      InfoRow(label: context.tr('Phone'), value: partner.phone),
                      InfoRow(
                        label: context.tr('Vehicle'),
                        value: [
                          partner.vehicleType,
                          partner.vehicleNumber,
                        ].whereType<String>().join(' • '),
                      ),
                      InfoRow(
                        label: context.tr('Service district'),
                        value: partner.serviceDistrict ?? '-',
                      ),
                    ],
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
