import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

const _productColumns =
    'id, farmer_id, category_id, name, name_ta, description, price, unit, '
    'min_order_quantity, max_order_quantity, harvest_date, is_available, '
    'delivery_available, is_active, created_at, '
    'categories(name, name_ta), '
    'product_images(storage_path, is_primary, sort_order), '
    'product_inventory(quantity_available)';

const _farmerOrderColumns =
    'id, order_id, order_number, farmer_id, status, delivery_method, subtotal, '
    'delivery_charges, discount_total, tax_total, total, commission_rate, '
    'commission_amount, farmer_earnings, delivery_address, customer_name, '
    'customer_phone, cod_collected, cancellation_reason, created_at, '
    'order_items(*), deliveries(*)';

String _contentType(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  return 'image/jpeg';
}

/// All Supabase reads and writes used by the app. RLS and trusted RPCs remain
/// the source of truth for permissions, totals, and stock.
class AppRepository {
  AppRepository(this.client);

  final SupabaseClient client;

  String get userId => client.auth.currentUser?.id ?? '';

  // ---------------------------------------------------------------------------
  // Auth and profile
  // ---------------------------------------------------------------------------
  Future<AuthResponse> signIn(String email, String password) {
    return client.auth.signInWithPassword(email: email.trim(), password: password);
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) {
    return client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        'full_name': fullName.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
    );
  }

  Future<void> signOut() => client.auth.signOut();

  Future<void> sendPasswordReset(String email) {
    final origin = Uri.base;
    final redirect = origin.replace(path: '/reset-password', query: '', fragment: '').toString();
    return client.auth.resetPasswordForEmail(email.trim(), redirectTo: redirect);
  }

  Future<void> updatePassword(String password) {
    return client.auth.updateUser(UserAttributes(password: password));
  }

  Future<Profile> fetchProfile(String id) async {
    final row = await client.from('profiles').select().eq('id', id).single();
    return Profile.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> updateProfile(String id, Map<String, dynamic> fields) async {
    await client.from('profiles').update(fields).eq('id', id);
  }

  Future<String> uploadAvatar(String id, Uint8List bytes, String fileName) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'jpg';
    final path = '$id/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await client.storage.from('avatars').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: _contentType(fileName), upsert: true),
    );
    return client.storage.from('avatars').getPublicUrl(path);
  }

  // ---------------------------------------------------------------------------
  // Farmer profile and coverage
  // ---------------------------------------------------------------------------
  Future<FarmerProfile?> fetchFarmerByUser(String userId) async {
    final row = await client
        .from('farmer_profiles')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return row == null ? null : FarmerProfile.fromMap(Map<String, dynamic>.from(row));
  }

  Future<FarmerProfile> registerFarmer({
    required String farmName,
    required String district,
    String? taluk,
    String? village,
    String? city,
    String? pincode,
    String? description,
  }) async {
    final row = await client.rpc('register_farmer', params: {
      'p_farm_name': farmName.trim(),
      'p_district': district.trim(),
      'p_state': 'Tamil Nadu',
      'p_taluk': _blank(taluk),
      'p_village': _blank(village),
      'p_city': _blank(city),
      'p_pincode': _blank(pincode),
      'p_description': _blank(description),
    });
    return FarmerProfile.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<void> updateFarmerProfile(String id, Map<String, dynamic> fields) async {
    await client.from('farmer_profiles').update(fields).eq('id', id);
  }

  Future<FarmerProfile> resubmitFarmerVerification() async {
    final row = await client.rpc('resubmit_farmer_verification');
    return FarmerProfile.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<void> uploadVerificationDocument(String farmerId, Uint8List bytes, String fileName) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'jpg';
    final path = '$farmerId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await client.storage.from('farmer-verification').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: _contentType(fileName), upsert: false),
    );
  }

  Future<List<String>> listVerificationDocuments(String farmerId) async {
    final files = await client.storage.from('farmer-verification').list(path: farmerId);
    return files
        .where((f) => f.name != '.emptyFolderPlaceholder')
        .map((f) => '$farmerId/${f.name}')
        .toList();
  }

  Future<String> signedUrl(String bucket, String path) {
    return client.storage.from(bucket).createSignedUrl(path, 3600);
  }

  Future<List<ServiceablePincode>> fetchServiceablePincodes() async {
    final rows = await client
        .from('serviceable_pincodes')
        .select()
        .eq('is_serviceable', true)
        .order('pincode');
    return rows.map((r) => ServiceablePincode.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<List<String>> fetchFarmerCoverage(String farmerId) async {
    final rows = await client
        .from('farmer_serviceable_pincodes')
        .select('pincode')
        .eq('farmer_id', farmerId)
        .eq('is_serviceable', true);
    return rows.map((r) => r['pincode'].toString()).toList();
  }

  Future<void> setFarmerCoverage(String farmerId, String pincode, bool enabled) async {
    if (enabled) {
      await client.from('farmer_serviceable_pincodes').upsert(
        {'farmer_id': farmerId, 'pincode': pincode, 'is_serviceable': true},
        onConflict: 'farmer_id,pincode',
      );
    } else {
      await client
          .from('farmer_serviceable_pincodes')
          .delete()
          .eq('farmer_id', farmerId)
          .eq('pincode', pincode);
    }
  }

  // ---------------------------------------------------------------------------
  // Catalog
  // ---------------------------------------------------------------------------
  Future<List<Category>> fetchCategories({bool includeInactive = false}) async {
    var query = client.from('categories').select();
    if (!includeInactive) query = query.eq('is_active', true);
    final rows = await query.order('sort_order');
    return rows.map((r) => Category.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<List<Product>> fetchProducts({String? categoryId, String? search}) async {
    var query = client
        .from('products')
        .select(_productColumns)
        .eq('is_active', true)
        .eq('is_available', true);
    if (categoryId != null) query = query.eq('category_id', categoryId);
    final term = search?.trim() ?? '';
    if (term.isNotEmpty) {
      final safe = term.replaceAll(RegExp(r'[%,()]'), ' ').trim();
      if (safe.isNotEmpty) {
        query = query.or('name.ilike.%$safe%,name_ta.ilike.%$safe%,description.ilike.%$safe%');
      }
    }
    final rows = await query.order('created_at', ascending: false);
    return _enrichProducts(rows.map((r) => Map<String, dynamic>.from(r)).toList());
  }

  Future<List<Product>> fetchFarmerProducts(String farmerId) async {
    final rows = await client
        .from('products')
        .select(_productColumns)
        .eq('farmer_id', farmerId)
        .order('created_at', ascending: false);
    return rows.map((r) => Product.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<Product?> fetchProduct(String id) async {
    final row = await client
        .from('products')
        .select(_productColumns)
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    final list = await _enrichProducts([Map<String, dynamic>.from(row)]);
    return list.first;
  }

  Future<List<Product>> _enrichProducts(List<JsonMap> rows) async {
    if (rows.isEmpty) return const [];
    final farmerIds = rows.map((r) => r['farmer_id'].toString()).toSet().toList();
    final productIds = rows.map((r) => r['id'].toString()).toSet().toList();
    final List<dynamic> farmers = await client
        .from('public_farmers')
        .select('id, farm_name, district')
        .inFilter('id', farmerIds);
    final List<dynamic> ratings = await client
        .from('product_ratings')
        .select('product_id, average_rating, review_count')
        .inFilter('product_id', productIds);
    final farmerMap = {
      for (final f in farmers) f['id'].toString(): Map<String, dynamic>.from(f as Map),
    };
    final ratingMap = {
      for (final r in ratings) r['product_id'].toString(): Map<String, dynamic>.from(r as Map),
    };
    return rows.map((r) {
      final farmer = farmerMap[r['farmer_id'].toString()];
      final rating = ratingMap[r['id'].toString()];
      final merged = <String, dynamic>{
        ...r,
        'farm_name': farmer?['farm_name'],
        'farm_district': farmer?['district'],
        'average_rating': rating?['average_rating'],
        'review_count': rating?['review_count'] ?? 0,
      };
      return Product.fromMap(merged);
    }).toList();
  }

  Future<Product> createProduct(Map<String, dynamic> fields, {double? stock, double? lowStockThreshold}) async {
    final row = await client.from('products').insert(fields).select().single();
    final id = row['id'].toString();
    if (stock != null || lowStockThreshold != null) {
      await updateInventory(
        id,
        stock: stock ?? 0,
        lowStockThreshold: lowStockThreshold ?? 5,
      );
    }
    return Product.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> updateProduct(String id, Map<String, dynamic> fields) async {
    await client.from('products').update(fields).eq('id', id);
  }

  Future<void> updateInventory(String productId, {required double stock, required double lowStockThreshold}) async {
    await client.from('product_inventory').update({
      'quantity_available': stock,
      'low_stock_threshold': lowStockThreshold,
    }).eq('product_id', productId);
  }

  Future<void> uploadProductImage({
    required String farmerId,
    required String productId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'jpg';
    final path = '$farmerId/$productId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await client.storage.from('product-images').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: _contentType(fileName), upsert: false),
    );
    await client
        .from('product_images')
        .update({'is_primary': false})
        .eq('product_id', productId)
        .eq('is_primary', true);
    await client.from('product_images').insert({
      'product_id': productId,
      'storage_path': path,
      'is_primary': true,
      'sort_order': 0,
    });
  }

  String productImageUrl(String path) =>
      client.storage.from('product-images').getPublicUrl(path);

  Future<List<Review>> fetchReviews(String productId) async {
    final rows = await client
        .from('reviews')
        .select()
        .eq('product_id', productId)
        .eq('is_visible', true)
        .order('created_at', ascending: false);
    return rows.map((r) => Review.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<Review?> fetchMyReview(String productId, String customerId) async {
    final row = await client
        .from('reviews')
        .select()
        .eq('product_id', productId)
        .eq('customer_id', customerId)
        .maybeSingle();
    return row == null ? null : Review.fromMap(Map<String, dynamic>.from(row));
  }

  Future<bool> hasPurchasedProduct(String productId, String customerId) async {
    final rows = await client
        .from('order_items')
        .select('id, farmer_orders(status)')
        .eq('product_id', productId);
    for (final row in rows) {
      final fo = row['farmer_orders'];
      if (fo is Map && (fo['status'] == 'delivered' || fo['status'] == 'completed')) {
        return true;
      }
      if (fo is List) {
        for (final item in fo) {
          if (item is Map && (item['status'] == 'delivered' || item['status'] == 'completed')) {
            return true;
          }
        }
      }
    }
    return false;
  }

  Future<void> saveReview({
    required String productId,
    required String customerId,
    required int rating,
    String? title,
    String? comment,
  }) async {
    await client.from('reviews').upsert({
      'product_id': productId,
      'customer_id': customerId,
      'rating': rating,
      'title': _blank(title),
      'comment': _blank(comment),
    }, onConflict: 'customer_id,product_id');
  }

  // ---------------------------------------------------------------------------
  // Cart and addresses
  // ---------------------------------------------------------------------------
  Future<List<CartLine>> fetchCart(String customerId) async {
    final rows = await client
        .from('cart_items')
        .select('id, quantity, products($_productColumns)')
        .eq('customer_id', customerId)
        .order('created_at');
    final lines = <CartLine>[];
    final rawProducts = <JsonMap>[];
    final quantities = <double>[];
    final ids = <String>[];
    for (final row in rows) {
      final product = row['products'];
      if (product is! Map) continue;
      rawProducts.add(Map<String, dynamic>.from(product));
      quantities.add((row['quantity'] as num).toDouble());
      ids.add(row['id'].toString());
    }
    final enriched = await _enrichProducts(rawProducts);
    for (var i = 0; i < enriched.length; i++) {
      lines.add(CartLine(id: ids[i], quantity: quantities[i], product: enriched[i]));
    }
    return lines;
  }

  Future<void> setCartQuantity(String customerId, String productId, double quantity) async {
    if (quantity <= 0) {
      await client
          .from('cart_items')
          .delete()
          .eq('customer_id', customerId)
          .eq('product_id', productId);
      return;
    }
    final existing = await client
        .from('cart_items')
        .select('id')
        .eq('customer_id', customerId)
        .eq('product_id', productId)
        .maybeSingle();
    if (existing == null) {
      await client.from('cart_items').insert({
        'customer_id': customerId,
        'product_id': productId,
        'quantity': quantity,
      });
    } else {
      await client
          .from('cart_items')
          .update({'quantity': quantity})
          .eq('id', existing['id']);
    }
  }

  Future<double> addToCart(String customerId, Product product, {double delta = 1}) async {
    final existing = await client
        .from('cart_items')
        .select('quantity')
        .eq('customer_id', customerId)
        .eq('product_id', product.id)
        .maybeSingle();
    final current = existing == null ? 0.0 : (existing['quantity'] as num).toDouble();
    final upper = product.maxOrderQty < product.stock ? product.maxOrderQty : product.stock;
    var next = (current == 0 ? product.minOrderQty : current + delta);
    if (next > upper) next = upper;
    await setCartQuantity(customerId, product.id, next);
    return next;
  }

  Future<Map<String, String>> fetchFarmNames(List<String> farmerIds) async {
    if (farmerIds.isEmpty) return const {};
    final rows = await client
        .from('public_farmers')
        .select('id, farm_name')
        .inFilter('id', farmerIds.toSet().toList());
    return {
      for (final r in rows) r['id'].toString(): r['farm_name']?.toString() ?? '',
    };
  }

  Future<List<Address>> fetchAddresses(String customerId) async {
    final rows = await client
        .from('customer_addresses')
        .select()
        .eq('customer_id', customerId)
        .order('is_default', ascending: false)
        .order('created_at', ascending: false);
    return rows.map((r) => Address.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<void> saveAddress(String customerId, Map<String, dynamic> fields, {String? id}) async {
    if (id == null) {
      await client.from('customer_addresses').insert({'customer_id': customerId, ...fields});
    } else {
      await client.from('customer_addresses').update(fields).eq('id', id);
    }
  }

  Future<void> deleteAddress(String id) async {
    await client.from('customer_addresses').delete().eq('id', id);
  }

  Future<void> setDefaultAddress(String id) async {
    await client.from('customer_addresses').update({'is_default': true}).eq('id', id);
  }

  Future<JsonMap> placeOrder({
    required String addressId,
    required String paymentMethod,
    String? notes,
  }) async {
    final result = await client.rpc('place_order', params: {
      'p_address_id': addressId,
      'p_payment_method': paymentMethod,
      'p_notes': _blank(notes),
    });
    return Map<String, dynamic>.from(result as Map);
  }

  // ---------------------------------------------------------------------------
  // Orders
  // ---------------------------------------------------------------------------
  Future<List<Order>> fetchMyOrders(String customerId) async {
    final rows = await client
        .from('orders')
        .select(
          '*, farmer_orders($_farmerOrderColumns), '
          'profiles!orders_customer_id_fkey(full_name, phone, email)',
        )
        .eq('customer_id', customerId)
        .order('placed_at', ascending: false);
    return rows.map((r) => Order.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<Order?> fetchOrder(String orderId) async {
    final row = await client
        .from('orders')
        .select(
          '*, farmer_orders($_farmerOrderColumns), '
          'profiles!orders_customer_id_fkey(full_name, phone, email)',
        )
        .eq('id', orderId)
        .maybeSingle();
    return row == null ? null : Order.fromMap(Map<String, dynamic>.from(row));
  }

  Future<List<FarmerOrder>> fetchFarmerOrders(String farmerId) async {
    final rows = await client
        .from('farmer_orders')
        .select(
          '$_farmerOrderColumns, '
          'orders(status, payment_method, payment_status, customer_id)',
        )
        .eq('farmer_id', farmerId)
        .order('created_at', ascending: false);
    return rows.map((row) {
      final m = Map<String, dynamic>.from(row);
      final parent = m['orders'];
      if (parent is Map) {
        m['order_status'] = parent['status'];
        m['payment_method'] = parent['payment_method'];
        m['payment_status'] = parent['payment_status'];
        m['customer_id'] = parent['customer_id'];
      }
      return FarmerOrder.fromMap(m);
    }).toList();
  }

  Future<FarmerOrder> updateFarmerOrderStatus(String farmerOrderId, String status, {String? reason}) async {
    final row = await client.rpc('update_farmer_order_status', params: {
      'p_farmer_order_id': farmerOrderId,
      'p_new_status': status,
      'p_reason': _blank(reason),
    });
    return FarmerOrder.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<void> confirmOrderReceived(String orderId) async {
    await client.rpc('confirm_order_received', params: {'p_order_id': orderId});
  }

  Future<void> cancelOrder(String orderId, String reason) async {
    await client.rpc('cancel_order', params: {
      'p_order_id': orderId,
      'p_reason': reason,
    });
  }

  // ---------------------------------------------------------------------------
  // Delivery partners and admin
  // ---------------------------------------------------------------------------
  Future<List<DeliveryInfo>> fetchPartnerDeliveries(String partnerId) async {
    final rows = await client
        .from('deliveries')
        .select(
          '*, delivery_partners(full_name, phone), '
          'farmer_orders(id, order_id, order_number, status, customer_name, customer_phone, '
          'delivery_method, delivery_address, farmer_earnings, order_items(*))',
        )
        .eq('delivery_partner_id', partnerId)
        .order('created_at', ascending: false);
    return rows.map((r) => DeliveryInfo.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<List<FarmerOrder>> fetchPartnerFarmerOrders(String partnerId) async {
    final rows = await client
        .from('deliveries')
        .select('farmer_orders($_farmerOrderColumns, orders(status, payment_method, payment_status))')
        .eq('delivery_partner_id', partnerId);
    final result = <FarmerOrder>[];
    for (final row in rows) {
      final foList = row['farmer_orders'];
      final data = foList is List ? foList : [foList];
      for (final fo in data) {
        if (fo is! Map) continue;
        final m = Map<String, dynamic>.from(fo);
        final parent = m['orders'];
        if (parent is Map) {
          m['order_status'] = parent['status'];
          m['payment_method'] = parent['payment_method'];
          m['payment_status'] = parent['payment_status'];
        }
        result.add(FarmerOrder.fromMap(m));
      }
    }
    return result;
  }

  Future<FarmerOrder?> fetchPartnerOrderDetail(String farmerOrderId) async {
    final row = await client
        .from('farmer_orders')
        .select('$_farmerOrderColumns, orders(status, payment_method, payment_status)')
        .eq('id', farmerOrderId)
        .maybeSingle();
    if (row == null) return null;
    final m = Map<String, dynamic>.from(row);
    final parent = m['orders'];
    if (parent is Map) {
      m['order_status'] = parent['status'];
      m['payment_method'] = parent['payment_method'];
      m['payment_status'] = parent['payment_status'];
    }
    return FarmerOrder.fromMap(m);
  }

  Future<DeliveryPartner?> fetchMyPartner(String userId) async {
    final row = await client
        .from('delivery_partners')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return row == null ? null : DeliveryPartner.fromMap(Map<String, dynamic>.from(row));
  }

  Future<DeliveryInfo> updateDeliveryStatus(String deliveryId, String status, {String? reason}) async {
    final row = await client.rpc('update_delivery_status', params: {
      'p_delivery_id': deliveryId,
      'p_new_status': status,
      'p_reason': _blank(reason),
    });
    return DeliveryInfo.fromMap(Map<String, dynamic>.from(row as Map));
  }

  // ---- Admin ----------------------------------------------------------------
  Future<List<FarmerProfile>> fetchFarmersForAdmin() async {
    final rows = await client
        .from('farmer_profiles')
        .select('*, profile:profiles!farmer_profiles_user_id_fkey(full_name, email, phone)')
        .order('created_at', ascending: false);
    return rows.map((r) => FarmerProfile.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<void> reviewFarmerVerification(String farmerId, String status, {String? note}) async {
    await client.rpc('review_farmer_verification', params: {
      'p_farmer_id': farmerId,
      'p_status': status,
      'p_note': _blank(note),
    });
  }

  Future<List<Order>> fetchAllOrders() async {
    final rows = await client
        .from('orders')
        .select(
          '*, farmer_orders($_farmerOrderColumns), '
          'profiles!orders_customer_id_fkey(full_name, phone, email)',
        )
        .order('placed_at', ascending: false);
    return rows.map((r) => Order.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<List<DeliveryInfo>> fetchAllDeliveries() async {
    final rows = await client
        .from('deliveries')
        .select(
          '*, delivery_partners(full_name, phone), '
          'farmer_orders(id, order_id, order_number, status, customer_name, customer_phone, '
          'delivery_method, delivery_address, farmer_earnings, order_items(*))',
        )
        .order('created_at', ascending: false);
    return rows.map((r) => DeliveryInfo.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<DeliveryInfo> assignDelivery(String deliveryId, String partnerId) async {
    final row = await client.rpc('assign_delivery', params: {
      'p_delivery_id': deliveryId,
      'p_partner_id': partnerId,
    });
    return DeliveryInfo.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<List<DeliveryPartner>> fetchDeliveryPartners() async {
    final rows = await client
        .from('delivery_partners')
        .select('*, profile:profiles!delivery_partners_user_id_fkey(email, full_name, phone)')
        .order('created_at', ascending: false);
    return rows.map((r) => DeliveryPartner.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<DeliveryPartner> addDeliveryPartner({
    required String email,
    required String fullName,
    required String phone,
    String? vehicleType,
    String? vehicleNumber,
    String? serviceDistrict,
  }) async {
    final profile = await client
        .from('profiles')
        .select()
        .eq('email', email.trim().toLowerCase())
        .maybeSingle();
    if (profile == null) {
      throw Exception('No account found for this email. Create the user in Supabase Authentication first.');
    }
    final id = profile['id'].toString();
    if (profile['role'] != 'delivery_partner') {
      await client.from('profiles').update({'role': 'delivery_partner'}).eq('id', id);
    }
    final row = await client
        .from('delivery_partners')
        .insert({
          'user_id': id,
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          'vehicle_type': _blank(vehicleType),
          'vehicle_number': _blank(vehicleNumber),
          'service_district': _blank(serviceDistrict),
        })
        .select()
        .single();
    return DeliveryPartner.fromMap(Map<String, dynamic>.from(row));
  }

  Future<List<ServiceablePincode>> fetchAllPincodes() async {
    final rows = await client.from('serviceable_pincodes').select().order('pincode');
    return rows.map((r) => ServiceablePincode.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<void> savePincode(Map<String, dynamic> fields, {String? originalPincode}) async {
    if (originalPincode == null) {
      await client.from('serviceable_pincodes').insert(fields);
    } else {
      await client
          .from('serviceable_pincodes')
          .update(fields)
          .eq('pincode', originalPincode);
    }
  }

  Future<void> deletePincode(String pincode) async {
    await client.from('serviceable_pincodes').delete().eq('pincode', pincode);
  }

  Future<List<CommissionSetting>> fetchCommissionSettings() async {
    final rows = await client
        .from('commission_settings')
        .select('*, categories(name)')
        .order('effective_from', ascending: false);
    return rows.map((r) => CommissionSetting.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  Future<void> setCommissionRate({String? categoryId, required double rate}) async {
    final rows = await client
        .from('commission_settings')
        .select('id, category_id')
        .eq('is_active', true);
    Map<String, dynamic>? existing;
    for (final row in rows) {
      if ((row['category_id']?.toString()) == categoryId) {
        existing = Map<String, dynamic>.from(row);
        break;
      }
    }
    if (existing != null) {
      await client
          .from('commission_settings')
          .update({'rate_percent': rate, 'effective_from': DateTime.now().toUtc().toIso8601String()})
          .eq('id', existing['id']);
    } else {
      await client.from('commission_settings').insert({
        'category_id': categoryId,
        'rate_percent': rate,
        'is_active': true,
      });
    }
  }

  Future<void> saveCategory(Map<String, dynamic> fields, {String? id}) async {
    if (id == null) {
      await client.from('categories').insert(fields);
    } else {
      await client.from('categories').update(fields).eq('id', id);
    }
  }

  Future<List<JsonMap>> fetchSupportTickets({String? userId, bool admin = false}) async {
    var query = client.from('support_tickets').select(
      admin ? '*, profiles!support_tickets_user_id_fkey(full_name, email)' : '*',
    );
    if (userId != null) query = query.eq('user_id', userId);
    final rows = await query.order('created_at', ascending: false);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  Future<void> createSupportTicket({
    required String userId,
    required String subject,
    required String description,
    String category = 'general',
    String priority = 'medium',
    String? orderId,
  }) async {
    await client.from('support_tickets').insert({
      'user_id': userId,
      'order_id': _blank(orderId),
      'subject': subject.trim(),
      'description': description.trim(),
      'category': category,
      'priority': priority,
    });
  }

  Future<void> updateSupportTicket(String id, Map<String, dynamic> fields) async {
    await client.from('support_tickets').update(fields).eq('id', id);
  }

  Future<List<JsonMap>> fetchNotifications(String userId) async {
    final rows = await client
        .from('notifications')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  Future<void> markNotificationRead(String id) async {
    await client.from('notifications').update({'is_read': true}).eq('id', id);
  }

  Future<void> markAllNotificationsRead(String userId) async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
  }

  Future<List<JsonMap>> fetchPayments() async {
    final rows = await client
        .from('payments')
        .select('*, orders(order_number, grand_total), profiles!payments_customer_id_fkey(full_name)')
        .order('created_at', ascending: false);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  Future<List<JsonMap>> fetchPayouts() async {
    final rows = await client
        .from('farmer_payouts')
        .select('*, farmer_profiles(farm_name)')
        .order('created_at', ascending: false);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  Future<void> recordPayout({
    required String farmerId,
    required double amount,
    String? referenceNo,
    String? note,
  }) async {
    await client.rpc('admin_record_payout', params: {
      'p_farmer_id': farmerId,
      'p_amount': amount,
      'p_reference_no': _blank(referenceNo),
      'p_note': _blank(note),
    });
  }

  Future<List<JsonMap>> fetchAuditLogs() async {
    final rows = await client
        .from('audit_logs')
        .select('*, profiles!audit_logs_actor_id_fkey(full_name)')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  Future<Map<String, int>> fetchAdminCounts() async {
    final results = await Future.wait([
      client.from('profiles').select('id'),
      client.from('farmer_profiles').select('id, verification_status'),
      client.from('products').select('id, is_active'),
      client.from('orders').select('id, status'),
      client.from('deliveries').select('id, status'),
      client.from('support_tickets').select('id, status'),
    ]);
    final profiles = results[0];
    final farmers = results[1];
    final products = results[2];
    final orders = results[3];
    final deliveries = results[4];
    final tickets = results[5];
    return {
      'users': profiles.length,
      'farmersPending': farmers.where((r) => r['verification_status'] == 'pending').length,
      'farmersApproved': farmers.where((r) => r['verification_status'] == 'approved').length,
      'products': products.length,
      'orders': orders.length,
      'ordersActive': orders
          .where((r) => !['completed', 'cancelled'].contains(r['status']))
          .length,
      'deliveriesPending': deliveries
          .where((r) => r['status'] == 'awaiting_assignment')
          .length,
      'ticketsOpen': tickets
          .where((r) => !['resolved', 'closed'].contains(r['status']))
          .length,
    };
  }

  Future<List<JsonMap>> fetchProfilesForAdmin() async {
    final rows = await client
        .from('profiles')
        .select('id, full_name, email, phone, role, is_active')
        .order('created_at', ascending: false);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
}

String? _blank(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}
