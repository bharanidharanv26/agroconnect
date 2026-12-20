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

class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  late Future<List<Order>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchAllOrders();
  }

  void _reload() => setState(() => _future = _repo.fetchAllOrders());

  Future<void> _showOrder(Order order) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(order.orderNumber),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow(label: context.tr('Customer'), value: order.customerName ?? '-'),
                InfoRow(label: context.tr('Placed'), value: formatDateTime(order.placedAt)),
                InfoRow(
                  label: context.tr('Payment'),
                  value: order.paymentMethod == 'cod'
                      ? context.tr('Cash on Delivery')
                      : context.tr('Online payment'),
                ),
                InfoRow(label: context.tr('Total'), value: formatInr(order.grandTotal)),
                const Divider(height: 22),
                for (final farmerOrder in order.farmerOrders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr('Farmer order'),
                                style: Theme.of(dialogContext)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            StatusChip(status: farmerOrder.status),
                          ],
                        ),
                        for (final item in farmerOrder.items)
                          Text(
                            '${formatQty(item.quantity)} × ${item.productName}',
                            style: Theme.of(dialogContext).textTheme.bodySmall,
                          ),
                        Text(
                          '${context.tr('Farmer earnings')}: ${formatInr(farmerOrder.farmerEarnings)}',
                          style: Theme.of(dialogContext)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                Text(
                  addressLine(order.deliveryAddress),
                  style: Theme.of(dialogContext)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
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
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Order>>(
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
        final orders = snapshot.data ?? const [];
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('All orders'),
                subtitle: context.tr('Every customer order across all farms.'),
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 16),
              if (orders.isEmpty)
                EmptyView(
                  icon: Icons.receipt_long_outlined,
                  title: context.tr('No orders yet'),
                )
              else
                for (final order in orders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        onTap: () => _showOrder(order),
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
                                '${order.customerName ?? '-'} • ${formatDateTime(order.placedAt)}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.inkMuted),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${order.farmerOrders.length} ${context.tr('farmers')} • ${order.paymentMethod == 'cod' ? context.tr('Cash on Delivery') : context.tr('Online payment')}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                  Text(
                                    formatInr(order.grandTotal),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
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

class AdminDeliveriesScreen extends ConsumerStatefulWidget {
  const AdminDeliveriesScreen({super.key});

  @override
  ConsumerState<AdminDeliveriesScreen> createState() =>
      _AdminDeliveriesScreenState();
}

class _AdminDeliveriesScreenState extends ConsumerState<AdminDeliveriesScreen> {
  late Future<(List<DeliveryInfo>, List<DeliveryPartner>)> _future;
  bool _busy = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(List<DeliveryInfo>, List<DeliveryPartner>)> _load() async {
    final results = await Future.wait([
      _repo.fetchAllDeliveries(),
      _repo.fetchDeliveryPartners(),
    ]);
    return (
      results[0] as List<DeliveryInfo>,
      results[1] as List<DeliveryPartner>,
    );
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _assign(DeliveryInfo delivery, List<DeliveryPartner> partners) async {
    if (partners.isEmpty) {
      showAppSnack(
        context,
        context.tr('Add a delivery partner first (Users action).'),
        error: true,
      );
      return;
    }
    String? partnerId = delivery.deliveryPartnerId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.tr('Assign delivery partner')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  delivery.farmerOrder?.orderNumber ?? '',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: partnerId,
                  decoration: InputDecoration(
                    labelText: context.tr('Delivery partner'),
                  ),
                  items: [
                    for (final partner in partners)
                      DropdownMenuItem(
                        value: partner.id,
                        child: Text(
                          '${partner.fullName}${partner.serviceDistrict == null ? '' : ' • ${partner.serviceDistrict}'}',
                        ),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() => partnerId = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: partnerId == null
                  ? null
                  : () => Navigator.of(dialogContext).pop(true),
              child: Text(context.tr('Assign')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || partnerId == null) return;
    setState(() => _busy = true);
    try {
      await _repo.assignDelivery(delivery.id, partnerId!);
      if (mounted) {
        showAppSnack(context, context.tr('Delivery assigned.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<DeliveryInfo>, List<DeliveryPartner>)>(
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
        final deliveries = snapshot.data?.$1 ?? const <DeliveryInfo>[];
        final partners = snapshot.data?.$2 ?? const <DeliveryPartner>[];
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Deliveries'),
                subtitle: context.tr(
                  'Assign a partner to each platform delivery. Farmers with their own delivery do not need one.',
                ),
                action: IconButton(
                  tooltip: context.tr('Refresh'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: 16),
              if (deliveries.isEmpty)
                EmptyView(
                  icon: Icons.local_shipping_outlined,
                  title: context.tr('No deliveries yet'),
                )
              else
                for (final delivery in deliveries)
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
                                  delivery.farmerOrder?.orderNumber ?? '',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              StatusChip(status: delivery.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            delivery.farmerOrder?.customerName ?? '',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            addressLine(delivery.deliveryAddress),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                delivery.partnerName == null
                                    ? context.tr('No partner assigned')
                                    : '${context.tr('Partner')}: ${delivery.partnerName}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _assign(delivery, partners),
                                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                                label: Text(
                                  delivery.deliveryPartnerId == null
                                      ? context.tr('Assign')
                                      : context.tr('Reassign'),
                                ),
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

class AdminMoreScreen extends ConsumerWidget {
  const AdminMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = <(IconData, String, String)>[
      (Icons.people_outline_rounded, context.tr('Users and roles'), '/admin/users'),
      (Icons.location_on_outlined, context.tr('Serviceable pincodes'), '/admin/pincodes'),
      (Icons.support_agent_rounded, context.tr('Support tickets'), '/admin/support'),
      (Icons.payments_outlined, context.tr('Payments and payouts'), '/admin/payments'),
      (Icons.policy_outlined, context.tr('Audit log'), '/admin/audit'),
      (Icons.notifications_none_rounded, context.tr('My notifications'), '/notifications'),
    ];
    return PagePadding(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: context.tr('More admin tools'),
            subtitle: context.tr('Users, delivery areas, money, and support.'),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    leading: Icon(tiles[i].$1, color: AppColors.primaryDark),
                    title: Text(tiles[i].$2),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.inkMuted,
                    ),
                    onTap: () => context.push(tiles[i].$3),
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
  }
}
