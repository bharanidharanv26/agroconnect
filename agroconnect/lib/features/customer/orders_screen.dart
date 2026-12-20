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

class CustomerOrdersScreen extends ConsumerStatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  ConsumerState<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends ConsumerState<CustomerOrdersScreen> {
  late Future<List<Order>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Order>> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return const [];
    return _repo.fetchMyOrders(userId);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Order>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return LoadingView(message: context.tr('Loading your orders...'));
        }
        if (snapshot.hasError) {
          return ErrorView(
            message: appErrorMessage(context, snapshot.error!),
            onRetry: _reload,
          );
        }
        final orders = snapshot.data ?? const [];
        if (orders.isEmpty) {
          return EmptyView(
            icon: Icons.receipt_long_outlined,
            title: context.tr('No orders yet'),
            message: context.tr('Your orders will appear here after checkout.'),
            action: FilledButton.icon(
              onPressed: () => context.go('/customer'),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(context.tr('Browse marketplace')),
            ),
          );
        }
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('My orders'),
                subtitle: context.tr('Track every order from farm to doorstep.'),
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 16),
              for (final order in orders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _OrderCard(
                    order: order,
                    onTap: () async {
                      await context.push('/customer/orders/${order.id}');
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

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final itemCount = order.farmerOrders.fold<int>(
      0,
      (sum, fo) => sum + fo.items.length,
    );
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
              const SizedBox(height: 6),
              Text(
                formatDateTime(order.placedAt),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.inkMuted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '$itemCount ${context.tr('items')}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text('•', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    '${order.farmerOrders.length} ${context.tr('farmers')}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text('•', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    order.paymentMethod == 'cod'
                        ? context.tr('Cash on Delivery')
                        : context.tr('Online payment'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Total'),
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: AppColors.inkMuted),
                    ),
                  ),
                  Text(
                    formatInr(order.grandTotal),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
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

class CustomerOrderDetailScreen extends ConsumerStatefulWidget {
  const CustomerOrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<CustomerOrderDetailScreen> createState() =>
      _CustomerOrderDetailScreenState();
}

class _CustomerOrderDetailScreenState
    extends ConsumerState<CustomerOrderDetailScreen> {
  late Future<Order?> _future;
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchOrder(widget.orderId);
  }

  void _reload() => setState(() => _future = _repo.fetchOrder(widget.orderId));

  Future<void> _cancel(Order order) async {
    final reason = await showReasonDialog(
      context,
      title: context.tr('Cancel order'),
      confirmLabel: context.tr('Cancel order'),
      hint: context.tr('Tell us why you want to cancel'),
    );
    if (reason == null) return;
    setState(() => _busy = true);
    try {
      await _repo.cancelOrder(order.id, reason);
      if (mounted) {
        showAppSnack(context, context.tr('Order cancelled.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReceived(Order order) async {
    final ok = await showConfirmDialog(
      context,
      title: context.tr('Confirm delivery'),
      message: context.tr(
        'Confirm that you received this order. The farmer payout is released after this step.',
      ),
      confirmLabel: context.tr('Yes, I received it'),
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _repo.confirmOrderReceived(order.id);
      if (mounted) {
        showAppSnack(context, context.tr('Thank you for confirming.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _canCancel(Order order) =>
      order.farmerOrders.isNotEmpty &&
      order.farmerOrders.every((fo) => fo.status == 'pending');

  bool _canConfirm(Order order) =>
      order.farmerOrders.any((fo) => fo.status == 'delivered');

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
      body: FutureBuilder<Order?>(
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
              message: context.tr('This order does not exist or is not yours.'),
            );
          }
          return PagePadding(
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
                        context.tr(
                          'Placed on {date}',
                          params: {'date': formatDateTime(order.placedAt)},
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: 12),
                      InfoRow(
                        label: context.tr('Payment'),
                        value: order.paymentMethod == 'cod'
                            ? context.tr('Cash on Delivery')
                            : context.tr('Online payment'),
                      ),
                      InfoRow(
                        label: context.tr('Payment status'),
                        value: statusLabel(context, order.paymentStatus),
                      ),
                      InfoRow(
                        label: context.tr('Items subtotal'),
                        value: formatInr(order.subtotal),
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
                              context.tr('Total'),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          Text(
                            formatInr(order.grandTotal),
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
                        context.tr('Delivery address'),
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        addressLine(order.deliveryAddress),
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                      ),
                      if (order.notes != null && order.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${context.tr('Notes')}: ${order.notes}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                for (final farmerOrder in order.farmerOrders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _FarmerOrderPanel(farmerOrder: farmerOrder),
                  ),
                if (_canCancel(order) || _canConfirm(order)) ...[
                  const SizedBox(height: 6),
                  if (_canConfirm(order))
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _confirmReceived(order),
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: Text(context.tr('Confirm that I received the order')),
                    ),
                  if (_canCancel(order)) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _cancel(order),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(color: AppColors.danger),
                      ),
                      icon: const Icon(Icons.cancel_outlined),
                      label: Text(context.tr('Cancel order')),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FarmerOrderPanel extends StatelessWidget {
  const _FarmerOrderPanel({required this.farmerOrder});

  final FarmerOrder farmerOrder;

  @override
  Widget build(BuildContext context) {
    final delivery = farmerOrder.delivery;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.agriculture_outlined, color: AppColors.primaryDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('Farmer order'),
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              StatusChip(status: farmerOrder.status),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in farmerOrder.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${formatQty(item.quantity)} × ${item.productName}',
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
          const Divider(height: 20),
          InfoRow(
            label: context.tr('Delivery method'),
            value: farmerOrder.deliveryMethod == 'farmer_delivery'
                ? context.tr('Farmer delivery')
                : context.tr('AgroConnect delivery'),
          ),
          if (delivery != null)
            InfoRow(
              label: context.tr('Delivery status'),
              value: statusLabel(context, delivery.status),
            ),
          if (farmerOrder.cancellationReason != null)
            InfoRow(
              label: context.tr('Reason'),
              value: farmerOrder.cancellationReason!,
            ),
        ],
      ),
    );
  }
}
