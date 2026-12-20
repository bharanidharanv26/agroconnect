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

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key, required this.onShop});

  final VoidCallback onShop;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  late Future<List<CartLine>> _future;
  String? _busyProductId;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<CartLine>> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return const [];
    return _repo.fetchCart(userId);
  }

  void _reload() {
    setState(() => _future = _load());
    ref.invalidate(cartCountProvider);
    ref.read(cartRevisionProvider.notifier).bump();
  }

  Future<void> _changeQty(CartLine line, double qty) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    setState(() => _busyProductId = line.product.id);
    try {
      await _repo.setCartQuantity(userId, line.product.id, qty);
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busyProductId = null);
    }
  }

  double _step(Product p) => p.minOrderQty >= 1 ? 1 : p.minOrderQty;

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode == 'ta' ? 'ta' : 'en';
    return FutureBuilder<List<CartLine>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return LoadingView(message: context.tr('Loading your cart...'));
        }
        if (snapshot.hasError) return ErrorView(message: appErrorMessage(context, snapshot.error!), onRetry: _reload);
        final lines = snapshot.data ?? const [];
        if (lines.isEmpty) {
          return EmptyView(
            icon: Icons.shopping_cart_outlined,
            title: context.tr('Your cart is empty'),
            message: context.tr('Add fresh produce from the marketplace to start an order.'),
            action: FilledButton.icon(
              onPressed: widget.onShop,
              icon: const Icon(Icons.storefront_outlined),
              label: Text(context.tr('Browse marketplace')),
            ),
          );
        }

        final groups = <String, List<CartLine>>{};
        for (final line in lines) {
          groups.putIfAbsent(line.product.farmerId, () => []).add(line);
        }
        var subtotal = 0.0;
        var items = 0.0;
        for (final line in lines) {
          subtotal += line.product.price * line.quantity;
          items += line.quantity;
        }

        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('Your cart'),
                subtitle: '${groups.length} ${context.tr('farmers')} • ${formatQty(items)} ${context.tr('items')}',
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 860;
                  final list = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in groups.entries) ...[
                        Row(
                          children: [
                            const Icon(Icons.agriculture_outlined, size: 19, color: AppColors.primaryDark),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                entry.value.first.product.farmName ?? context.tr('Farmer'),
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final line in entry.value)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _CartLineCard(
                              line: line,
                              languageCode: languageCode,
                              imageUrl: line.product.imagePath == null ? null : _repo.productImageUrl(line.product.imagePath!),
                              busy: _busyProductId == line.product.id,
                              onRemove: () => _changeQty(line, 0),
                              onMinus: line.quantity > line.product.minOrderQty
                                  ? () => _changeQty(
                                      line,
                                      (line.quantity - _step(line.product)).clamp(line.product.minOrderQty, 999999).toDouble(),
                                    )
                                  : null,
                              onPlus: line.quantity <
                                      (line.product.stock < line.product.maxOrderQty ? line.product.stock : line.product.maxOrderQty)
                                  ? () => _changeQty(
                                      line,
                                      (line.quantity + _step(line.product)).clamp(line.product.minOrderQty, line.product.stock < line.product.maxOrderQty ? line.product.stock : line.product.maxOrderQty).toDouble(),
                                    )
                                  : null,
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  );
                  final summary = AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(context.tr('Order summary'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        InfoRow(label: context.tr('Items subtotal'), value: formatInr(subtotal)),
                        InfoRow(
                          label: context.tr('Delivery charges'),
                          value: context.tr('Calculated at checkout'),
                        ),
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: Text(context.tr('Estimated total'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            ),
                            Text(formatInr(subtotal), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr('Final prices, delivery charges, and totals are confirmed by the server when you place the order.'),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted, height: 1.4),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () async {
                            await context.push('/customer/checkout');
                            if (mounted) _reload();
                          },
                          icon: const Icon(Icons.shopping_bag_outlined),
                          label: Text(context.tr('Proceed to checkout')),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: widget.onShop,
                          child: Text(context.tr('Add more products')),
                        ),
                      ],
                    ),
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: list),
                        const SizedBox(width: 20),
                        Expanded(flex: 4, child: summary),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [list, const SizedBox(height: 8), summary],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CartLineCard extends StatelessWidget {
  const _CartLineCard({
    required this.line,
    required this.languageCode,
    required this.imageUrl,
    required this.busy,
    required this.onRemove,
    required this.onMinus,
    required this.onPlus,
  });

  final CartLine line;
  final String languageCode;
  final String? imageUrl;
  final bool busy;
  final VoidCallback onRemove;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final p = line.product;
    final lineTotal = p.price * line.quantity;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              width: 72,
              height: 72,
              child: imageUrl == null
                  ? Container(color: AppColors.primarySoft, child: const Icon(Icons.eco_rounded, color: AppColors.primary))
                  : Image.network(
                      imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(color: AppColors.primarySoft, child: const Icon(Icons.eco_rounded, color: AppColors.primary)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        p.displayName(languageCode),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr('Remove'),
                      onPressed: busy ? null : onRemove,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.danger),
                    ),
                  ],
                ),
                Text(
                  '${formatInr(p.price)} / ${unitLabel(context, p.unit)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : onMinus,
                      icon: const Icon(Icons.remove_rounded, size: 18),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '${formatQty(line.quantity)} ${unitLabel(context, p.unit)}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : onPlus,
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                    const Spacer(),
                    Text(
                      formatInr(lineTotal),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                if (line.quantity > p.stock)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      context.tr('Only {count} left in stock', params: {'count': formatQty(p.stock)}),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.danger),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
