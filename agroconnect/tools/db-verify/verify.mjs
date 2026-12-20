import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');
const migrationsDir = join(root, 'supabase', 'migrations');

let passed = 0;
const failures = [];

function check(name, condition, detail = '') {
  if (condition) {
    passed += 1;
    console.log(`  ok  ${name}`);
  } else {
    failures.push(`${name}${detail ? `: ${detail}` : ''}`);
    console.log(`FAIL  ${name}${detail ? `: ${detail}` : ''}`);
  }
}

async function expectError(name, fn, pattern) {
  try {
    await fn();
    check(name, false, 'expected an error, but the statement succeeded');
  } catch (error) {
    const message = String(error?.message ?? error);
    check(name, pattern.test(message), `unexpected message: ${message}`);
  }
}

const db = new PGlite();

async function sql(query, params = []) {
  const result = await db.query(query, params);
  return result.rows;
}

async function runAs(role, userId, fn) {
  await sql("select set_config('request.jwt.claim.sub', $1, false)", [userId ?? '']);
  await db.exec(`set role ${role}`);
  try {
    return await fn();
  } finally {
    await db.exec('reset role');
    await sql("select set_config('request.jwt.claim.sub', '', false)");
  }
}

const anon = (fn) => runAs('anon', '', fn);
const asUser = (id, fn) => runAs('authenticated', id, fn);
const asAdmin = (fn) => runAs('authenticated', IDS.admin, fn);
const asPostgres = async (fn) => {
  await sql("select set_config('request.jwt.claim.sub', '', false)");
  return fn();
};

const IDS = {
  admin: '00000000-0000-4000-8000-000000000001',
  customerA: '00000000-0000-4000-8000-000000000002',
  customerB: '00000000-0000-4000-8000-000000000003',
  farmer1: '00000000-0000-4000-8000-000000000004',
  farmer2: '00000000-0000-4000-8000-000000000005',
  partner1: '00000000-0000-4000-8000-000000000006',
  partner2: '00000000-0000-4000-8000-000000000007',
};

try {
  console.log('Loading Supabase schema stubs...');
  await db.exec(readFileSync(join(here, 'stubs.sql'), 'utf8'));

  console.log('Applying migrations...');
  const files = readdirSync(migrationsDir).filter((f) => f.endsWith('.sql')).sort();
  for (const file of files) {
    try {
      await db.exec(readFileSync(join(migrationsDir, file), 'utf8'));
      console.log(`  applied ${file}`);
    } catch (error) {
      console.error(`MIGRATION FAILED: ${file}`);
      throw error;
    }
  }

  console.log('\nSeed checks');
  const categories = await asPostgres(() => sql('select id, slug from public.categories order by sort_order'));
  check('seed has 12 categories', categories.length === 12, `found ${categories.length}`);
  check('seed has default commission 5%', (await sql('select rate_percent from public.commission_settings where category_id is null')).length === 1);
  check('seed has serviceable pincodes', (await sql('select count(*)::int as c from public.serviceable_pincodes'))[0].c >= 10);
  const health = await anon(() => sql('select public.health_check() as h'));
  check('anon can call health_check', health[0].h.status === 'ok');

  console.log('\nAccounts and role escalation');
  const users = [
    [IDS.admin, 'admin@agroconnect.test', '9000000001', { full_name: 'Platform Admin', role: 'admin' }],
    [IDS.customerA, 'a@agroconnect.test', '9000000002', { full_name: 'Anitha Customer' }],
    [IDS.customerB, 'b@agroconnect.test', '9000000003', { full_name: 'Bala Customer' }],
    [IDS.farmer1, 'f1@agroconnect.test', '9000000004', { full_name: 'Farmer One' }],
    [IDS.farmer2, 'f2@agroconnect.test', '9000000005', { full_name: 'Farmer Two' }],
    [IDS.partner1, 'd1@agroconnect.test', '9000000006', { full_name: 'Driver One' }],
    [IDS.partner2, 'd2@agroconnect.test', '9000000007', { full_name: 'Driver Two' }],
  ];
  await asPostgres(async () => {
    for (const [id, email, phone, meta] of users) {
      await sql('insert into auth.users (id, email, raw_user_meta_data) values ($1, $2, $3::jsonb)', [id, email, JSON.stringify({ ...meta, phone })]);
    }
  });
  const adminProfile = await sql('select role from public.profiles where id = $1', [IDS.admin]);
  check('signup metadata cannot grant admin role', adminProfile[0].role === 'customer', adminProfile[0].role);

  await asPostgres(async () => {
    await sql("update public.profiles set role = 'admin' where id = $1", [IDS.admin]);
    await sql("insert into public.admin_profiles (user_id) values ($1)", [IDS.admin]);
    await sql("update public.profiles set role = 'delivery_partner' where id in ($1, $2)", [IDS.partner1, IDS.partner2]);
  });

  const f1 = await asUser(IDS.farmer1, async () => {
    const rows = await sql(
      "select * from public.register_farmer('Green Valley Farm', 'Coimbatore', 'Tamil Nadu', 'Coimbatore North', 'Thondamuthur', 'Coimbatore', '641001', 'Vegetables and greens')",
    );
    return rows[0];
  });
  check('customer can register as farmer', f1?.verification_status === 'pending');
  const f2 = await asUser(IDS.farmer2, async () => {
    const rows = await sql(
      "select * from public.register_farmer('Sunrise Organics', 'Madurai', 'Tamil Nadu', 'Madurai North', 'Melur', 'Madurai', '625001', 'Fruits')",
    );
    return rows[0];
  });
  check('second farmer registers as pending', f2?.verification_status === 'pending');

  await expectError('customer cannot call register_farmer twice as admin', () =>
    asAdmin(() => sql("select public.register_farmer('Bad Farm', 'Chennai')")), /Only a customer/);

  const adminNotifications = await asPostgres(() => sql(
    "select count(*)::int as c from public.notifications where type = 'farmer_registered' and user_id = $1",
    [IDS.admin],
  ));
  check('admin receives new farmer registration notification', adminNotifications[0].c === 2, `count ${adminNotifications[0].c}`);

  await expectError('farmer cannot approve own profile', () =>
    asUser(IDS.farmer1, () => sql("update public.farmer_profiles set verification_status = 'approved' where id = $1", [f1.id])),
    /Only an administrator/);

  await asAdmin(async () => {
    await sql("update public.farmer_profiles set verification_status = 'approved', verified_at = now(), verified_by = $1 where id in ($2, $3)", [IDS.admin, f1.id, f2.id]);
  });
  const farmerNotices = await asPostgres(() => sql(
    "select count(*)::int as c from public.notifications where type = 'farmer_verification' and user_id in ($1, $2)",
    [IDS.farmer1, IDS.farmer2],
  ));
  check('farmers are notified about verification', farmerNotices[0].c === 2, `count ${farmerNotices[0].c}`);

  check('public farmer view hides private columns', (await sql("select count(*)::int as c from information_schema.columns where table_schema='public' and table_name='public_farmers' and column_name in ('user_id','verification_note','verified_by')"))[0].c === 0);

  console.log('\nProfile and address RLS');
  const aProfiles = await asUser(IDS.customerA, () => sql('select id from public.profiles'));
  check('customer sees only own profile', aProfiles.length === 1 && aProfiles[0].id === IDS.customerA);
  await expectError('customer cannot promote self to admin', () =>
    asUser(IDS.customerA, () => sql("update public.profiles set role = 'admin' where id = $1", [IDS.customerA])),
    /Only an administrator/);
  await expectError('anon cannot read profiles', () => anon(() => sql('select * from public.profiles')), /permission denied/);

  const addrA = await asUser(IDS.customerA, async () => {
    const rows = await sql(
      "insert into public.customer_addresses (customer_id, label, recipient_name, phone, line1, city, district, pincode, is_default) values ($1, 'Home', 'Anitha', '9000000002', '12 Gandhi Street', 'Coimbatore', 'Coimbatore', '641001', true) returning id",
      [IDS.customerA],
    );
    return rows[0];
  });
  await asUser(IDS.customerB, () => sql(
    "insert into public.customer_addresses (customer_id, label, recipient_name, phone, line1, city, district, pincode) values ($1, 'Home', 'Bala', '9000000003', '5 Anna Nagar', 'Madurai', 'Madurai', '625001')",
    [IDS.customerB],
  ));
  const bSeesAddress = await asUser(IDS.customerB, () => sql('select id from public.customer_addresses where id = $1', [addrA.id]));
  check("customer B cannot read customer A's address", bSeesAddress.length === 0);
  const aAddresses = await asUser(IDS.customerA, () => sql('select id from public.customer_addresses'));
  check('customer A sees only own address', aAddresses.length === 1);

  console.log('\nCatalog RLS');
  await asUser(IDS.farmer1, () => sql(
    "insert into public.farmer_serviceable_pincodes (farmer_id, pincode) values ($1, '641001')", [f1.id],
  ));
  const product1 = await asUser(IDS.farmer1, async () => {
    const rows = await sql(
      "insert into public.products (farmer_id, category_id, name, description, price, unit) select $1, id, 'Farm Tomatoes', 'Fresh red tomatoes from Coimbatore farms.', 50.00, 'kg' from public.categories where slug = 'vegetables' returning id",
      [f1.id],
    );
    await sql('update public.product_inventory set quantity_available = 100, low_stock_threshold = 10 where product_id = $1', [rows[0].id]);
    return rows[0];
  });
  const product2 = await asUser(IDS.farmer2, async () => {
    const rows = await sql(
      "insert into public.products (farmer_id, category_id, name, description, price, unit) select $1, id, 'Madurai Mango', 'Sweet farm mangoes from Madurai.', 80.00, 'kg' from public.categories where slug = 'fruits' returning id",
      [f2.id],
    );
    await sql('update public.product_inventory set quantity_available = 50 where product_id = $1', [rows[0].id]);
    return rows[0];
  });
  const invCount = await asUser(IDS.farmer1, () => sql('select quantity_available from public.product_inventory where product_id = $1', [product1.id]));
  check('product inventory row is created and updated', Number(invCount[0].quantity_available) === 100);
  check('customer sees approved public products', (await asUser(IDS.customerA, () => sql('select id from public.products'))).length === 2);

  await asUser(IDS.farmer1, () => sql(
    "insert into public.product_images (product_id, storage_path, is_primary) values ($1, $2, true)",
    [product1.id, `${f1.id}/${product1.id}/tomato.jpg`],
  ));
  check('anon can read images of public products', (await anon(() => sql('select id from public.product_images where product_id = $1', [product1.id]))).length === 1);
  await asUser(IDS.farmer1, () => sql('update public.products set is_active = false where id = $1', [product1.id]));
  check('anon cannot read images of hidden products', (await anon(() => sql('select id from public.product_images where product_id = $1', [product1.id]))).length === 0);
  await asUser(IDS.farmer1, () => sql('update public.products set is_active = true where id = $1', [product1.id]));

  await asUser(IDS.farmer2, () => sql("update public.products set price = 1 where id = $1", [product1.id])).then(
    (rows) => check('farmer cannot update another farmer product', rows.length === 0),
    (error) => check('farmer cannot update another farmer product', /row-level security|0 rows/i.test(String(error.message)), String(error.message)),
  );
  // A direct update with USING false affects zero rows rather than raising. Verify the price stayed unchanged.
  const p1Price = await sql('select price from public.products where id = $1', [product1.id]);
  check('cross-farmer price change had no effect', Number(p1Price[0].price) === 50);

  console.log('\nCart RLS');
  await asUser(IDS.customerA, () => sql('insert into public.cart_items (customer_id, product_id, quantity) values ($1, $2, 2)', [IDS.customerA, product1.id]));
  check('customer sees own cart', (await asUser(IDS.customerA, () => sql('select id from public.cart_items'))).length === 1);
  check('other customer sees empty cart', (await asUser(IDS.customerB, () => sql('select id from public.cart_items'))).length === 0);
  await expectError('farmer cannot add to cart as customer', () =>
    asUser(IDS.farmer1, () => sql('insert into public.cart_items (customer_id, product_id, quantity) values ($1, $2, 1)', [IDS.farmer1, product1.id])), /row-level security/);
  await asUser(IDS.customerA, () => sql('insert into public.cart_items (customer_id, product_id, quantity) values ($1, $2, 1)', [IDS.customerA, product2.id]));
  check('multi-farmer cart is allowed', (await asUser(IDS.customerA, () => sql('select id from public.cart_items'))).length === 2);

  // Clean the cart for later phases.
  await asPostgres(() => sql('delete from public.cart_items'));

  console.log('\nOrders, isolation, and transitions');
  const orderSetup = await asPostgres(async () => {
    const order = (await sql(
      "insert into public.orders (customer_id, subtotal, delivery_charges, grand_total, payment_method, delivery_address) values ($1, 180.00, 80.00, 260.00, 'cod', $2::jsonb) returning id, order_number",
      [IDS.customerA, JSON.stringify({ recipient_name: 'Anitha', phone: '9000000002', line1: '12 Gandhi Street', city: 'Coimbatore', district: 'Coimbatore', state: 'Tamil Nadu', pincode: '641001' })],
    ))[0];
    const fo1 = (await sql(
      "insert into public.farmer_orders (order_id, order_number, farmer_id, delivery_method, subtotal, delivery_charges, total, commission_rate, commission_amount, farmer_earnings, delivery_address, customer_name, customer_phone) values ($1, $2, $3, 'platform_delivery', 100.00, 40.00, 140.00, 5.00, 5.00, 95.00, $4::jsonb, 'Anitha Customer', '9000000002') returning id",
      [order.id, order.order_number, f1.id, JSON.stringify({ line1: '12 Gandhi Street', pincode: '641001' })],
    ))[0];
    const fo2 = (await sql(
      "insert into public.farmer_orders (order_id, order_number, farmer_id, delivery_method, subtotal, delivery_charges, total, commission_rate, commission_amount, farmer_earnings, delivery_address, customer_name, customer_phone) values ($1, $2, $3, 'farmer_delivery', 80.00, 40.00, 120.00, 5.00, 4.00, 116.00, $4::jsonb, 'Anitha Customer', '9000000002') returning id",
      [order.id, order.order_number, f2.id, JSON.stringify({ line1: '12 Gandhi Street', pincode: '641001' })],
    ))[0];
    await sql(
      "insert into public.order_items (order_id, farmer_order_id, product_id, farmer_id, product_name, unit, unit_price, quantity, line_total) values ($1, $2, $3, $4, 'Farm Tomatoes', 'kg', 50.00, 2, 100.00), ($1, $5, $6, $7, 'Madurai Mango', 'kg', 80.00, 1, 80.00)",
      [order.id, fo1.id, product1.id, f1.id, fo2.id, product2.id, f2.id],
    );
    const delivery = (await sql(
      "insert into public.deliveries (farmer_order_id, delivery_address, delivery_fee) values ($1, $2::jsonb, 40.00) returning id",
      [fo1.id, JSON.stringify({ line1: '12 Gandhi Street', pincode: '641001' })],
    ))[0];
    await sql(
      "insert into public.payments (order_id, customer_id, amount, method, status, idempotency_key) values ($1, $2, 260.00, 'cod', 'pending', 'order-1-cod')",
      [order.id, IDS.customerA],
    );
    return { order, fo1, fo2, delivery };
  });
  check('order totals satisfy database checks', Boolean(orderSetup.order.id));

  await expectError('customer cannot insert orders directly', () =>
    asUser(IDS.customerA, () => sql("insert into public.orders (customer_id, grand_total, payment_method, delivery_address) values ($1, 0, 'cod', '{}'::jsonb)", [IDS.customerA])), /permission denied/);

  const aOrders = await asUser(IDS.customerA, () => sql('select id from public.orders'));
  check('customer sees own order', aOrders.length === 1);
  check('other customer sees no order', (await asUser(IDS.customerB, () => sql('select id from public.orders where id = $1', [orderSetup.order.id]))).length === 0);
  check('farmer cannot read parent order totals', (await asUser(IDS.farmer1, () => sql('select id from public.orders'))).length === 0);
  const f1Orders = await asUser(IDS.farmer1, () => sql('select id, farmer_id from public.farmer_orders'));
  check('farmer sees only own fulfilment order', f1Orders.length === 1 && f1Orders[0].id === orderSetup.fo1.id);
  const f1Items = await asUser(IDS.farmer1, () => sql('select id from public.order_items'));
  check('farmer sees only own order items', f1Items.length === 1);

  const f1Accept = await asUser(IDS.farmer1, () => sql("update public.farmer_orders set status = 'accepted' where id = $1 returning status, accepted_at", [orderSetup.fo1.id]));
  check('farmer accepts own order', f1Accept[0]?.status === 'accepted' && f1Accept[0]?.accepted_at != null);
  await expectError('farmer cannot alter farmer order totals', () =>
    asUser(IDS.farmer1, () => sql('update public.farmer_orders set total = 1 where id = $1', [orderSetup.fo1.id])), /cannot be changed directly/);
  await expectError('invalid status jump is rejected', () =>
    asUser(IDS.farmer1, () => sql("update public.farmer_orders set status = 'delivered' where id = $1", [orderSetup.fo1.id])), /Invalid farmer order status/);
  const f2Before = await asUser(IDS.farmer2, () => sql('select status from public.farmer_orders where id = $1', [orderSetup.fo2.id]));
  check('other farmer order was unaffected', f2Before[0].status === 'pending');
  const crossUpdate = await asUser(IDS.farmer1, () => sql("update public.farmer_orders set status = 'cancelled' where id = $1 returning id", [orderSetup.fo2.id]));
  check('farmer cannot change another farmer order', crossUpdate.length === 0);

  console.log('\nDelivery RLS');
  // Delivery partner rows must be created after their account role is set.
  const partners = await asPostgres(async () => {
    const p1 = (await sql("insert into public.delivery_partners (user_id, full_name, phone, service_district) values ($1, 'Driver One', '9000000006', 'Coimbatore') returning id", [IDS.partner1]))[0];
    const p2 = (await sql("insert into public.delivery_partners (user_id, full_name, phone, service_district) values ($1, 'Driver Two', '9000000007', 'Madurai') returning id", [IDS.partner2]))[0];
    return { p1, p2 };
  });
  const assigned = await asAdmin(() => sql("update public.deliveries set delivery_partner_id = $1, status = 'assigned' where id = $2 returning status", [partners.p1.id, orderSetup.delivery.id]));
  check('admin assigns delivery partner', assigned[0]?.status === 'assigned');

  check('assigned partner sees delivery', (await asUser(IDS.partner1, () => sql('select id from public.deliveries'))).length === 1);
  check('unassigned partner sees no delivery', (await asUser(IDS.partner2, () => sql('select id from public.deliveries'))).length === 0);
  check('assigned partner sees items for delivery', (await asUser(IDS.partner1, () => sql('select id from public.order_items'))).length === 1);
  check('unassigned partner sees no items', (await asUser(IDS.partner2, () => sql('select id from public.order_items'))).length === 0);
  await expectError('partner cannot reassign delivery', () =>
    asUser(IDS.partner1, () => sql('update public.deliveries set delivery_partner_id = $1 where id = $2', [partners.p2.id, orderSetup.delivery.id])), /Only an administrator/);
  await expectError('partner cannot skip delivery steps', () =>
    asUser(IDS.partner1, () => sql("update public.deliveries set status = 'delivered' where id = $1", [orderSetup.delivery.id])), /Invalid delivery status/);
  const pickedUp = await asUser(IDS.partner1, () => sql("update public.deliveries set status = 'picked_up' where id = $1 returning status", [orderSetup.delivery.id]));
  check('partner can mark pickup', pickedUp[0]?.status === 'picked_up');

  console.log('\nPayments and reviews');
  check('customer sees own payment', (await asUser(IDS.customerA, () => sql('select id from public.payments'))).length === 1);
  check('other customer sees no payment', (await asUser(IDS.customerB, () => sql('select id from public.payments'))).length === 0);
  await expectError('customer cannot insert payment records', () =>
    asUser(IDS.customerA, () => sql("insert into public.payments (order_id, customer_id, amount, method) values ($1, $2, 1.00, 'cod')", [orderSetup.order.id, IDS.customerA])), /permission denied/);

  await expectError('review requires a delivered purchase', () =>
    asUser(IDS.customerA, () => sql("insert into public.reviews (product_id, customer_id, rating, comment) values ($1, $2, 5, 'Great')", [product1.id, IDS.customerA])), /row-level security/);

  await asAdmin(async () => {
    for (const next of ['preparing', 'ready_for_pickup', 'out_for_delivery', 'delivered']) {
      await sql('update public.farmer_orders set status = $1 where id = $2', [next, orderSetup.fo1.id]);
    }
  });
  const review = await asUser(IDS.customerA, () => sql("insert into public.reviews (product_id, customer_id, rating, title, comment) values ($1, $2, 5, 'Very fresh', 'Tomatoes arrived fresh and on time.') returning id", [product1.id, IDS.customerA]));
  check('customer can review delivered product', review.length === 1);
  await expectError('duplicate review is rejected', () =>
    asUser(IDS.customerA, () => sql("insert into public.reviews (product_id, customer_id, rating) values ($1, $2, 4)", [product1.id, IDS.customerA])), /duplicate key|unique/i);
  const ratings = await anon(() => sql('select average_rating, review_count from public.product_ratings where product_id = $1', [product1.id]));
  check('public product rating is aggregated', Number(ratings[0]?.average_rating) === 5 && ratings[0]?.review_count === 1);

  console.log('\nNotifications, support, and audit');
  await asPostgres(() => sql("insert into public.notifications (user_id, title, body, type) values ($1, 'Order update', 'Your order is accepted.', 'order_accepted')", [IDS.customerA]));
  check('customer reads own notifications', (await asUser(IDS.customerA, () => sql('select id from public.notifications'))).length === 1);
  check('other customer cannot read those notifications', (await asUser(IDS.customerB, () => sql('select id from public.notifications'))).length === 0);
  await asUser(IDS.customerA, () => sql("insert into public.notifications (user_id, title, body, type) values ($1, 'Hi', 'Body', 'test')", [IDS.customerA])).then(
    () => check('customer cannot create notifications directly', false),
    (error) => check('customer cannot create notifications directly', /row-level security/.test(String(error.message)), String(error.message)),
  );
  const ticket = await asUser(IDS.customerA, () => sql("insert into public.support_tickets (user_id, subject, description) values ($1, 'Delivery question', 'Where is my second farmer order?') returning ticket_number, status", [IDS.customerA]));
  check('customer can open support ticket', ticket[0]?.status === 'open' && /^TKT/.test(ticket[0]?.ticket_number ?? ''));
  await asUser(IDS.customerB, () => sql("update public.support_tickets set description = 'Hacked by another customer' where user_id = $1", [IDS.customerA])).then(
    () => {},
  );
  const ticketAfter = await asPostgres(() => sql('select description from public.support_tickets where user_id = $1', [IDS.customerA]));
  check('other customer cannot edit ticket', ticketAfter[0].description === 'Where is my second farmer order?');

  const catBefore = await asPostgres(() => sql("select id from public.categories where slug = 'herbs'"));
  await asAdmin(() => sql("update public.categories set description = 'Updated by admin' where id = $1", [catBefore[0].id]));
  const logs = await asAdmin(() => sql("select action, entity_type from public.audit_logs where entity_type = 'categories'"));
  check('admin change writes audit log', logs.some((l) => l.action === 'update_categories'));
  check('non-admin cannot read audit logs', (await asUser(IDS.customerA, () => sql('select id from public.audit_logs'))).length === 0);

  console.log('\nStorage policies');
  await asUser(IDS.farmer1, () => sql("insert into storage.objects (bucket_id, name) values ('product-images', $1)", [`${f1.id}/${product1.id}/tomato.jpg`]));
  const badUpload = await asUser(IDS.farmer2, () => sql("insert into storage.objects (bucket_id, name) values ('product-images', $1) returning id", [`${f1.id}/${product1.id}/stolen.jpg`])).then(
    (rows) => rows.length === 0,
    (error) => /row-level security/.test(String(error.message)),
  );
  check('farmer cannot upload into another farmer folder', badUpload);
  check('public can read product images', (await anon(() => sql("select id from storage.objects where bucket_id = 'product-images'"))).length === 1);
  await asUser(IDS.farmer1, () => sql("insert into storage.objects (bucket_id, name) values ('farmer-verification', $1)", [`${f1.id}/aadhaar.pdf`]));
  check('anon cannot list private verification files', (await anon(() => sql("select id from storage.objects where bucket_id = 'farmer-verification'"))).length === 0);
  check('admin can list verification files', (await asAdmin(() => sql("select id from storage.objects where bucket_id = 'farmer-verification'"))).length === 1);
} catch (error) {
  failures.push(`Fatal: ${error?.stack ?? error}`);
  console.error(error);
} finally {
  await db.close();
}

console.log(`\n${passed} checks passed, ${failures.length} failed`);
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
