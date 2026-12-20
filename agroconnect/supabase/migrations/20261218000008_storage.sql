-- Storage buckets and object policies.
-- Path convention:
--   product-images/{farmer_id}/{product_id}/{uuid}.{ext}
--   farmer-verification/{farmer_id}/{uuid}.{ext}
--   avatars/{user_id}/{uuid}.{ext}

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('product-images', 'product-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('farmer-verification', 'farmer-verification', false, 10485760, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']),
  ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Product images: public read, farmer owns their folder, admin manages all.
create policy product_images_public_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'product-images');

create policy product_images_farmer_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'product-images'
    and private.current_farmer_id() is not null
    and (storage.foldername(name))[1] = private.current_farmer_id()::text
  );

create policy product_images_farmer_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'product-images'
    and private.current_farmer_id() is not null
    and (storage.foldername(name))[1] = private.current_farmer_id()::text
  )
  with check (
    bucket_id = 'product-images'
    and private.current_farmer_id() is not null
    and (storage.foldername(name))[1] = private.current_farmer_id()::text
  );

create policy product_images_farmer_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'product-images'
    and private.current_farmer_id() is not null
    and (storage.foldername(name))[1] = private.current_farmer_id()::text
  );

create policy product_images_admin_all on storage.objects
  for all to authenticated
  using (bucket_id = 'product-images' and private.is_admin())
  with check (bucket_id = 'product-images' and private.is_admin());

-- Farmer verification documents: private. Farmer and admins only.
create policy farmer_verification_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'farmer-verification'
    and (
      private.is_admin()
      or (
        private.current_farmer_id() is not null
        and (storage.foldername(name))[1] = private.current_farmer_id()::text
      )
    )
  );

create policy farmer_verification_farmer_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'farmer-verification'
    and private.current_farmer_id() is not null
    and (storage.foldername(name))[1] = private.current_farmer_id()::text
  );

create policy farmer_verification_farmer_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'farmer-verification'
    and (
      private.is_admin()
      or (
        private.current_farmer_id() is not null
        and (storage.foldername(name))[1] = private.current_farmer_id()::text
      )
    )
  )
  with check (
    bucket_id = 'farmer-verification'
    and (
      private.is_admin()
      or (
        private.current_farmer_id() is not null
        and (storage.foldername(name))[1] = private.current_farmer_id()::text
      )
    )
  );

create policy farmer_verification_farmer_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'farmer-verification'
    and (
      private.is_admin()
      or (
        private.current_farmer_id() is not null
        and (storage.foldername(name))[1] = private.current_farmer_id()::text
      )
    )
  );

-- Avatars: public read, owner writes their own folder, admin manages all.
create policy avatars_public_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'avatars');

create policy avatars_owner_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy avatars_owner_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy avatars_owner_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy avatars_admin_all on storage.objects
  for all to authenticated
  using (bucket_id = 'avatars' and private.is_admin())
  with check (bucket_id = 'avatars' and private.is_admin());
