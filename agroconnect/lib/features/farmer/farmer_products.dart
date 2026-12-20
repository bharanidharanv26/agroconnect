import 'dart:typed_data';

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
import '../customer/marketplace_screen.dart';

class FarmerProductsScreen extends ConsumerStatefulWidget {
  const FarmerProductsScreen({super.key});

  @override
  ConsumerState<FarmerProductsScreen> createState() => _FarmerProductsScreenState();
}

class _FarmerProductsScreenState extends ConsumerState<FarmerProductsScreen> {
  Future<List<Product>>? _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<Product>> _load() async {
    final farmer = await ref.read(currentFarmerProvider.future);
    if (farmer == null) return const [];
    return _repo.fetchFarmerProducts(farmer.id);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _toggle(Product product, bool active) async {
    try {
      await _repo.updateProduct(product.id, {'is_active': active});
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageCode =
        Localizations.localeOf(context).languageCode == 'ta' ? 'ta' : 'en';
    return FutureBuilder<List<Product>>(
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
        final products = snapshot.data ?? const [];
        return PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: context.tr('My products'),
                subtitle: context.tr(
                  'Add fresh stock, change prices, and switch products on or off.',
                ),
                action: FilledButton.icon(
                  onPressed: () async {
                    await context.push('/farmer/products/new');
                    if (mounted) _reload();
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.tr('Add')),
                ),
              ),
              const SizedBox(height: 16),
              if (products.isEmpty)
                EmptyView(
                  icon: Icons.inventory_2_outlined,
                  title: context.tr('No products yet'),
                  message: context.tr(
                    'Add your first product. It goes live after admin approval.',
                  ),
                  action: FilledButton.icon(
                    onPressed: () async {
                      await context.push('/farmer/products/new');
                      if (mounted) _reload();
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.tr('Add product')),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxExtent = constraints.maxWidth < 640 ? 520.0 : 320.0;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: maxExtent,
                        mainAxisExtent: 430,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                      ),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final p = products[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ProductCard(
                                product: p,
                                languageCode: languageCode,
                                imageUrl: p.imagePath == null
                                    ? null
                                    : _repo.productImageUrl(p.imagePath!),
                                manageLabel: context.tr('Edit'),
                                onTap: () async {
                                  await context.push('/farmer/products/${p.id}');
                                  if (mounted) _reload();
                                },
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.isActive
                                        ? context.tr('Visible to customers')
                                        : context.tr('Hidden from customers'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.inkMuted),
                                  ),
                                ),
                                Switch(
                                  value: p.isActive,
                                  onChanged: (value) => _toggle(p, value),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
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

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  bool get isEdit => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  static const _units = ['kg', 'g500', 'gram', 'piece', 'dozen', 'bundle', 'bag', 'litre'];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameTa = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _minQty = TextEditingController(text: '1');
  final _maxQty = TextEditingController(text: '100');
  final _stock = TextEditingController(text: '0');
  final _lowStock = TextEditingController(text: '5');

  String? _categoryId;
  String _unit = 'kg';
  bool _isAvailable = true;
  bool _deliveryAvailable = true;
  bool _busy = false;
  bool _loading = true;
  String? _loadError;
  String? _imagePath;
  Uint8List? _pickedBytes;
  String? _pickedName;
  List<Category> _categories = const [];
  String? _farmerId;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _nameTa,
      _description,
      _price,
      _minQty,
      _maxQty,
      _stock,
      _lowStock,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final farmer = await ref.read(currentFarmerProvider.future);
      final categories = await _repo.fetchCategories();
      Product? product;
      if (farmer != null && widget.productId != null) {
        product = await _repo.fetchProduct(widget.productId!);
      }
      if (!mounted) return;
      setState(() {
        _farmerId = farmer?.id;
        _categories = categories;
        if (categories.isNotEmpty) {
          _categoryId ??= categories.first.id;
        }
        if (product != null) {
          _name.text = product.name;
          _nameTa.text = product.nameTa ?? '';
          _description.text = product.description;
          _price.text = product.price.toString();
          _minQty.text = formatQty(product.minOrderQty);
          _maxQty.text = formatQty(product.maxOrderQty);
          _stock.text = formatQty(product.stock);
          _unit = _units.contains(product.unit) ? product.unit : 'kg';
          _isAvailable = product.isAvailable;
          _deliveryAvailable = product.deliveryAvailable;
          _imagePath = product.imagePath;
          _categoryId = categories.any((c) => c.id == product!.categoryId)
              ? product.categoryId
              : _categoryId;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = appErrorMessage(context, error);
      });
    }
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() {
      _pickedBytes = null;
      _pickedName = picked.name;
    });
    final bytes = await picked.readAsBytes();
    if (mounted) setState(() => _pickedBytes = bytes);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_categoryId == null) {
      showAppSnack(context, context.tr('Choose a category.'), error: true);
      return;
    }
    final farmerId = _farmerId;
    if (farmerId == null) {
      showAppSnack(context, context.tr('Register your farm first.'), error: true);
      return;
    }
    final price = double.tryParse(_price.text.trim());
    final minQty = double.tryParse(_minQty.text.trim());
    final maxQty = double.tryParse(_maxQty.text.trim());
    final stock = double.tryParse(_stock.text.trim());
    final lowStock = double.tryParse(_lowStock.text.trim());
    if (price == null || minQty == null || maxQty == null || stock == null) {
      showAppSnack(context, context.tr('Enter valid numbers.'), error: true);
      return;
    }
    if (maxQty < minQty) {
      showAppSnack(
        context,
        context.tr('Maximum quantity must be at least the minimum.'),
        error: true,
      );
      return;
    }

    setState(() => _busy = true);
    try {
      final fields = <String, dynamic>{
        'farmer_id': farmerId,
        'category_id': _categoryId,
        'name': _name.text.trim(),
        'name_ta': _nameTa.text.trim().isEmpty ? null : _nameTa.text.trim(),
        'description': _description.text.trim(),
        'price': price,
        'unit': _unit,
        'min_order_quantity': minQty,
        'max_order_quantity': maxQty,
        'is_available': _isAvailable,
        'delivery_available': _deliveryAvailable,
      };
      String productId;
      if (widget.isEdit) {
        productId = widget.productId!;
        await _repo.updateProduct(productId, fields);
        await _repo.updateInventory(
          productId,
          stock: stock,
          lowStockThreshold: lowStock ?? 5,
        );
      } else {
        final created = await _repo.createProduct(
          {...fields, 'is_active': true},
          stock: stock,
          lowStockThreshold: lowStock ?? 5,
        );
        productId = created.id;
      }
      if (_pickedBytes != null) {
        await _repo.uploadProductImage(
          farmerId: farmerId,
          productId: productId,
          bytes: _pickedBytes!,
          fileName: _pickedName ?? 'photo.jpg',
        );
      }
      if (!mounted) return;
      showAppSnack(
        context,
        widget.isEdit ? context.tr('Product updated.') : context.tr('Product added.'),
      );
      context.pop();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEdit ? context.tr('Edit product') : context.tr('Add product')),
      ),
      body: _loading
          ? const LoadingView()
          : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: () {
                  setState(() {
                    _loading = true;
                    _loadError = null;
                  });
                  _load();
                })
              : PagePadding(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: AppCard(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _name,
                              decoration: InputDecoration(labelText: context.tr('Product name')),
                              validator: (v) => validateRequired(v, field: context.tr('Product name')),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _nameTa,
                              decoration: InputDecoration(
                                labelText: context.tr('Name in Tamil (optional)'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _categoryId,
                              decoration: InputDecoration(labelText: context.tr('Category')),
                              items: [
                                for (final c in _categories)
                                  DropdownMenuItem(value: c.id, child: Text(c.name)),
                              ],
                              onChanged: (v) => setState(() => _categoryId = v),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _description,
                              maxLines: 3,
                              maxLength: 1000,
                              decoration: InputDecoration(
                                labelText: context.tr('Description'),
                                alignLabelWithHint: true,
                              ),
                              validator: (v) => validateRequired(v, field: context.tr('Description')),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _price,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Price'),
                                      prefixText: '₹ ',
                                    ),
                                    validator: (v) {
                                      final n = double.tryParse(v?.trim() ?? '');
                                      if (n == null || n <= 0) {
                                        return context.tr('Enter a price above zero');
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _unit,
                                    decoration: InputDecoration(labelText: context.tr('Unit')),
                                    items: [
                                      for (final u in _units)
                                        DropdownMenuItem(value: u, child: Text(unitLabel(context, u))),
                                    ],
                                    onChanged: (v) => setState(() => _unit = v ?? 'kg'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _minQty,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Minimum order quantity'),
                                    ),
                                    validator: (v) {
                                      final n = double.tryParse(v?.trim() ?? '');
                                      return (n == null || n <= 0)
                                          ? context.tr('Enter a number above zero')
                                          : null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _maxQty,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Maximum order quantity'),
                                    ),
                                    validator: (v) {
                                      final n = double.tryParse(v?.trim() ?? '');
                                      return (n == null || n <= 0)
                                          ? context.tr('Enter a number above zero')
                                          : null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _stock,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Stock available'),
                                    ),
                                    validator: (v) {
                                      final n = double.tryParse(v?.trim() ?? '');
                                      return (n == null || n < 0)
                                          ? context.tr('Enter zero or a larger number')
                                          : null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lowStock,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Low stock alert at'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _isAvailable,
                              onChanged: (v) => setState(() => _isAvailable = v),
                              title: Text(context.tr('Available for sale')),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _deliveryAvailable,
                              onChanged: (v) => setState(() => _deliveryAvailable = v),
                              title: Text(context.tr('Delivery available')),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                  child: SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: _pickedBytes != null
                                        ? Image.memory(_pickedBytes!, fit: BoxFit.cover)
                                        : _imagePath != null
                                            ? Image.network(
                                                _repo.productImageUrl(_imagePath!),
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) => Container(
                                                  color: AppColors.primarySoft,
                                                  child: const Icon(Icons.eco_rounded),
                                                ),
                                              )
                                            : Container(
                                                color: AppColors.primarySoft,
                                                child: const Icon(Icons.eco_rounded),
                                              ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _pickImage,
                                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                                    label: Text(context.tr('Choose photo')),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _busy ? null : _save,
                              child: _busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      widget.isEdit
                                          ? context.tr('Save changes')
                                          : context.tr('Add product'),
                                    ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: _busy ? null : () => context.pop(),
                              child: Text(context.tr('Cancel')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }
}
