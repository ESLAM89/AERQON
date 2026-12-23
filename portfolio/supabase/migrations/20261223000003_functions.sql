-- Transactional writes used by the dashboard. All but the rate limiter run as the
-- caller (security invoker), so row level security still decides what is allowed.

create function private.text_array(j jsonb) returns text[]
language sql immutable set search_path = '' as $$
  select coalesce(array_agg(value order by ord), '{}')
  from jsonb_array_elements_text(case when jsonb_typeof(j) = 'array' then j else '[]' end) with ordinality e(value, ord);
$$;

create function public.save_project(p jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  pid uuid := nullif(p ->> 'id', '')::uuid;
  loc public.locale_code;
  t   jsonb;
begin
  if pid is null then
    -- Always born as a draft; the requested state is applied once the text exists.
    insert into public.projects (slug, sort_order)
    values (p ->> 'slug', (select coalesce(max(sort_order), 0) + 1 from public.projects))
    returning id into pid;
  elsif not exists (select 1 from public.projects where id = pid) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;

  foreach loc in array enum_range(null::public.locale_code) loop
    t := coalesce(p -> 'translations' -> loc::text, '{}');
    insert into public.project_translations as x (project_id, locale, title, short_description, content, problem,
      solution, features, responsibilities, process, challenges, duration, seo_title, seo_description)
    values (pid, loc, coalesce(t ->> 'title', ''), coalesce(t ->> 'short_description', ''), coalesce(t -> 'content', '[]'),
      coalesce(t ->> 'problem', ''), coalesce(t ->> 'solution', ''), private.text_array(t -> 'features'),
      private.text_array(t -> 'responsibilities'), private.text_array(t -> 'process'), coalesce(t -> 'challenges', '[]'),
      coalesce(t ->> 'duration', ''), coalesce(t ->> 'seo_title', ''), coalesce(t ->> 'seo_description', ''))
    on conflict (project_id, locale) do update set
      title = excluded.title, short_description = excluded.short_description, content = excluded.content,
      problem = excluded.problem, solution = excluded.solution, features = excluded.features,
      responsibilities = excluded.responsibilities, process = excluded.process, challenges = excluded.challenges,
      duration = excluded.duration, seo_title = excluded.seo_title, seo_description = excluded.seo_description;
  end loop;

  delete from public.project_images where project_id = pid;
  insert into public.project_images (project_id, media_id, is_cover, alt_en, alt_ar, sort_order)
  select pid, (i ->> 'media_id')::uuid, coalesce((i ->> 'is_cover')::boolean, false),
         coalesce(i ->> 'alt_en', ''), coalesce(i ->> 'alt_ar', ''), ord
  from jsonb_array_elements(coalesce(p -> 'images', '[]')) with ordinality e(i, ord);

  update public.projects set
    slug            = p ->> 'slug',
    category_id     = nullif(p ->> 'category_id', '')::uuid,
    status          = (p ->> 'status')::public.project_status,
    publication     = (p ->> 'publication')::public.publication_status,
    is_featured     = coalesce((p ->> 'is_featured')::boolean, false),
    client_name     = nullif(p ->> 'client_name', ''),
    technologies    = private.text_array(p -> 'technologies'),
    live_url        = nullif(p ->> 'live_url', ''),
    google_play_url = nullif(p ->> 'google_play_url', ''),
    app_store_url   = nullif(p ->> 'app_store_url', ''),
    github_url      = nullif(p ->> 'github_url', '')
  where id = pid;
  return pid;
end $$;

create function public.duplicate_project(source uuid) returns uuid
language plpgsql set search_path = '' as $$
declare
  base text; candidate text; n int := 1; pid uuid;
begin
  select left(slug, 70) || '-copy' into base from public.projects where id = source;
  if base is null then raise exception 'not_found' using errcode = 'P0002'; end if;
  candidate := base;
  while exists (select 1 from public.projects where slug = candidate) loop
    n := n + 1;
    candidate := base || '-' || n;
  end loop;

  insert into public.projects (slug, category_id, status, client_name, technologies, live_url, google_play_url,
                               app_store_url, github_url, sort_order)
  select candidate, category_id, status, client_name, technologies, live_url, google_play_url, app_store_url, github_url,
         (select coalesce(max(sort_order), 0) + 1 from public.projects)
  from public.projects where id = source
  returning id into pid;

  insert into public.project_translations (project_id, locale, title, short_description, content, problem, solution,
    features, responsibilities, process, challenges, duration, seo_title, seo_description)
  select pid, locale,
    case when title = '' then '' else left(title, 110) || case locale when 'ar' then ' (نسخة)' else ' (copy)' end end,
    short_description, content, problem, solution, features, responsibilities, process, challenges, duration,
    seo_title, seo_description
  from public.project_translations where project_id = source;

  insert into public.project_images (project_id, media_id, is_cover, alt_en, alt_ar, sort_order)
  select pid, media_id, is_cover, alt_en, alt_ar, sort_order from public.project_images where project_id = source;
  return pid;
end $$;

create function public.save_category(p jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare cid uuid := nullif(p ->> 'id', '')::uuid;
begin
  if cid is null then
    insert into public.categories (slug, icon, is_active, sort_order)
    values (p ->> 'slug', p ->> 'icon', (p ->> 'is_active')::boolean,
            (select coalesce(max(sort_order), 0) + 1 from public.categories))
    returning id into cid;
  else
    update public.categories set slug = p ->> 'slug', icon = p ->> 'icon', is_active = (p ->> 'is_active')::boolean
    where id = cid;
    if not found then raise exception 'not_found' using errcode = 'P0002'; end if;
  end if;
  insert into public.category_translations (category_id, locale, name, description)
  select cid, key::public.locale_code, value ->> 'name', coalesce(value ->> 'description', '')
  from jsonb_each(p -> 'translations')
  on conflict (category_id, locale) do update set name = excluded.name, description = excluded.description;
  return cid;
end $$;

-- Refuses to orphan projects: pass another category to move them to first.
create function public.delete_category(target uuid, reassign_to uuid default null) returns void
language plpgsql set search_path = '' as $$
begin
  if reassign_to is not null and reassign_to <> target then
    update public.projects set category_id = reassign_to where category_id = target;
  end if;
  if exists (select 1 from public.projects where category_id = target) then
    raise exception 'category_in_use' using errcode = 'P0001';
  end if;
  delete from public.categories where id = target;
end $$;

create function public.save_service(p jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare sid uuid := nullif(p ->> 'id', '')::uuid;
begin
  if sid is null then
    insert into public.services (slug, icon, is_active, sort_order)
    values (p ->> 'slug', p ->> 'icon', (p ->> 'is_active')::boolean,
            (select coalesce(max(sort_order), 0) + 1 from public.services))
    returning id into sid;
  else
    update public.services set slug = p ->> 'slug', icon = p ->> 'icon', is_active = (p ->> 'is_active')::boolean
    where id = sid;
    if not found then raise exception 'not_found' using errcode = 'P0002'; end if;
  end if;
  insert into public.service_translations (service_id, locale, title, description, features, target_clients, cta_label)
  select sid, key::public.locale_code, value ->> 'title', coalesce(value ->> 'description', ''),
         private.text_array(value -> 'features'), coalesce(value ->> 'target_clients', ''), coalesce(value ->> 'cta_label', '')
  from jsonb_each(p -> 'translations')
  on conflict (service_id, locale) do update set title = excluded.title, description = excluded.description,
    features = excluded.features, target_clients = excluded.target_clients, cta_label = excluded.cta_label;
  return sid;
end $$;

create function public.save_testimonial(p jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare tid uuid := nullif(p ->> 'id', '')::uuid;
begin
  if tid is null then
    insert into public.testimonials (image_id, is_featured, is_visible, sort_order)
    values (nullif(p ->> 'image_id', '')::uuid, (p ->> 'is_featured')::boolean, (p ->> 'is_visible')::boolean,
            (select coalesce(max(sort_order), 0) + 1 from public.testimonials))
    returning id into tid;
  else
    update public.testimonials set image_id = nullif(p ->> 'image_id', '')::uuid,
      is_featured = (p ->> 'is_featured')::boolean, is_visible = (p ->> 'is_visible')::boolean
    where id = tid;
    if not found then raise exception 'not_found' using errcode = 'P0002'; end if;
  end if;
  insert into public.testimonial_translations (testimonial_id, locale, client_name, company, position, content)
  select tid, key::public.locale_code, value ->> 'client_name', coalesce(value ->> 'company', ''),
         coalesce(value ->> 'position', ''), value ->> 'content'
  from jsonb_each(p -> 'translations')
  on conflict (testimonial_id, locale) do update set client_name = excluded.client_name, company = excluded.company,
    position = excluded.position, content = excluded.content;
  return tid;
end $$;

create function public.reorder_items(target text, ids uuid[]) returns void
language plpgsql set search_path = '' as $$
begin
  if target not in ('projects', 'categories', 'services', 'skills', 'testimonials') then
    raise exception 'invalid_target' using errcode = 'P0001';
  end if;
  execute format('update public.%I t set sort_order = o.ord
                  from unnest($1) with ordinality o(id, ord) where t.id = o.id', target) using ids;
end $$;

-- Every number on the dashboard overview, counted from real rows.
create function public.dashboard_stats() returns jsonb
language sql stable set search_path = '' as $$
  with months as (
    select generate_series(date_trunc('month', now() at time zone 'UTC') - interval '11 months',
                           date_trunc('month', now() at time zone 'UTC'), interval '1 month') as m
  )
  select jsonb_build_object(
    'projects',  (select count(*) from public.projects),
    'published', (select count(*) from public.projects where publication = 'published'),
    'drafts',    (select count(*) from public.projects where publication = 'draft'),
    'inquiries', (select count(*) from public.inquiries),
    'unread',    (select count(*) from public.inquiries where not is_read),
    'services',  (select count(*) from public.services where is_active),
    'monthly_inquiries', (select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'), 'count',
        (select count(*) from public.inquiries i where date_trunc('month', i.created_at at time zone 'UTC') = m)) order by m) from months),
    'monthly_published', (select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'), 'count',
        (select count(*) from public.projects p where date_trunc('month', p.published_at at time zone 'UTC') = m)) order by m) from months),
    'by_status', (select jsonb_object_agg(s, (select count(*) from public.inquiries i where i.status = s))
                  from unnest(enum_range(null::public.inquiry_status)) s)
  );
$$;

-- Media files with a flag for whether anything references them.
create function public.media_in_use(ids uuid[]) returns setof uuid
language sql stable set search_path = '' as $$
  select m.id from public.media_library m
  where m.id = any (ids) and (
    exists (select 1 from public.project_images i where i.media_id = m.id)
    or exists (select 1 from public.skills s where s.logo_id = m.id)
    or exists (select 1 from public.testimonials t where t.image_id = m.id)
    or exists (select 1 from public.site_settings s
               where m.id in (s.logo_id, s.favicon_id, s.og_image_id, s.profile_image_id, s.cv_en_id, s.cv_ar_id)));
$$;

-- Atomic fixed-window counter shared by all server instances. Server only.
create function public.hit_rate_limit(p_bucket text, p_key text, p_max int, p_window_seconds int) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  w timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  n int;
begin
  insert into private.rate_limits as r (bucket, key, window_start) values (p_bucket, p_key, w)
  on conflict (bucket, key, window_start) do update set hits = r.hits + 1
  returning hits into n;
  delete from private.rate_limits where window_start < now() - interval '2 days';
  return n <= p_max;
end $$;

revoke all on all functions in schema public from public, anon;
revoke all on function public.hit_rate_limit(text, text, int, int), public.set_owner(text) from authenticated;
grant execute on function public.is_admin() to anon, authenticated, service_role;
grant execute on function
  public.save_project(jsonb), public.duplicate_project(uuid), public.save_category(jsonb),
  public.delete_category(uuid, uuid), public.save_service(jsonb), public.save_testimonial(jsonb),
  public.reorder_items(text, uuid[]), public.dashboard_stats(), public.media_in_use(uuid[])
to authenticated;
grant execute on function private.text_array(jsonb) to authenticated;
grant execute on function public.hit_rate_limit(text, text, int, int), public.set_owner(text) to service_role;
