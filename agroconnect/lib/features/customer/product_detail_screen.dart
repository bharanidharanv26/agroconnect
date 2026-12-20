import 'package:flutter_riverpod/flutter_riverpod.dart';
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

typedef _DetailData = ({
  Product product,
  List<Review> reviews,
  bool purchased,
  Review? myReview,
  double cartQty,
});

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  late Future<_DetailData> _future;
  double _qty = 1;
  bool _qtyInitialised = false;
  bool _saving = false;
  int _rating = 5;
  final _reviewTitle = TextEditingController();
  final _reviewComment = TextEditingController();
  bool _reviewInitialised = false;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _reviewTitle.dispose();
    _reviewComment.dispose();
    super.dispose();
  }

  Future<_DetailData> _load() async {
    final repo = _repo;
    final product = await repo.fetchProduct(widget.productId);
    if (product == null) throw Exception(context.tr('Product not found'));
    final profile = ref.read(currentProfileProvider).value ??
        await ref.read(currentProfileProvider.future);
    final reviews = await repo.fetchReviews(product.id);
    var purchased = false;
    Review? myReview;
    var cartQty = 0.0;
    if (profile != null && profile.isCustomer) {
      purchased = await repo.hasPurchasedProduct(product.id, profile.id);
      myReview = await repo.fetchMyReview(product.id, profile.id);
      final cart = await repo.fetchCart(profile.id);
      for (final line in cart) {
        if (line.product.id == product.id) cartQty = line.quantity;
      }
    }
    return (
      product: product,
      reviews: reviews,
      purchased: purchased,
      myReview: myReview,
      cartQty: cartQty,
    );
  }

  void _reload() {
    _qtyInitialised = false;
    _reviewInitialised = false;
    setState(() => _future = _load());
  }

  Future<void> _saveCart(Product product) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final upper = product.maxOrderQty < product.stock ? product.maxOrderQty : product.stock;
    final qty = _qty.clamp(0.0, upper).toDouble();
    setState(() => _saving = true);
    try {
      await _repo.setCartQuantity(userId, product.id, qty);
      ref.invalidate(cartCountProvider);
      ref.read(cartRevisionProvider.notifier).bump();
      if (mounted) {
        showAppSnack(context, qty <= 0 ? context.tr('Removed from cart') : context.tr('Cart updated'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submitReview() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    setState(() => _saving = true);
    try {
      await _repo.saveReview(
        productId: widget.productId,
        customerId: userId,
        rating: _rating,
        title: _reviewTitle.text,
        comment: _reviewComment.text,
      );
      if (mounted) {
        showAppSnack(context, context.tr('Review saved. Thank you!'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode == 'ta' ? 'ta' : 'en';
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Product details'))),
      body: FutureBuilder<_DetailData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const LoadingView();
          if (snapshot.hasError) return ErrorView(message: appErrorMessage(context, snapshot.error!), onRetry: _reload);
          final data = snapshot.data!;
          final p = data.product;
          final profile = ref.watch(currentProfileProvider).value;
          final isCustomer = profile?.isCustomer ?? false;
          final upper = p.maxOrderQty < p.stock ? p.maxOrderQty : p.stock;
          if (!_qtyInitialised) {
            _qtyInitialised = true;
            _qty = data.cartQty > 0 ? data.cartQty : p.minOrderQty;
            if (upper > 0 && _qty > upper) _qty = upper;
          }
          if (!_reviewInitialised && data.myReview != null) {
            _reviewInitialised = true;
            _rating = data.myReview!.rating;
            _reviewTitle.text = data.myReview!.title ?? '';
            _reviewComment.text = data.myReview!.comment ?? '';
          }
          final imageUrl = p.imagePath == null ? null : _repo.productImageUrl(p.imagePath!);
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.categoryName != null)
                Text(
                  (languageCode == 'ta' && p.categoryNameTa != null ? p.categoryNameTa! : p.categoryName!).toUpperCase(),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                p.displayName(languageCode),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.15),
              ),
              if (languageCode == 'ta' && p.nameTa != null) ...[
                const SizedBox(height: 4),
                Text(p.name, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${formatInr(p.price)} / ${unitLabel(context, p.unit)}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                  ),
                  if (p.rating != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, size: 19, color: AppColors.harvest),
                        const SizedBox(width: 2),
                        Text('${p.rating!.toStringAsFixed(1)} (${p.reviewCount} ${context.tr('reviews')})', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  StatusChip(
                    status: p.inStock ? 'active' : 'cancelled',
                    labelOverride: p.inStock
                        ? '${context.tr('In stock')}: ${formatQty(p.stock)} ${unitLabel(context, p.unit)}'
                        : context.tr('Out of stock'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (p.farmName != null)
                Row(
                  children: [
                    const Icon(Icons.agriculture_outlined, color: AppColors.primaryDark, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${context.tr('Grown by')} ${p.farmName}${p.farmDistrict != null ? ', ${p.farmDistrict}' : ''}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              Text(p.description, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5)),
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    InfoRow(label: context.tr('Minimum order'), value: '${formatQty(p.minOrderQty)} ${unitLabel(context, p.unit)}'),
                    InfoRow(label: context.tr('Maximum order'), value: '${formatQty(p.maxOrderQty)} ${unitLabel(context, p.unit)}'),
                    InfoRow(
                      label: context.tr('Delivery'),
                      value: p.deliveryAvailable ? context.tr('Available at checkout') : context.tr('Not available'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (isCustomer) ...[
                if (p.inStock) ...[
                  Row(
                    children: [
                      Text(context.tr('Quantity'), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      IconButton.filledTonal(
                        onPressed: _qty > p.minOrderQty ? () => setState(() => _qty = (_qty - (p.minOrderQty >= 1 ? 1 : p.minOrderQty)).clamp(p.minOrderQty, upper).toDouble()) : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text('${formatQty(_qty)} ${unitLabel(context, p.unit)}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      IconButton.filledTonal(
                        onPressed: _qty < upper ? () => setState(() => _qty = (_qty + (p.minOrderQty >= 1 ? 1 : p.minOrderQty)).clamp(p.minOrderQty, upper).toDouble()) : null,
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saving ? null : () => _saveCart(p),
                          icon: _saving
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.shopping_cart_outlined),
                          label: Text(data.cartQty > 0 ? context.tr('Update cart') : context.tr('Add to cart')),
                        ),
                      ),
                      if (data.cartQty > 0) ...[
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _saving ? null : () {
                            setState(() => _qty = 0);
                            _saveCart(p);
                          },
                          child: Text(context.tr('Remove')),
                        ),
                      ],
                    ],
                  ),
                ] else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      context.tr('This product is out of stock right now. Please check again later.'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ],
          );

          final image = ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: imageUrl == null
                  ? Container(color: AppColors.primarySoft, child: const Icon(Icons.eco_rounded, size: 80, color: AppColors.primary))
                  : Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(color: AppColors.primarySoft, child: const Icon(Icons.eco_rounded, size: 80, color: AppColors.primary)),
                    ),
            ),
          );

          final reviewsSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 30),
              SectionHeader(
                title: context.tr('Customer reviews'),
                subtitle: data.reviews.isEmpty
                    ? context.tr('No reviews yet. Be the first after your delivery.')
                    : '${data.reviews.length} ${context.tr('reviews')}',
              ),
              const SizedBox(height: 14),
              if (data.purchased && isCustomer)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        data.myReview == null ? context.tr('Write a review') : context.tr('Edit your review'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (var star = 1; star <= 5; star++)
                            IconButton(
                              onPressed: () => setState(() => _rating = star),
                              icon: Icon(
                                star <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                color: AppColors.harvest,
                                size: 30,
                              ),
                              tooltip: '$star',
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _reviewTitle,
                        maxLength: 120,
                        decoration: InputDecoration(labelText: context.tr('Review title (optional)')),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _reviewComment,
                        maxLines: 3,
                        maxLength: 1000,
                        decoration: InputDecoration(labelText: context.tr('Your experience')),
                      ),
                      const SizedBox(height: 6),
                      FilledButton(
                        onPressed: _saving ? null : _submitReview,
                        child: Text(context.tr('Save review')),
                      ),
                    ],
                  ),
                )
              else if (isCustomer)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Text(
                    context.tr('You can write a review after a delivered order includes this product.'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.info),
                  ),
                ),
              const SizedBox(height: 14),
              if (data.reviews.isEmpty)
                Text(context.tr('No customer reviews yet.'), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted))
              else
                for (final review in data.reviews)
                  if (review.customerId != profile?.id || data.myReview == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                for (var star = 1; star <= 5; star++)
                                  Icon(
                                    star <= review.rating ? Icons.star_rounded : Icons.star_border_rounded,
                                    size: 18,
                                    color: AppColors.harvest,
                                  ),
                                const Spacer(),
                                Text(formatDate(review.createdAt), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                              ],
                            ),
                            if (review.title != null) ...[
                              const SizedBox(height: 6),
                              Text(review.title!, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                            if (review.comment != null) ...[
                              const SizedBox(height: 4),
                              Text(review.comment!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4)),
                            ],
                            const SizedBox(height: 6),
                            Text(context.tr('Verified buyer'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
            ],
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 800;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 9, child: image),
                              const SizedBox(width: 28),
                              Expanded(flex: 11, child: details),
                            ],
                          )
                        else ...[
                          image,
                          const SizedBox(height: 20),
                          details,
                        ],
                        reviewsSection,
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
