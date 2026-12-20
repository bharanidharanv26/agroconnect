-- Reference data only. No demo farmers, customers, products, or orders are seeded.

insert into public.categories (name, name_ta, slug, description, icon, sort_order) values
  ('Vegetables', 'காய்கறிகள்', 'vegetables', 'Fresh everyday vegetables from local farms.', 'vegetables', 1),
  ('Fruits', 'பழங்கள்', 'fruits', 'Seasonal and farm-ripened fruits.', 'fruits', 2),
  ('Leafy Vegetables', 'கீரை வகைகள்', 'leafy-vegetables', 'Fresh greens harvested from nearby farms.', 'leafy', 3),
  ('Root Vegetables', 'வேர்க் காய்கறிகள்', 'root-vegetables', 'Carrots, radishes, beetroots, and more.', 'root', 4),
  ('Tubers', 'கிழங்கு வகைகள்', 'tubers', 'Potatoes, tapioca, sweet potatoes, and yams.', 'tubers', 5),
  ('Pulses and Legumes', 'பருப்பு வகைகள்', 'pulses-legumes', 'Dals, beans, and grams.', 'pulses', 6),
  ('Grains and Cereals', 'தானியங்கள்', 'grains-cereals', 'Rice, wheat, and other grains.', 'grains', 7),
  ('Millets', 'சிறுதானியங்கள்', 'millets', 'Traditional Tamil Nadu millets.', 'millets', 8),
  ('Spices', 'நறுமணப் பொருட்கள்', 'spices', 'Whole and ground spices.', 'spices', 9),
  ('Herbs', 'மூலிகைகள்', 'herbs', 'Culinary and medicinal herbs.', 'herbs', 10),
  ('Coconut and Plantation Products', 'தேங்காய் மற்றும் தோட்டப் பொருட்கள்', 'coconut-plantation', 'Coconuts, copra, and plantation produce.', 'coconut', 11),
  ('Other Agricultural Products', 'பிற வேளாண் பொருட்கள்', 'other-agricultural', 'Other farm and garden products.', 'more', 12)
on conflict (slug) do nothing;

-- Default platform commission: 5 percent. Category-specific rows can override this.
insert into public.commission_settings (category_id, rate_percent, is_active)
select null, 5.00, true
where not exists (
  select 1 from public.commission_settings where category_id is null and is_active
);

insert into public.platform_settings (key, value, description, is_public) values
  ('delivery_base_fee', '40'::jsonb, 'Default delivery fee in INR when a pincode has no override.', true),
  ('free_delivery_threshold', '999'::jsonb, 'Order total in INR above which standard delivery is free.', true),
  ('cod_enabled', 'true'::jsonb, 'Whether Cash on Delivery is offered on the platform.', true),
  ('default_low_stock_threshold', '5'::jsonb, 'Default low-stock warning level for new products.', false),
  ('max_delivery_radius_km', '50'::jsonb, 'Default maximum farmer delivery radius.', false),
  ('currency', '"INR"'::jsonb, 'Platform currency.', true)
on conflict (key) do nothing;

-- Reference serviceable pincodes for Tamil Nadu district headquarters.
-- Admins should review and expand this list before launch.
insert into public.serviceable_pincodes
  (pincode, district, state, taluk, city, is_serviceable, delivery_fee, eta_min_days, eta_max_days, cod_available)
values
  ('600001', 'Chennai', 'Tamil Nadu', 'Egmore', 'Chennai', true, 40.00, 1, 2, true),
  ('620001', 'Tiruchirappalli', 'Tamil Nadu', 'Srirangam', 'Tiruchirappalli', true, 40.00, 2, 4, true),
  ('625001', 'Madurai', 'Tamil Nadu', 'Madurai North', 'Madurai', true, 40.00, 2, 4, true),
  ('626001', 'Virudhunagar', 'Tamil Nadu', 'Virudhunagar', 'Virudhunagar', true, 40.00, 2, 4, true),
  ('627001', 'Tirunelveli', 'Tamil Nadu', 'Tirunelveli', 'Tirunelveli', true, 40.00, 2, 4, true),
  ('628001', 'Thoothukudi', 'Tamil Nadu', 'Thoothukudi', 'Thoothukudi', true, 40.00, 2, 4, true),
  ('629001', 'Kanniyakumari', 'Tamil Nadu', 'Agastheeswaram', 'Nagercoil', true, 40.00, 2, 4, true),
  ('632001', 'Vellore', 'Tamil Nadu', 'Vellore', 'Vellore', true, 40.00, 2, 4, true),
  ('636001', 'Salem', 'Tamil Nadu', 'Salem', 'Salem', true, 40.00, 2, 4, true),
  ('638001', 'Erode', 'Tamil Nadu', 'Erode', 'Erode', true, 40.00, 2, 4, true),
  ('641001', 'Coimbatore', 'Tamil Nadu', 'Coimbatore North', 'Coimbatore', true, 40.00, 2, 4, true)
on conflict (pincode) do nothing;
