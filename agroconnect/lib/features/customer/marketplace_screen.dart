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

class MarketplaceScreen extends ConsumerStatefulWidget {
  const MarketplaceScreen({super.key});

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen> {
  final _search = TextEditingController();
  late Future<List<Category>> _categoriesFuture;
  late Future<List<Product>> _productsFuture;
  String? _categoryId;
  String _query = '';
  String? _addingId;

  @override
  void initState() {
    super.initState();
    _categoriesFuture = _repo.fetchCategories();
    _productsFuture = _loadProducts();
  }

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Product>> _loadProducts() => _repo.fetchProducts(categoryId: _categoryId, search: _query);

  void _reload() => setState(() => _productsFuture = _loadProducts());

  Future<void> _add(Product product) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    setState(() => _addingId = product.id);
    try {
      await _repo.addToCart(userId, product);
      ref.invalidate(cartCountProvider);
      ref.read(cartRevisionProvider.notifier).bump();
      if (mounted) showAppSnack(context, context.tr('Added to cart'));
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _addingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode == 'ta' ? 'ta' : 'en';
    return PagePadding(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: context.tr('Fresh from Tamil Nadu farms'),
            subtitle: context.tr('Buy directly from verified farmers near you.'),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) {
                      _query = v;
                      _reload();
                    },
                    decoration: InputDecoration(
                      hintText: context.tr('Search vegetables, fruits, grains...'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr('Clear'),
                              onPressed: () {
                                _search.clear();
                                _query = '';
                                _reload();
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () {
                    _query = _search.text;
                    _reload();
                  },
                  child: Text(context.tr('Search')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Category>>(
            future: _categoriesFuture,
            builder: (context, snapshot) {
              final categories = snapshot.data ?? const <Category>[];
              if (categories.isEmpty) return const SizedBox.shrink();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(context.tr('All')),
                        selected: _categoryId == null,
                        onSelected: (_) {
                          setState(() => _categoryId = null);
                          _reload();
                        },
                      ),
                    ),
                    for (final c in categories)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(c.label(languageCode)),
                          selected: _categoryId == c.id,
                          onSelected: (_) {
                            setState(() => _categoryId = c.id);
                            _reload();
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          FutureBuilder<List<Product>>(
            future: _productsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: LoadingView(message: 'Loading products...'),
                );
              }
              if (snapshot.hasError) {
                return ErrorView(message: appErrorMessage(context, snapshot.error!), onRetry: _reload);
              }
              final products = snapshot.data ?? const [];
              if (products.isEmpty) {
                return EmptyView(
                  icon: Icons.storefront_outlined,
                  title: context.tr('No products found'),
                  message: context.tr('Try another category or search word. Farmers add fresh stock every day.'),
                  action: OutlinedButton(onPressed: _reload, child: Text(context.tr('Refresh'))),
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final maxExtent = constraints.maxWidth < 640 ? 520.0 : 300.0;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: maxExtent,
                      mainAxisExtent: 368,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final p = products[index];
                      return ProductCard(
                        product: p,
                        languageCode: languageCode,
                        imageUrl: p.imagePath == null ? null : _repo.productImageUrl(p.imagePath!),
                        adding: _addingId == p.id,
                        onTap: () async {
                          await context.push('/product/${p.id}');
                          if (mounted) {
                            ref.invalidate(cartCountProvider);
                            _reload();
                          }
                        },
                        onAdd: p.inStock ? () => _add(p) : null,
                      );
                    },
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.languageCode,
    this.imageUrl,
    this.adding = false,
    this.onTap,
    this.onAdd,
    this.manageLabel,
  });

  final Product product;
  final String languageCode;
  final String? imageUrl;
  final bool adding;
  final VoidCallback? onTap;
  final VoidCallback? onAdd;
  final String? manageLabel;

  @override
  Widget build(BuildContext context) {
    final category = languageCode == 'ta' && product.categoryNameTa != null
        ? product.categoryNameTa!
        : product.categoryName;
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
              child: SizedBox(
                height: 140,
                child: imageUrl == null
                    ? Container(
                        color: AppColors.primarySoft,
                        child: const Icon(Icons.eco_rounded, size: 48, color: AppColors.primary),
                      )
                    : Image.network(
                        imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: AppColors.primarySoft,
                          child: const Icon(Icons.eco_rounded, size: 48, color: AppColors.primary),
                        ),
                      ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (category != null)
                      Text(
                        category.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    const SizedBox(height: 3),
                    Text(
                      product.displayName(languageCode),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                    ),
                    const SizedBox(height: 5),
                    if (product.farmName != null)
                      Row(
                        children: [
                          const Icon(Icons.agriculture_outlined, size: 14, color: AppColors.inkMuted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              [product.farmName, product.farmDistrict].whereType<String>().join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: formatInr(product.price),
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                TextSpan(
                                  text: ' / ${unitLabel(context, product.unit)}',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (product.rating != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, size: 16, color: AppColors.harvest),
                              const SizedBox(width: 2),
                              Text(
                                '${product.rating!.toStringAsFixed(1)} (${product.reviewCount})',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            product.inStock
                                ? '${context.tr('In stock')}: ${formatQty(product.stock)} ${unitLabel(context, product.unit)}'
                                : context.tr('Out of stock'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: product.inStock ? AppColors.inkMuted : AppColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (onAdd != null)
                          SizedBox(
                            height: 38,
                            child: FilledButton.icon(
                              onPressed: adding ? null : onAdd,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              icon: adding
                                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.add_shopping_cart_rounded, size: 17),
                              label: Text(context.tr('Add')),
                            ),
                          )
                        else if (manageLabel != null)
                          OutlinedButton(
                            onPressed: onTap,
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 12)),
                            child: Text(manageLabel!),
                          )
                        else if (onTap != null)
                          const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
                      ],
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
