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

class FarmerOrdersScreen extends ConsumerStatefulWidget {
  const FarmerOrdersScreen({super.key});

  @override
  ConsumerState<FarmerOrdersScreen> createState() => _FarmerOrdersScreenState();
}

class _FarmerOrdersScreenState extends ConsumerState<FarmerOrdersScreen> {
  late Future<List<FarmerOrder>> _future;
  String _filter = 'active';

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<FarmerOrder>> _load() async {
    final farmer = await ref.read(currentFarmerProvider.future);
    if (farmer == null) return const [];
    return _repo.fetchFarmerOrders(farmer.id);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<FarmerOrder>>(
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
        final all = snapshot.data ?? const <FarmerOrder>[];
        final closed = ['completed', 'rejected', 'cancelled', 'failed'];
        final orders = switch (_filter) {
          'active' => all.where((o) => !closed.contains(o.status)).toList(),
          'closed' => all.where((o) => closed.contains(o.status)).toList(),
          _ => all,
        };
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Orders'),
                subtitle: context.tr('Accept orders, pack them, and update delivery status.'),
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
                  ChoiceChip(
                    label: Text(context.tr('Active')),
                    selected: _filter == 'active',
                    onSelected: (_) => setState(() => _filter = 'active'),
                  ),
                  ChoiceChip(
                    label: Text(context.tr('Closed')),
                    selected: _filter == 'closed',
                    onSelected: (_) => setState(() => _filter = 'closed'),
                  ),
                  ChoiceChip(
                    label: Text(context.tr('All')),
                    selected: _filter == 'all',
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (orders.isEmpty)
                EmptyView(
                  icon: Icons.receipt_long_outlined,
                  title: context.tr('No orders here'),
                  message: context.tr(
                    'New customer orders will appear here as soon as they are placed.',
                  ),
                )
              else
                for (final order in orders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _FarmerOrderCard(
                      order: order,
                      onTap: () async {
                        await context.push('/farmer/orders/${order.id}');
                        if (mounted) _reload();
                      },
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _FarmerOrderCard extends StatelessWidget {
  const _FarmerOrderCard({required this.order, required this.onTap});

  final FarmerOrder order;
  final VoidCallback onTap;

  String _nextActionLabel(BuildContext context) {
    switch (order.status) {
      case 'pending':
        return context.tr('Accept or reject');
      case 'accepted':
        return context.tr('Start preparing');
      case 'preparing':
        return order.deliveryMethod == 'farmer_delivery'
            ? context.tr('Mark ready for delivery')
            : context.tr('Mark ready for pickup');
      case 'ready_for_delivery':
        return context.tr('Start delivery');
      case 'ready_for_pickup':
        return context.tr('Waiting for pickup');
      case 'out_for_delivery':
        return context.tr('Mark delivered');
      case 'delivered':
        return context.tr('Complete order');
      default:
        return context.tr('View order');
    }
  }

  @override
  Widget build(BuildContext context) {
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
                      order.orderNumber,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  StatusChip(status: order.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${order.customerName} • ${formatDateTime(order.createdAt)}',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.inkMuted),
              ),
              const SizedBox(height: 8),
              for (final item in order.items.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '${formatQty(item.quantity)} × ${item.productName}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              if (order.items.length > 3)
                Text(
                  context.tr(
                    '+{count} more item(s)',
                    params: {'count': '${order.items.length - 3}'},
                  ),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.inkMuted),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('You earn'),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.inkMuted),
                        ),
                        Text(
                          formatInr(order.farmerEarnings),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _nextActionLabel(context),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                        ),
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

class FarmerOrderDetailScreen extends ConsumerStatefulWidget {
  const FarmerOrderDetailScreen({super.key, required this.farmerOrderId});

  final String farmerOrderId;

  @override
  ConsumerState<FarmerOrderDetailScreen> createState() =>
      _FarmerOrderDetailScreenState();
}

class _FarmerOrderDetailScreenState extends ConsumerState<FarmerOrderDetailScreen> {
  late Future<FarmerOrder?> _future;
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<FarmerOrder?> _load() async {
    final farmer = await ref.read(currentFarmerProvider.future);
    if (farmer == null) return null;
    final orders = await _repo.fetchFarmerOrders(farmer.id);
    for (final order in orders) {
      if (order.id == widget.farmerOrderId) return order;
    }
    return null;
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _update(String status, {bool needsReason = false}) async {
    String? reason;
    if (needsReason) {
      reason = await showReasonDialog(
        context,
        title: context.tr('Give a reason'),
        confirmLabel: context.tr('Confirm'),
      );
      if (reason == null) return;
    }
    setState(() => _busy = true);
    try {
      await _repo.updateFarmerOrderStatus(widget.farmerOrderId, status, reason: reason);
      if (mounted) {
        showAppSnack(context, context.tr('Order status updated.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _actions(FarmerOrder order) {
    final platform = order.deliveryMethod == 'platform_delivery';
    switch (order.status) {
      case 'pending':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('accepted'),
            icon: const Icon(Icons.check_rounded),
            label: Text(context.tr('Accept order')),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _update('rejected', needsReason: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            icon: const Icon(Icons.close_rounded),
            label: Text(context.tr('Reject order')),
          ),
        ];
      case 'accepted':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('preparing'),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(context.tr('Start preparing')),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _update('cancelled', needsReason: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            icon: const Icon(Icons.cancel_outlined),
            label: Text(context.tr('Cancel order')),
          ),
        ];
      case 'preparing':
        return [
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _update(platform ? 'ready_for_pickup' : 'ready_for_delivery'),
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(
              platform
                  ? context.tr('Mark ready for pickup')
                  : context.tr('Mark ready for delivery'),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _update('cancelled', needsReason: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            icon: const Icon(Icons.cancel_outlined),
            label: Text(context.tr('Cancel order')),
          ),
        ];
      case 'ready_for_delivery':
        if (platform) return const [];
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('out_for_delivery'),
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(context.tr('Start delivery')),
          ),
        ];
      case 'out_for_delivery':
        if (platform) return const [];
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
            label: Text(context.tr('Mark failed')),
          ),
        ];
      case 'delivered':
        return [
          FilledButton.icon(
            onPressed: _busy ? null : () => _update('completed'),
            icon: const Icon(Icons.done_all_rounded),
            label: Text(context.tr('Complete order')),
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
        title: Text(context.tr('Order details')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<FarmerOrder?>(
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
          final order = snapshot.data;
          if (order == null) {
            return EmptyView(
              icon: Icons.search_off_rounded,
              title: context.tr('Order not found'),
              message: context.tr('This order does not belong to your farm.'),
            );
          }
          final actions = _actions(order);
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
                                order.orderNumber,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            StatusChip(status: order.status),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatDateTime(order.createdAt),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.inkMuted),
                        ),
                        const SizedBox(height: 12),
                        InfoRow(
                          label: context.tr('Delivery method'),
                          value: order.deliveryMethod == 'farmer_delivery'
                              ? context.tr('Farmer delivery')
                              : context.tr('AgroConnect delivery'),
                        ),
                        InfoRow(
                          label: context.tr('Payment'),
                          value: order.paymentMethod == 'cod'
                              ? context.tr('Cash on Delivery')
                              : context.tr('Online payment'),
                        ),
                        InfoRow(label: context.tr('Items subtotal'), value: formatInr(order.subtotal)),
                        InfoRow(
                          label: context.tr('Commission'),
                          value: '- ${formatInr(order.commissionAmount)}',
                        ),
                        InfoRow(
                          label: context.tr('Delivery charges'),
                          value: formatInr(order.deliveryCharges),
                        ),
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr('You earn'),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              formatInr(order.farmerEarnings),
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryDark,
                                  ),
                            ),
                          ],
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
                          context.tr('Items'),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        for (final item in order.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${formatQty(item.quantity)} ${unitLabel(context, item.unit)} × ${item.productName}',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatInr(item.lineTotal),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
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
                          context.tr('Customer and delivery'),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(order.customerName, style: Theme.of(context).textTheme.bodyMedium),
                        if (order.customerPhone != null)
                          Text(
                            order.customerPhone!,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          addressLine(order.deliveryAddress),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                        ),
                        if (order.delivery != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${context.tr('Delivery status')}: ${statusLabel(context, order.delivery!.status)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (order.delivery!.partnerName != null)
                            Text(
                              '${context.tr('Delivery partner')}: ${order.delivery!.partnerName}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                        if (order.cancellationReason != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${context.tr('Reason')}: ${order.cancellationReason}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.danger),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Wrap(spacing: 10, runSpacing: 10, children: actions),
                  ],
                  if (order.deliveryMethod == 'platform_delivery' &&
                      order.status == 'ready_for_pickup') ...[
                    const SizedBox(height: 12),
                    Text(
                      context.tr(
                        'AgroConnect control room will assign a delivery partner for pickup.',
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
          );
        },
      ),
    );
  }
}
