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
import '../common/profile_settings.dart';

typedef _CheckoutData = ({List<CartLine> lines, List<Address> addresses});

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  late Future<_CheckoutData> _future;
  final _notes = TextEditingController();
  String? _addressId;
  String _paymentMethod = 'cod';
  bool _placing = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<_CheckoutData> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return (lines: const <CartLine>[], addresses: const <Address>[]);
    final results = await Future.wait([
      _repo.fetchCart(userId),
      _repo.fetchAddresses(userId),
    ]);
    final lines = results[0] as List<CartLine>;
    final addresses = results[1] as List<Address>;
    if (_addressId == null && addresses.isNotEmpty) {
      final defaultAddress = addresses.firstWhere(
        (a) => a.isDefault,
        orElse: () => addresses.first,
      );
      _addressId = defaultAddress.id;
    }
    return (lines: lines, addresses: addresses);
  }

  Future<void> _addAddress() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AddressDialog(customerId: userId, makeDefault: true),
    );
    if (saved == true) {
      setState(() => _future = _load());
    }
  }

  Future<void> _placeOrder() async {
    final addressId = _addressId;
    if (addressId == null) {
      showAppSnack(context, context.tr('Select a delivery address first.'), error: true);
      return;
    }
    setState(() => _placing = true);
    try {
      final result = await _repo.placeOrder(
        addressId: addressId,
        paymentMethod: _paymentMethod,
        notes: _notes.text,
      );
      final orderId = result['order_id']?.toString();
      final orderNumber = result['order_number']?.toString() ?? '';
      ref.invalidate(cartCountProvider);
      ref.read(cartRevisionProvider.notifier).bump();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.tr('Order placed')),
          content: Text(
            context.tr(
              'Order {order} is confirmed. The farmers will start preparing it.',
              params: {'order': orderNumber},
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.tr('OK')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (orderId != null) {
        context.go('/customer/orders/$orderId');
      } else {
        context.go('/customer/orders');
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageCode =
        Localizations.localeOf(context).languageCode == 'ta' ? 'ta' : 'en';
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Checkout'))),
      body: FutureBuilder<_CheckoutData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final data = snapshot.data!;
          if (data.lines.isEmpty) {
            return EmptyView(
              icon: Icons.shopping_cart_outlined,
              title: context.tr('Your cart is empty'),
              message: context.tr('Add some produce before you check out.'),
              action: FilledButton(
                onPressed: () => context.go('/customer'),
                child: Text(context.tr('Browse marketplace')),
              ),
            );
          }

          var subtotal = 0.0;
          for (final line in data.lines) {
            subtotal += line.product.price * line.quantity;
          }

          return PagePadding(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;

                final addressCard = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('Delivery address'),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addAddress,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(context.tr('Add')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (data.addresses.isEmpty)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('You need a delivery address to place an order.'),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: _addAddress,
                              icon: const Icon(Icons.add_location_alt_outlined),
                              label: Text(context.tr('Add delivery address')),
                            ),
                          ],
                        )
                      else
                        RadioGroup<String>(
                          groupValue: _addressId,
                          onChanged: (value) => setState(() => _addressId = value),
                          child: Column(
                            children: [
                              for (final address in data.addresses)
                                RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: address.id,
                            title: Row(
                              children: [
                                Text(
                                  address.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                if (address.isDefault) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primarySoft,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.pill),
                                    ),
                                    child: Text(
                                      context.tr('Default'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: AppColors.primaryDark,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '${address.recipientName} • ${address.phone}\n${address.singleLine}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                            ),
                            isThreeLine: true,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );

                final paymentCard = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr('Payment method'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      RadioGroup<String>(
                        groupValue: _paymentMethod,
                        onChanged: (value) =>
                            setState(() => _paymentMethod = value ?? 'cod'),
                        child: Column(
                          children: [
                            RadioListTile<String>(
                              contentPadding: EdgeInsets.zero,
                              value: 'cod',
                              title: Text(context.tr('Cash on Delivery')),
                              subtitle: Text(
                                context.tr(
                                  'Pay the delivery partner when your order arrives.',
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.inkMuted),
                              ),
                            ),
                            RadioListTile<String>(
                              contentPadding: EdgeInsets.zero,
                              value: 'online',
                              enabled: false,
                              title: Text(context.tr('Online payment (coming soon)')),
                              subtitle: Text(
                                context.tr('Online payment is not enabled yet.'),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.inkMuted),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _notes,
                        maxLines: 2,
                        maxLength: 300,
                        decoration: InputDecoration(
                          labelText: context.tr('Order notes (optional)'),
                          hintText: context.tr('Landmark, delivery time, or other details'),
                        ),
                      ),
                    ],
                  ),
                );

                final summaryCard = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr('Order summary'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      for (final line in data.lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  '${formatQty(line.quantity)} × ${line.product.displayName(languageCode)}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                formatInr(line.product.price * line.quantity),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 22),
                      InfoRow(
                        label: context.tr('Items subtotal'),
                        value: formatInr(subtotal),
                      ),
                      InfoRow(
                        label: context.tr('Delivery charges'),
                        value: context.tr('Added by the server'),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          'The server confirms stock, delivery charges, and the final total when you place the order.',
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.inkMuted, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _placing ? null : _placeOrder,
                        icon: _placing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(context.tr('Place order')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _placing ? null : () => context.go('/customer/cart'),
                        child: Text(context.tr('Back to cart')),
                      ),
                    ],
                  ),
                );

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 7,
                        child: Column(
                          children: [
                            addressCard,
                            const SizedBox(height: 16),
                            paymentCard,
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(flex: 5, child: summaryCard),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    addressCard,
                    const SizedBox(height: 16),
                    paymentCard,
                    const SizedBox(height: 16),
                    summaryCard,
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}
