-- Portfolio & CMS: tables, constraints, indexes, triggers.

create schema if not exists private;

create type public.locale_code        as enum ('en', 'ar');
create type public.publication_status as enum ('draft', 'published', 'archived');
create type public.project_status     as enum ('concept', 'in_development', 'completed', 'live', 'on_hold');
create type public.skill_category     as enum ('mobile', 'backend', 'apis', 'tools', 'design');
create type public.inquiry_status     as enum ('new', 'contacted', 'meeting_scheduled', 'proposal_sent', 'negotiation', 'won', 'lost');
create type public.availability       as enum ('available', 'limited', 'unavailable');

-- ---------------------------------------------------------------- identity
-- The single owner. Lives in a schema the API does not expose, so no client
-- (not even a signed-in one) can read or write it. `singleton` caps it at one row.
create table private.owner (
  singleton  boolean primary key default true check (singleton),
  user_id    uuid not null unique references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- Display details only. Deliberately holds no role: editing it grants nothing.
create table public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  full_name  text not null default '' check (char_length(full_name) <= 120),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------------- media
create table public.media_library (
  id          uuid primary key default gen_random_uuid(),
  bucket      text not null check (bucket in ('media', 'documents')),
  path        text not null,
  file_name   text not null check (char_length(file_name) between 1 and 200),
  mime_type   text not null,
  size_bytes  bigint not null check (size_bytes > 0),
  width       integer check (width > 0),
  height      integer check (height > 0),
  folder      text not null default 'general' check (folder in ('general', 'projects', 'brand', 'profile', 'testimonials', 'documents')),
  uploaded_by uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (bucket, path)
);
create index media_library_created_idx on public.media_library (created_at desc);
create index media_library_folder_idx  on public.media_library (folder);

-- -------------------------------------------------------------- categories
create table public.categories (
  id         uuid primary key default gen_random_uuid(),
  slug       text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  icon       text not null default 'folder',
  sort_order integer not null default 0,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.category_translations (
  category_id uuid not null references public.categories (id) on delete cascade,
  locale      public.locale_code not null,
  name        text not null check (char_length(name) between 1 and 80),
  description text not null default '',
  updated_at  timestamptz not null default now(),
  primary key (category_id, locale)
);

-- ---------------------------------------------------------------- projects
create table public.projects (
  id              uuid primary key default gen_random_uuid(),
  slug            text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 80),
  category_id     uuid references public.categories (id) on delete restrict,
  status          public.project_status not null default 'in_development',
  publication     public.publication_status not null default 'draft',
  is_featured     boolean not null default false,
  sort_order      integer not null default 0,
  client_name     text check (char_length(client_name) <= 120),
  technologies    text[] not null default '{}',
  live_url        text check (live_url ~ '^https?://'),
  google_play_url text check (google_play_url ~ '^https?://'),
  app_store_url   text check (app_store_url ~ '^https?://'),
  github_url      text check (github_url ~ '^https?://'),
  published_at    timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index projects_public_idx       on public.projects (publication, sort_order);
create index projects_category_idx     on public.projects (category_id);
create index projects_technologies_idx on public.projects using gin (technologies);

create table public.project_translations (
  project_id        uuid not null references public.projects (id) on delete cascade,
  locale            public.locale_code not null,
  title             text not null default '' check (char_length(title) <= 120),
  short_description text not null default '' check (char_length(short_description) <= 300),
  -- Structured rich text: [{ type: heading|paragraph|list|quote, text | items }]
  content           jsonb not null default '[]' check (jsonb_typeof(content) = 'array'),
  problem           text not null default '',
  solution          text not null default '',
  features          text[] not null default '{}',
  responsibilities  text[] not null default '{}',
  process           text[] not null default '{}',
  -- [{ challenge, solution }]
  challenges        jsonb not null default '[]' check (jsonb_typeof(challenges) = 'array'),
  duration          text not null default '' check (char_length(duration) <= 80),
  seo_title         text not null default '' check (char_length(seo_title) <= 120),
  seo_description   text not null default '' check (char_length(seo_description) <= 320),
  updated_at        timestamptz not null default now(),
  primary key (project_id, locale)
);

create table public.project_images (
  id         uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects (id) on delete cascade,
  media_id   uuid not null references public.media_library (id) on delete restrict,
  is_cover   boolean not null default false,
  alt_en     text not null default '' check (char_length(alt_en) <= 200),
  alt_ar     text not null default '' check (char_length(alt_ar) <= 200),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (project_id, media_id)
);
create unique index project_images_one_cover_idx on public.project_images (project_id) where is_cover;
create index project_images_media_idx on public.project_images (media_id);

-- ---------------------------------------------------------------- services
create table public.services (
  id         uuid primary key default gen_random_uuid(),
  slug       text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  icon       text not null default 'code',
  sort_order integer not null default 0,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.service_translations (
  service_id     uuid not null references public.services (id) on delete cascade,
  locale         public.locale_code not null,
  title          text not null check (char_length(title) between 1 and 120),
  description    text not null default '',
  features       text[] not null default '{}',
  target_clients text not null default '',
  cta_label      text not null default '' check (char_length(cta_label) <= 60),
  updated_at     timestamptz not null default now(),
  primary key (service_id, locale)
);

-- ------------------------------------------------------------------ skills
create table public.skills (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(name) between 1 and 60),
  name_ar    text not null default '' check (char_length(name_ar) <= 60),
  icon       text not null default 'code',
  logo_id    uuid references public.media_library (id) on delete restrict,
  category   public.skill_category not null,
  sort_order integer not null default 0,
  is_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (category, name)
);
create index skills_logo_idx on public.skills (logo_id);

-- --------------------------------------------------------------- inquiries
create table public.inquiries (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(name) between 2 and 120),
  company      text not null default '' check (char_length(company) <= 160),
  email        text not null check (char_length(email) <= 254),
  phone        text not null default '' check (char_length(phone) <= 30),
  country      text not null check (country ~ '^[A-Z]{2}$'),
  project_type text not null check (char_length(project_type) <= 40),
  budget       text not null check (char_length(budget) <= 40),
  message      text not null check (char_length(message) between 10 and 5000),
  locale       public.locale_code not null,
  status       public.inquiry_status not null default 'new',
  is_read      boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create index inquiries_created_idx on public.inquiries (created_at desc);
create index inquiries_status_idx  on public.inquiries (status, created_at desc);
create index inquiries_unread_idx  on public.inquiries (created_at desc) where not is_read;

create table public.inquiry_notes (
  id         uuid primary key default gen_random_uuid(),
  inquiry_id uuid not null references public.inquiries (id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 4000),
  author_id  uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index inquiry_notes_inquiry_idx on public.inquiry_notes (inquiry_id, created_at desc);

-- ------------------------------------------------------------ testimonials
create table public.testimonials (
  id          uuid primary key default gen_random_uuid(),
  image_id    uuid references public.media_library (id) on delete restrict,
  is_featured boolean not null default false,
  is_visible  boolean not null default false,  -- nothing appears until the owner approves it
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index testimonials_image_idx on public.testimonials (image_id);
create table public.testimonial_translations (
  testimonial_id uuid not null references public.testimonials (id) on delete cascade,
  locale         public.locale_code not null,
  client_name    text not null check (char_length(client_name) between 1 and 120),
  company        text not null default '' check (char_length(company) <= 160),
  position       text not null default '' check (char_length(position) <= 120),
  content        text not null check (char_length(content) between 1 and 2000),
  updated_at     timestamptz not null default now(),
  primary key (testimonial_id, locale)
);

-- ------------------------------------------------------------ social links
create table public.social_links (
  id         uuid primary key default gen_random_uuid(),
  platform   text not null unique check (platform in ('linkedin', 'github', 'facebook', 'instagram', 'website')),
  url        text not null default '' check (url = '' or url ~ '^https://'),
  is_visible boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------- site settings
-- Exactly one row. Typed columns for anything the code branches on; `content`
-- holds free editorial text per locale: { "en": {...}, "ar": {...} }.
create table public.site_settings (
  id                   boolean primary key default true check (id),
  default_locale       public.locale_code not null default 'en',
  enabled_locales      public.locale_code[] not null default '{en,ar}' check (cardinality(enabled_locales) > 0),
  primary_color        text not null default '#10243D' check (primary_color ~ '^#[0-9A-Fa-f]{6}$'),
  secondary_color      text not null default '#2563EB' check (secondary_color ~ '^#[0-9A-Fa-f]{6}$'),
  accent_color         text not null default '#38BDF8' check (accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  logo_id              uuid references public.media_library (id) on delete restrict,
  favicon_id           uuid references public.media_library (id) on delete restrict,
  og_image_id          uuid references public.media_library (id) on delete restrict,
  profile_image_id     uuid references public.media_library (id) on delete restrict,
  cv_en_id             uuid references public.media_library (id) on delete restrict,
  cv_ar_id             uuid references public.media_library (id) on delete restrict,
  contact_email        text not null default '' check (char_length(contact_email) <= 254),
  whatsapp_number      text not null default '' check (whatsapp_number = '' or whatsapp_number ~ '^[1-9][0-9]{7,14}$'),
  contact_form_enabled boolean not null default true,
  availability         public.availability not null default 'available',
  maintenance_mode     boolean not null default false,
  ga_id                text not null default '' check (ga_id = '' or ga_id ~ '^G-[A-Z0-9]{4,20}$'),
  content              jsonb not null default '{"en":{},"ar":{}}' check (content ? 'en' and content ? 'ar'),
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  check (default_locale = any (enabled_locales))
);
insert into public.site_settings default values;

-- ------------------------------------------------------------- rate limits
create table private.rate_limits (
  bucket       text not null,
  key          text not null,
  window_start timestamptz not null,
  hits         integer not null default 1,
  primary key (bucket, key, window_start)
);

-- ---------------------------------------------------------------- triggers
create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','media_library','categories','category_translations','projects','project_translations',
    'project_images','services','service_translations','skills','inquiries','inquiry_notes','testimonials',
    'testimonial_translations','social_links','site_settings'
  ] loop
    execute format('create trigger touch_updated_at before update on public.%I for each row execute function private.touch_updated_at()', t);
  end loop;
end $$;

-- A project goes live only when both languages have a title and a summary, so a
-- visitor never meets a half-translated card. Stamps the first publication date.
create function private.guard_publication() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.publication = 'published' then
    if (select count(*) from public.project_translations t
        where t.project_id = new.id and btrim(t.title) <> '' and btrim(t.short_description) <> '') < 2 then
      raise exception 'publish_incomplete' using errcode = 'P0001';
    end if;
    if new.published_at is null then
      new.published_at := now();
    end if;
  end if;
  return new;
end $$;
create trigger guard_publication before insert or update of publication on public.projects
  for each row execute function private.guard_publication();
