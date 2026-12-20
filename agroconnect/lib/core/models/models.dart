/// Lightweight data models parsed from Supabase rows.
///
/// Money values are kept as [double] only for display and form input. Final
/// totals are always calculated and stored by database functions.

typedef JsonMap = Map<String, dynamic>;

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String? _s(dynamic v) {
  if (v == null) return null;
  final text = v.toString().trim();
  return text.isEmpty ? null : text;
}

List<JsonMap> _list(dynamic v) {
  if (v is List) {
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

JsonMap _map(dynamic v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  return const {};
}

class Profile {
  const Profile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.email,
    this.avatarUrl,
    this.preferredLanguage = 'en',
    this.isActive = true,
  });

  factory Profile.fromMap(JsonMap m) => Profile(
    id: m['id'].toString(),
    role: _s(m['role']) ?? 'customer',
    fullName: _s(m['full_name']) ?? '',
    phone: _s(m['phone']),
    email: _s(m['email']),
    avatarUrl: _s(m['avatar_url']),
    preferredLanguage: _s(m['preferred_language']) ?? 'en',
    isActive: m['is_active'] != false,
  );

  final String id;
  final String role;
  final String fullName;
  final String? phone;
  final String? email;
  final String? avatarUrl;
  final String preferredLanguage;
  final bool isActive;

  bool get isCustomer => role == 'customer';
  bool get isFarmer => role == 'farmer';
  bool get isAdmin => role == 'admin';
  bool get isDeliveryPartner => role == 'delivery_partner';
}

class FarmerProfile {
  const FarmerProfile({
    required this.id,
    required this.userId,
    required this.farmName,
    this.description,
    this.state = 'Tamil Nadu',
    required this.district,
    this.taluk,
    this.village,
    this.city,
    this.pincode,
    this.verificationStatus = 'pending',
    this.verificationNote,
    this.isActive = true,
    this.deliveryMode = 'platform_delivery',
    this.deliveryRadiusKm = 15,
    this.ownerName,
    this.ownerEmail,
    this.ownerPhone,
  });

  factory FarmerProfile.fromMap(JsonMap m) {
    final owner = _map(m['profile'] ?? m['profiles']);
    return FarmerProfile(
      id: m['id'].toString(),
      userId: m['user_id'].toString(),
      farmName: _s(m['farm_name']) ?? '',
      description: _s(m['description']),
      state: _s(m['state']) ?? 'Tamil Nadu',
      district: _s(m['district']) ?? '',
      taluk: _s(m['taluk']),
      village: _s(m['village']),
      city: _s(m['city']),
      pincode: _s(m['pincode']),
      verificationStatus: _s(m['verification_status']) ?? 'pending',
      verificationNote: _s(m['verification_note']),
      isActive: m['is_active'] != false,
      deliveryMode: _s(m['delivery_mode']) ?? 'platform_delivery',
      deliveryRadiusKm: _d(m['delivery_radius_km']),
      ownerName: _s(owner['full_name']),
      ownerEmail: _s(owner['email']),
      ownerPhone: _s(owner['phone']),
    );
  }

  final String id;
  final String userId;
  final String farmName;
  final String? description;
  final String state;
  final String district;
  final String? taluk;
  final String? village;
  final String? city;
  final String? pincode;
  final String verificationStatus;
  final String? verificationNote;
  final bool isActive;
  final String deliveryMode;
  final double deliveryRadiusKm;
  final String? ownerName;
  final String? ownerEmail;
  final String? ownerPhone;

  bool get isApproved => verificationStatus == 'approved';
  bool get isPending => verificationStatus == 'pending';
  bool get isRejected => verificationStatus == 'rejected';
}

class Category {
  const Category({
    required this.id,
    required this.name,
    this.nameTa,
    required this.slug,
    this.isActive = true,
    this.sortOrder = 0,
  });

  factory Category.fromMap(JsonMap m) => Category(
    id: m['id'].toString(),
    name: _s(m['name']) ?? '',
    nameTa: _s(m['name_ta']),
    slug: _s(m['slug']) ?? '',
    isActive: m['is_active'] != false,
    sortOrder: _i(m['sort_order']),
  );

  final String id;
  final String name;
  final String? nameTa;
  final String slug;
  final bool isActive;
  final int sortOrder;

  String label(String languageCode) =>
      languageCode == 'ta' && nameTa != null ? nameTa! : name;
}

class Product {
  const Product({
    required this.id,
    required this.farmerId,
    required this.categoryId,
    required this.name,
    this.nameTa,
    required this.description,
    required this.price,
    required this.unit,
    this.minOrderQty = 1,
    this.maxOrderQty = 100,
    this.isAvailable = true,
    this.deliveryAvailable = true,
    this.isActive = true,
    this.stock = 0,
    this.imagePath,
    this.categoryName,
    this.categoryNameTa,
    this.farmName,
    this.farmDistrict,
    this.deliveryMode,
    this.rating,
    this.reviewCount = 0,
  });

  factory Product.fromMap(JsonMap m) {
    final images = _list(m['product_images']);
    String? imagePath;
    for (final img in images) {
      if (img['is_primary'] == true) {
        imagePath = _s(img['storage_path']);
        break;
      }
    }
    imagePath ??= images.isNotEmpty ? _s(images.first['storage_path']) : null;
    final category = _map(m['categories'] ?? m['category']);
    final inventory = m['product_inventory'];
    JsonMap inv = const {};
    if (inventory is List && inventory.isNotEmpty) {
      inv = _map(inventory.first);
    } else if (inventory is Map) {
      inv = _map(inventory);
    }
    return Product(
      id: m['id'].toString(),
      farmerId: m['farmer_id'].toString(),
      categoryId: m['category_id'].toString(),
      name: _s(m['name']) ?? '',
      nameTa: _s(m['name_ta']),
      description: _s(m['description']) ?? '',
      price: _d(m['price']),
      unit: _s(m['unit']) ?? 'kg',
      minOrderQty: _d(m['min_order_quantity']) == 0 ? 1 : _d(m['min_order_quantity']),
      maxOrderQty: _d(m['max_order_quantity']) == 0 ? 100 : _d(m['max_order_quantity']),
      isAvailable: m['is_available'] != false,
      deliveryAvailable: m['delivery_available'] != false,
      isActive: m['is_active'] != false,
      stock: _d(inv['quantity_available']),
      imagePath: imagePath,
      categoryName: _s(category['name']),
      categoryNameTa: _s(category['name_ta']),
      farmName: _s(m['farm_name']),
      farmDistrict: _s(m['farm_district']),
      deliveryMode: _s(m['delivery_mode']),
      rating: m['average_rating'] == null ? null : _d(m['average_rating']),
      reviewCount: _i(m['review_count']),
    );
  }

  final String id;
  final String farmerId;
  final String categoryId;
  final String name;
  final String? nameTa;
  final String description;
  final double price;
  final String unit;
  final double minOrderQty;
  final double maxOrderQty;
  final bool isAvailable;
  final bool deliveryAvailable;
  final bool isActive;
  final double stock;
  final String? imagePath;
  final String? categoryName;
  final String? categoryNameTa;
  final String? farmName;
  final String? farmDistrict;
  final String? deliveryMode;
  final double? rating;
  final int reviewCount;

  String displayName(String languageCode) =>
      languageCode == 'ta' && nameTa != null ? nameTa! : name;
  bool get inStock => stock > 0 && isActive && isAvailable;
}

class CartLine {
  const CartLine({required this.id, required this.quantity, required this.product});

  final String id;
  final double quantity;
  final Product product;
}

class Address {
  const Address({
    required this.id,
    required this.customerId,
    required this.label,
    required this.recipientName,
    required this.phone,
    required this.line1,
    this.line2,
    required this.city,
    required this.district,
    this.state = 'Tamil Nadu',
    this.taluk,
    this.village,
    required this.pincode,
    this.isDefault = false,
  });

  factory Address.fromMap(JsonMap m) => Address(
    id: m['id'].toString(),
    customerId: m['customer_id'].toString(),
    label: _s(m['label']) ?? 'Home',
    recipientName: _s(m['recipient_name']) ?? '',
    phone: _s(m['phone']) ?? '',
    line1: _s(m['line1']) ?? '',
    line2: _s(m['line2']),
    city: _s(m['city']) ?? '',
    district: _s(m['district']) ?? '',
    state: _s(m['state']) ?? 'Tamil Nadu',
    taluk: _s(m['taluk']),
    village: _s(m['village']),
    pincode: _s(m['pincode']) ?? '',
    isDefault: m['is_default'] == true,
  );

  final String id;
  final String customerId;
  final String label;
  final String recipientName;
  final String phone;
  final String line1;
  final String? line2;
  final String city;
  final String district;
  final String state;
  final String? taluk;
  final String? village;
  final String pincode;
  final bool isDefault;

  String get singleLine {
    final parts = [line1, if (line2 != null) line2!, city, district, state, pincode];
    return parts.join(', ');
  }
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.orderId,
    required this.farmerOrderId,
    this.productId,
    required this.farmerId,
    required this.productName,
    required this.unit,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
  });

  factory OrderItem.fromMap(JsonMap m) => OrderItem(
    id: m['id'].toString(),
    orderId: m['order_id'].toString(),
    farmerOrderId: m['farmer_order_id'].toString(),
    productId: _s(m['product_id']),
    farmerId: m['farmer_id'].toString(),
    productName: _s(m['product_name']) ?? '',
    unit: _s(m['unit']) ?? 'kg',
    unitPrice: _d(m['unit_price']),
    quantity: _d(m['quantity']),
    lineTotal: _d(m['line_total']),
  );

  final String id;
  final String orderId;
  final String farmerOrderId;
  final String? productId;
  final String farmerId;
  final String productName;
  final String unit;
  final double unitPrice;
  final double quantity;
  final double lineTotal;
}

class DeliveryInfo {
  const DeliveryInfo({
    required this.id,
    required this.farmerOrderId,
    this.deliveryPartnerId,
    required this.status,
    this.pickupAddress = const {},
    this.deliveryAddress = const {},
    this.deliveryFee = 0,
    this.failureReason,
    this.partnerName,
    this.partnerPhone,
    this.farmerOrder,
  });

  factory DeliveryInfo.fromMap(JsonMap m) {
    final partner = _map(m['delivery_partners'] ?? m['delivery_partner']);
    final foRaw = m['farmer_orders'];
    FarmerOrder? farmerOrder;
    if (foRaw is Map) {
      farmerOrder = FarmerOrder.fromMap(Map<String, dynamic>.from(foRaw));
    } else if (foRaw is List && foRaw.isNotEmpty && foRaw.first is Map) {
      farmerOrder = FarmerOrder.fromMap(Map<String, dynamic>.from(foRaw.first as Map));
    }
    return DeliveryInfo(
      id: m['id'].toString(),
      farmerOrderId: m['farmer_order_id'].toString(),
      deliveryPartnerId: _s(m['delivery_partner_id']),
      status: _s(m['status']) ?? 'awaiting_assignment',
      pickupAddress: _map(m['pickup_address']),
      deliveryAddress: _map(m['delivery_address']),
      deliveryFee: _d(m['delivery_fee']),
      failureReason: _s(m['failure_reason']),
      partnerName: _s(partner['full_name']),
      partnerPhone: _s(partner['phone']),
      farmerOrder: farmerOrder,
    );
  }

  final String id;
  final String farmerOrderId;
  final String? deliveryPartnerId;
  final String status;
  final JsonMap pickupAddress;
  final JsonMap deliveryAddress;
  final double deliveryFee;
  final String? failureReason;
  final String? partnerName;
  final String? partnerPhone;
  final FarmerOrder? farmerOrder;
}

class FarmerOrder {
  const FarmerOrder({
    required this.id,
    required this.orderId,
    required this.orderNumber,
    required this.farmerId,
    required this.status,
    required this.deliveryMethod,
    required this.subtotal,
    required this.deliveryCharges,
    required this.total,
    required this.commissionAmount,
    required this.farmerEarnings,
    this.deliveryAddress = const {},
    required this.customerName,
    this.customerPhone,
    this.codCollected = false,
    this.cancellationReason,
    this.createdAt,
    this.items = const [],
    this.delivery,
    this.orderStatus,
    this.customerId,
    this.paymentMethod,
    this.paymentStatus,
  });

  factory FarmerOrder.fromMap(JsonMap m) => FarmerOrder(
    id: m['id'].toString(),
    orderId: m['order_id'].toString(),
    orderNumber: _s(m['order_number']) ?? '',
    farmerId: m['farmer_id'].toString(),
    status: _s(m['status']) ?? 'pending',
    deliveryMethod: _s(m['delivery_method']) ?? 'platform_delivery',
    subtotal: _d(m['subtotal']),
    deliveryCharges: _d(m['delivery_charges']),
    total: _d(m['total']),
    commissionAmount: _d(m['commission_amount']),
    farmerEarnings: _d(m['farmer_earnings']),
    deliveryAddress: _map(m['delivery_address']),
    customerName: _s(m['customer_name']) ?? '',
    customerPhone: _s(m['customer_phone']),
    codCollected: m['cod_collected'] == true,
    cancellationReason: _s(m['cancellation_reason']),
    createdAt: _s(m['created_at']),
    items: _list(m['order_items']).map(OrderItem.fromMap).toList(),
    delivery: _deliveryFrom(m['deliveries']),
    orderStatus: _s(m['order_status']),
    customerId: _s(m['customer_id']),
    paymentMethod: _s(m['payment_method']),
    paymentStatus: _s(m['payment_status']),
  );

  final String id;
  final String orderId;
  final String orderNumber;
  final String farmerId;
  final String status;
  final String deliveryMethod;
  final double subtotal;
  final double deliveryCharges;
  final double total;
  final double commissionAmount;
  final double farmerEarnings;
  final JsonMap deliveryAddress;
  final String customerName;
  final String? customerPhone;
  final bool codCollected;
  final String? cancellationReason;
  final String? createdAt;
  final List<OrderItem> items;
  final DeliveryInfo? delivery;
  final String? orderStatus;
  final String? customerId;
  final String? paymentMethod;
  final String? paymentStatus;
}

DeliveryInfo? _deliveryFrom(dynamic v) {
  if (v is List && v.isNotEmpty) return DeliveryInfo.fromMap(_map(v.first));
  if (v is Map) return DeliveryInfo.fromMap(_map(v));
  return null;
}

class Order {
  const Order({
    required this.id,
    required this.orderNumber,
    required this.customerId,
    required this.status,
    required this.subtotal,
    required this.deliveryCharges,
    required this.discountTotal,
    required this.taxTotal,
    required this.grandTotal,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.deliveryAddress,
    this.notes,
    this.placedAt,
    this.farmerOrders = const [],
    this.customerName,
    this.customerPhone,
  });

  factory Order.fromMap(JsonMap m) {
    final customer = _map(m['profiles'] ?? m['customer']);
    return Order(
      id: m['id'].toString(),
      orderNumber: _s(m['order_number']) ?? '',
      customerId: m['customer_id'].toString(),
      status: _s(m['status']) ?? 'placed',
      subtotal: _d(m['subtotal']),
      deliveryCharges: _d(m['delivery_charges']),
      discountTotal: _d(m['discount_total']),
      taxTotal: _d(m['tax_total']),
      grandTotal: _d(m['grand_total']),
      paymentMethod: _s(m['payment_method']) ?? 'cod',
      paymentStatus: _s(m['payment_status']) ?? 'pending',
      deliveryAddress: _map(m['delivery_address']),
      notes: _s(m['notes']),
      placedAt: _s(m['placed_at']),
      farmerOrders: _list(m['farmer_orders']).map(FarmerOrder.fromMap).toList(),
      customerName: _s(customer['full_name']),
      customerPhone: _s(customer['phone']),
    );
  }

  final String id;
  final String orderNumber;
  final String customerId;
  final String status;
  final double subtotal;
  final double deliveryCharges;
  final double discountTotal;
  final double taxTotal;
  final double grandTotal;
  final String paymentMethod;
  final String paymentStatus;
  final JsonMap deliveryAddress;
  final String? notes;
  final String? placedAt;
  final List<FarmerOrder> farmerOrders;
  final String? customerName;
  final String? customerPhone;
}

class Review {
  const Review({
    required this.id,
    required this.productId,
    required this.customerId,
    required this.rating,
    this.title,
    this.comment,
    this.createdAt,
  });

  factory Review.fromMap(JsonMap m) => Review(
    id: m['id'].toString(),
    productId: m['product_id'].toString(),
    customerId: m['customer_id'].toString(),
    rating: _i(m['rating']),
    title: _s(m['title']),
    comment: _s(m['comment']),
    createdAt: _s(m['created_at']),
  );

  final String id;
  final String productId;
  final String customerId;
  final int rating;
  final String? title;
  final String? comment;
  final String? createdAt;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.data = const {},
    this.isRead = false,
    this.createdAt,
  });

  factory AppNotification.fromMap(JsonMap m) => AppNotification(
    id: m['id'].toString(),
    title: _s(m['title']) ?? '',
    body: _s(m['body']) ?? '',
    type: _s(m['type']) ?? 'general',
    data: _map(m['data']),
    isRead: m['is_read'] == true,
    createdAt: _s(m['created_at']),
  );

  final String id;
  final String title;
  final String body;
  final String type;
  final JsonMap data;
  final bool isRead;
  final String? createdAt;
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.ticketNumber,
    required this.userId,
    this.orderId,
    required this.subject,
    required this.description,
    required this.category,
    required this.priority,
    required this.status,
    this.resolution,
    this.createdAt,
    this.userName,
    this.userEmail,
  });

  factory SupportTicket.fromMap(JsonMap m) {
    final user = _map(m['profiles'] ?? m['user']);
    return SupportTicket(
      id: m['id'].toString(),
      ticketNumber: _s(m['ticket_number']) ?? '',
      userId: m['user_id'].toString(),
      orderId: _s(m['order_id']),
      subject: _s(m['subject']) ?? '',
      description: _s(m['description']) ?? '',
      category: _s(m['category']) ?? 'general',
      priority: _s(m['priority']) ?? 'medium',
      status: _s(m['status']) ?? 'open',
      resolution: _s(m['resolution']),
      createdAt: _s(m['created_at']),
      userName: _s(user['full_name']),
      userEmail: _s(user['email']),
    );
  }

  final String id;
  final String ticketNumber;
  final String userId;
  final String? orderId;
  final String subject;
  final String description;
  final String category;
  final String priority;
  final String status;
  final String? resolution;
  final String? createdAt;
  final String? userName;
  final String? userEmail;
}

class ServiceablePincode {
  const ServiceablePincode({
    required this.pincode,
    required this.district,
    this.city,
    this.taluk,
    this.state = 'Tamil Nadu',
    this.isServiceable = true,
    this.deliveryFee = 0,
    this.etaMinDays = 2,
    this.etaMaxDays = 4,
    this.codAvailable = true,
  });

  factory ServiceablePincode.fromMap(JsonMap m) => ServiceablePincode(
    pincode: _s(m['pincode']) ?? '',
    district: _s(m['district']) ?? '',
    city: _s(m['city']),
    taluk: _s(m['taluk']),
    state: _s(m['state']) ?? 'Tamil Nadu',
    isServiceable: m['is_serviceable'] != false,
    deliveryFee: _d(m['delivery_fee']),
    etaMinDays: _i(m['eta_min_days']),
    etaMaxDays: _i(m['eta_max_days']),
    codAvailable: m['cod_available'] != false,
  );

  final String pincode;
  final String district;
  final String? city;
  final String? taluk;
  final String state;
  final bool isServiceable;
  final double deliveryFee;
  final int etaMinDays;
  final int etaMaxDays;
  final bool codAvailable;
}

class DeliveryPartner {
  const DeliveryPartner({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.phone,
    this.vehicleType,
    this.vehicleNumber,
    this.serviceDistrict,
    this.isActive = true,
    this.email,
  });

  factory DeliveryPartner.fromMap(JsonMap m) {
    final profile = _map(m['profiles'] ?? m['profile']);
    return DeliveryPartner(
      id: m['id'].toString(),
      userId: m['user_id'].toString(),
      fullName: _s(m['full_name']) ?? '',
      phone: _s(m['phone']) ?? '',
      vehicleType: _s(m['vehicle_type']),
      vehicleNumber: _s(m['vehicle_number']),
      serviceDistrict: _s(m['service_district']),
      isActive: m['is_active'] != false,
      email: _s(profile['email']),
    );
  }

  final String id;
  final String userId;
  final String fullName;
  final String phone;
  final String? vehicleType;
  final String? vehicleNumber;
  final String? serviceDistrict;
  final bool isActive;
  final String? email;
}

class CommissionSetting {
  const CommissionSetting({
    required this.id,
    this.categoryId,
    required this.ratePercent,
    this.categoryName,
    this.isActive = true,
  });

  factory CommissionSetting.fromMap(JsonMap m) {
    final cat = _map(m['categories']);
    return CommissionSetting(
      id: m['id'].toString(),
      categoryId: _s(m['category_id']),
      ratePercent: _d(m['rate_percent']),
      categoryName: _s(cat['name']),
      isActive: m['is_active'] != false,
    );
  }

  final String id;
  final String? categoryId;
  final double ratePercent;
  final String? categoryName;
  final bool isActive;
}
