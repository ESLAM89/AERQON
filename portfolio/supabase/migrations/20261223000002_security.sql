-- Authorization: owner check, table privileges, row level security, storage.

-- ------------------------------------------------------------- owner check
create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.owner o where o.user_id = (select auth.uid()));
$$;

-- Appoints the owner by e-mail. Callable from the SQL editor or with the secret
-- key only. Replaces any previous owner.
create function public.set_owner(owner_email text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid;
begin
  select id into uid from auth.users where lower(email) = lower(btrim(owner_email));
  if uid is null then
    raise exception 'No auth user with that e-mail. Create the user first.';
  end if;
  delete from private.owner where user_id <> uid;
  insert into private.owner (user_id) values (uid) on conflict (user_id) do nothing;
  insert into public.profiles (id) values (uid) on conflict (id) do nothing;
  return uid;
end $$;

-- True when a file is used by something the public can see.
create function private.media_is_public(mid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.project_images i join public.projects p on p.id = i.project_id
                 where i.media_id = mid and p.publication = 'published')
      or exists (select 1 from public.skills s where s.logo_id = mid and s.is_visible)
      or exists (select 1 from public.testimonials t where t.image_id = mid and t.is_visible)
      or exists (select 1 from public.site_settings s
                 where mid in (s.logo_id, s.favicon_id, s.og_image_id, s.profile_image_id, s.cv_en_id, s.cv_ar_id));
$$;

-- ------------------------------------------------------- table privileges
-- Start from nothing: grants decide which verbs exist, RLS decides which rows.
revoke all on all tables    in schema public  from anon, authenticated;
revoke all on all functions in schema public  from public, anon, authenticated;
revoke all on all functions in schema private from public;
grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to service_role;

grant select on
  public.projects, public.project_translations, public.project_images, public.categories,
  public.category_translations, public.services, public.service_translations, public.skills,
  public.testimonials, public.testimonial_translations, public.social_links, public.site_settings,
  public.media_library
to anon;
grant select, insert, update, delete on
  public.projects, public.project_translations, public.project_images, public.categories,
  public.category_translations, public.services, public.service_translations, public.skills,
  public.testimonials, public.testimonial_translations, public.social_links, public.media_library
to authenticated;
grant select, update on public.site_settings, public.profiles to authenticated;
-- No insert for anyone but the server: visitors cannot write inquiries directly.
grant select, update, delete on public.inquiries to authenticated;
grant select, insert, delete on public.inquiry_notes to authenticated;

grant usage on schema private to anon, authenticated, service_role;
grant execute on function private.media_is_public(uuid) to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated, service_role;
grant execute on function public.set_owner(text) to service_role;

-- ------------------------------------------------------ row level security
do $$
declare t text;
begin
  foreach t in array array[
    'profiles','media_library','categories','category_translations','projects','project_translations',
    'project_images','services','service_translations','skills','inquiries','inquiry_notes','testimonials',
    'testimonial_translations','social_links','site_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    if t <> 'profiles' then
      execute format('create policy "owner manages %1$s" on public.%1$I for all to authenticated
                      using ((select public.is_admin())) with check ((select public.is_admin()))', t);
    end if;
  end loop;
end $$;
alter table private.owner       enable row level security;
alter table private.rate_limits enable row level security;

create policy "owner reads own profile" on public.profiles for select to authenticated
  using (id = (select auth.uid()) and (select public.is_admin()));
create policy "owner edits own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid()) and (select public.is_admin()))
  with check (id = (select auth.uid()) and (select public.is_admin()));

create policy "public reads published projects" on public.projects for select to anon, authenticated
  using (publication = 'published');
create policy "public reads published project text" on public.project_translations for select to anon, authenticated
  using (exists (select 1 from public.projects p where p.id = project_id and p.publication = 'published'));
create policy "public reads published project images" on public.project_images for select to anon, authenticated
  using (exists (select 1 from public.projects p where p.id = project_id and p.publication = 'published'));
create policy "public reads active categories" on public.categories for select to anon, authenticated
  using (is_active);
create policy "public reads active category text" on public.category_translations for select to anon, authenticated
  using (exists (select 1 from public.categories c where c.id = category_id and c.is_active));
create policy "public reads active services" on public.services for select to anon, authenticated
  using (is_active);
create policy "public reads active service text" on public.service_translations for select to anon, authenticated
  using (exists (select 1 from public.services s where s.id = service_id and s.is_active));
create policy "public reads visible skills" on public.skills for select to anon, authenticated
  using (is_visible);
create policy "public reads approved testimonials" on public.testimonials for select to anon, authenticated
  using (is_visible);
create policy "public reads approved testimonial text" on public.testimonial_translations for select to anon, authenticated
  using (exists (select 1 from public.testimonials t where t.id = testimonial_id and t.is_visible));
create policy "public reads visible social links" on public.social_links for select to anon, authenticated
  using (is_visible and url <> '');
create policy "public reads site settings" on public.site_settings for select to anon, authenticated
  using (true);
create policy "public reads media in use" on public.media_library for select to anon, authenticated
  using (private.media_is_public(id));

-- ----------------------------------------------------------------- storage
-- Public buckets serve files by URL. Paths contain a random UUID and only the
-- owner can list, so files of draft projects are not discoverable.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('media', 'media', true, 10485760,
   array['image/jpeg','image/png','image/webp','image/avif','image/gif','image/x-icon','image/vnd.microsoft.icon']),
  ('documents', 'documents', true, 20971520, array['application/pdf'])
on conflict (id) do update set public = excluded.public,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy "owner lists files" on storage.objects for select to authenticated
  using (bucket_id in ('media', 'documents') and (select public.is_admin()));
create policy "owner uploads files" on storage.objects for insert to authenticated
  with check (bucket_id in ('media', 'documents') and (select public.is_admin()));
create policy "owner replaces files" on storage.objects for update to authenticated
  using (bucket_id in ('media', 'documents') and (select public.is_admin()))
  with check (bucket_id in ('media', 'documents') and (select public.is_admin()));
create policy "owner deletes files" on storage.objects for delete to authenticated
  using (bucket_id in ('media', 'documents') and (select public.is_admin()));
