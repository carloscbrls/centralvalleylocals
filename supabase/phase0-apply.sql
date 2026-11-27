-- Central Valley Locals — Phase 0 apply script
-- ============================================================================
-- STATUS: READY TO APPLY — not yet applied.
-- The Supabase project this site points at (ref nktjzwwenmefadtavahn) lives
-- under a Supabase account the fleet's Management API token cannot see, and
-- on 2026-11-27 its API hostname did not resolve in public DNS (project
-- paused or removed). A person with access to the OWNING account must:
--
--   1. Open the project in the Supabase dashboard (unpause it if paused;
--      if it no longer exists, create a new project and afterwards update
--      SUPABASE_URL / the anon key in assets/js/supabase-client.js and
--      .env.example to the new project's values).
--   2. Run this entire file once in the SQL Editor. It is idempotent:
--      safe to run again.
--   3. Tell the fleet it is done — the site's /submit form is already wired
--      to this schema (assets/js/form-handler.js) and needs no code change.
--
-- What this creates: the tables the site code expects (matching
-- schema-simple.sql), the categories the /submit form actually offers,
-- and Row Level Security with a public INSERT policy that only accepts
-- PENDING businesses (is_active = false, is_featured = false) — a public
-- submission can never publish itself.
-- ============================================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Tables (mirrors schema-simple.sql)
-- ---------------------------------------------------------------------------
create table if not exists categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  description text,
  created_at timestamptz default now()
);

create table if not exists businesses (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references categories(id) on delete set null,
  name text not null,
  slug text not null unique,
  description text,
  phone text,
  email text,
  website text,
  address text,
  city text,
  state text default 'CA',
  zip_code text,
  logo_url text,
  is_featured boolean default false,
  is_active boolean default true,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table if not exists leads (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references businesses(id) on delete cascade,
  customer_name text not null,
  customer_email text,
  customer_phone text,
  message text,
  status text default 'new',
  created_at timestamptz default now()
);

create table if not exists reviews (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references businesses(id) on delete cascade,
  reviewer_name text not null,
  rating int check (rating >= 1 and rating <= 5),
  review_text text,
  is_approved boolean default false,
  created_at timestamptz default now()
);

create table if not exists partnerships (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references businesses(id) on delete cascade,
  partner_name text not null,
  partner_email text,
  message text,
  status text default 'pending',
  created_at timestamptz default now()
);

create table if not exists subscriptions (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references businesses(id) on delete cascade,
  plan_name text not null,
  stripe_customer_id text,
  stripe_subscription_id text,
  status text default 'active',
  starts_at timestamptz default now(),
  ends_at timestamptz
);

create table if not exists analytics (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references businesses(id) on delete cascade,
  event_type text not null,
  event_data jsonb,
  created_at timestamptz default now()
);

create table if not exists events (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  event_date timestamptz not null,
  location text,
  event_url text,
  created_at timestamptz default now()
);

create index if not exists idx_businesses_category_id on businesses(category_id);
create index if not exists idx_businesses_city on businesses(city);
create index if not exists idx_businesses_slug on businesses(slug);

-- ---------------------------------------------------------------------------
-- Categories the /submit form offers (form-handler.js looks these up by slug)
-- ---------------------------------------------------------------------------
insert into categories (name, slug, description) values
  ('Automotive', 'automotive', 'Auto repair, parts, and tools'),
  ('Dental', 'dental', 'Dentists and orthodontics'),
  ('HVAC', 'hvac', 'Heating and cooling'),
  ('Plumbing', 'plumbing', 'Plumbing services'),
  ('Electrical', 'electrical', 'Electricians'),
  ('Landscaping', 'landscaping', 'Landscaping and yard services'),
  ('General Contractor', 'contractor', 'General contractors'),
  ('Professional Services', 'professional', 'Business and professional services'),
  ('Retail', 'retail', 'Shops and retail'),
  ('Other', 'other', 'Everything else local')
on conflict (slug) do nothing;

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
alter table categories    enable row level security;
alter table businesses    enable row level security;
alter table leads         enable row level security;
alter table reviews       enable row level security;
alter table partnerships  enable row level security;
alter table subscriptions enable row level security;
alter table analytics     enable row level security;
alter table events        enable row level security;

-- Public reads: only what the public site displays
drop policy if exists "Public can read categories" on categories;
create policy "Public can read categories"
  on categories for select using (true);

drop policy if exists "Public can read active businesses" on businesses;
create policy "Public can read active businesses"
  on businesses for select using (is_active = true);

drop policy if exists "Public can read approved reviews" on reviews;
create policy "Public can read approved reviews"
  on reviews for select using (is_approved = true);

drop policy if exists "Public can read events" on events;
create policy "Public can read events"
  on events for select using (true);

-- Public inserts: forms only. The business policy is the Phase 0 keystone:
-- anyone may submit, but only as a PENDING listing (never active, never
-- featured). Approval = a person flipping is_active in the dashboard.
drop policy if exists "Anyone can submit a business for review" on businesses;
create policy "Anyone can submit a business for review"
  on businesses for insert
  with check (is_active = false and is_featured = false);

drop policy if exists "Anyone can submit leads" on leads;
create policy "Anyone can submit leads"
  on leads for insert with check (true);

drop policy if exists "Anyone can submit reviews" on reviews;
create policy "Anyone can submit reviews"
  on reviews for insert with check (is_approved = false);

drop policy if exists "Anyone can submit partnerships" on partnerships;
create policy "Anyone can submit partnerships"
  on partnerships for insert with check (true);

-- No public update/delete policies anywhere: moderation happens in the
-- dashboard with a privileged role, never through the anon key.
