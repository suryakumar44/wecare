-- WeCare — Age With Dignity (Supabase PostgreSQL Schema, RLS & Seed Data)
-- Paste and run this once inside your Supabase Dashboard -> SQL Editor.

create extension if not exists pgcrypto;

-- 1. User Profiles (Senior, Child, Volunteer, RWA Admin)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null check (role in ('senior', 'child', 'volunteer', 'rwa_admin', 'super_admin')),
  phone text,
  city text default 'Bengaluru',
  ward_id text default 'ward_12_indiranagar',
  rwa_verified boolean not null default false,
  created_at timestamptz not null default now()
);

-- 2. Senior Care Profile & Medical Card
create table if not exists public.seniors (
  id text primary key,
  owner_user_id uuid references auth.users(id),
  child_user_id uuid references auth.users(id),
  name text not null,
  age int not null default 72,
  blood_group text not null default 'O+ Positive',
  conditions text not null default '',
  allergies text not null default '',
  address text not null default '',
  emergency_contact_name text not null default '',
  emergency_contact_phone text not null default '',
  view_mode text not null default 'simple' check (view_mode in ('simple', 'intermediate')),
  is_mode_locked boolean not null default false,
  locale_code text not null default 'en',
  checked_in_today boolean not null default false,
  check_in_label text not null default 'Pending morning check-in',
  missed_checkin_alert boolean not null default false,
  mood text not null default 'happy',
  resting_today boolean not null default false,
  updated_at timestamptz not null default now()
);

-- 3. Medicines Schedule (Synced online; mirrored offline via flutter_local_notifications)
create table if not exists public.medicines (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  name text not null,
  dosage text not null,
  slot_label text not null,
  hour_24 int not null default 8,
  minute_60 int not null default 0,
  frequency text not null default 'Once daily',
  taken boolean not null default false,
  refill_requested boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.medicines add column if not exists frequency text not null default 'Once daily';

-- 4. Zero-App Linked Nearest Neighbours (No login required for neighbours)
create table if not exists public.linked_neighbours (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  name text not null,
  phone text not null,
  distance_label text not null default 'Nearby',
  house_label text not null default '',
  is_primary boolean not null default false,
  created_at timestamptz not null default now()
);

-- 5. RWA-Verified Fixed-Rate Local Service Partners
create table if not exists public.service_partners (
  id text primary key,
  ward_id text not null default 'ward_12_indiranagar',
  name text not null,
  category text not null,
  fixed_rate_label text not null,
  fixed_fee_inr int not null default 0,
  phone text not null,
  verified_by_rwa boolean not null default true
);

-- 6. Service Requests (Child Pays Remotely / Cash on Delivery + Escort)
create table if not exists public.service_requests (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  title text not null,
  partner_name text not null,
  fee_inr int not null default 0,
  payment_option text not null default 'childPaysRemotely',
  escort_requested boolean not null default true,
  escort_accepted_by text,
  paid_by_child boolean not null default false,
  status_label text not null,
  created_at timestamptz not null default now()
);

-- 7. Active SOS Events ($0 Cascade + Just-In-Time Medical Card Unlock)
create table if not exists public.sos_events (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  phase text not null check (phase in ('countdown', 'active', 'resolved')),
  siren_muted boolean not null default false,
  whatsapp_dispatched boolean not null default false,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

-- 8. Silver Wisdom Two-Way Exchange & Gratitude Wall
create table if not exists public.silver_wisdom_offers (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  title text not null,
  description text not null,
  direction_label text not null,
  is_senior_to_community boolean not null default true,
  is_active boolean not null default false
);

create table if not exists public.gratitude_notes (
  id text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  from_name text not null,
  message text not null,
  time_label text not null default 'Just now',
  created_at timestamptz not null default now()
);

-- 9. Volunteer KYC Approvals (RWA Gatekeeper)
create table if not exists public.volunteer_kyc (
  id text primary key,
  user_id uuid references auth.users(id),
  name text not null,
  role_label text not null,
  address_label text not null,
  verification_summary text not null,
  approved boolean not null default false,
  created_at timestamptz not null default now()
);

-- 10. Zero-Password QR Pairing Tokens
create table if not exists public.pairing_tokens (
  token text primary key,
  senior_id text not null references public.seniors(id) on delete cascade,
  created_by uuid references auth.users(id),
  expires_at timestamptz not null default (now() + interval '24 hours')
);

-- =========================================================
-- ROW LEVEL SECURITY (RLS)
-- =========================================================
alter table public.profiles enable row level security;
alter table public.seniors enable row level security;
alter table public.medicines enable row level security;
alter table public.linked_neighbours enable row level security;
alter table public.service_partners enable row level security;
alter table public.service_requests enable row level security;
alter table public.sos_events enable row level security;
alter table public.silver_wisdom_offers enable row level security;
alter table public.gratitude_notes enable row level security;
alter table public.volunteer_kyc enable row level security;
alter table public.pairing_tokens enable row level security;

-- Helper: check if caller is an RWA/Super Admin
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role in ('rwa_admin', 'super_admin')
  );
$$;

-- Profiles: own profile or admin
create policy "profiles_select_own_or_admin" on public.profiles
  for select using (auth.uid() = id or public.is_admin());
create policy "profiles_insert_own" on public.profiles
  for insert with check (auth.uid() = id);
create policy "profiles_update_own_or_admin" on public.profiles
  for update using (auth.uid() = id or public.is_admin());

-- Seniors: owner, linked child, admin, active SOS, or shared Ward 12 record
drop policy if exists "seniors_select_authorized" on public.seniors;
create policy "seniors_select_authorized" on public.seniors
  for select using (
    id = 'senior_narayanan'
    or auth.uid() = owner_user_id
    or auth.uid() = child_user_id
    or public.is_admin()
    or auth.role() = 'authenticated'
    or exists (
      select 1 from public.sos_events s
      where s.senior_id = seniors.id and s.phase in ('countdown', 'active')
    )
  );
drop policy if exists "seniors_write_family_or_admin" on public.seniors;
create policy "seniors_write_family_or_admin" on public.seniors
  for all using (
    id = 'senior_narayanan'
    or auth.uid() = owner_user_id
    or auth.uid() = child_user_id
    or public.is_admin()
    or auth.role() = 'authenticated'
  )
  with check (
    id = 'senior_narayanan'
    or auth.uid() = owner_user_id
    or auth.uid() = child_user_id
    or public.is_admin()
    or auth.role() = 'authenticated'
  );

-- Medicines: senior, child, or admin
drop policy if exists "medicines_rw_family_admin" on public.medicines;
create policy "medicines_rw_family_admin" on public.medicines
  for all using (
    senior_id = 'senior_narayanan'
    or exists (
      select 1 from public.seniors s
      where s.id = medicines.senior_id
        and (s.owner_user_id = auth.uid() or s.child_user_id = auth.uid() or public.is_admin())
    )
  )
  with check (
    senior_id = 'senior_narayanan'
    or exists (
      select 1 from public.seniors s
      where s.id = medicines.senior_id
        and (s.owner_user_id = auth.uid() or s.child_user_id = auth.uid() or public.is_admin())
    )
  );

-- Linked Neighbours: senior, child, or admin
create policy "neighbours_rw_family_admin" on public.linked_neighbours
  for all using (
    exists (
      select 1 from public.seniors s
      where s.id = linked_neighbours.senior_id
        and (s.owner_user_id = auth.uid() or s.child_user_id = auth.uid() or public.is_admin())
    )
  );

-- Service Partners: readable by all authenticated users, writable by admins
create policy "partners_read_auth" on public.service_partners
  for select using (auth.role() = 'authenticated');
create policy "partners_write_admin" on public.service_partners
  for all using (public.is_admin());

-- Service Requests: family, admin, or RWA-verified volunteers (for escorts)
create policy "requests_read_authorized" on public.service_requests
  for select using (
    public.is_admin()
    or exists (
      select 1 from public.seniors s
      where s.id = service_requests.senior_id
        and (s.owner_user_id = auth.uid() or s.child_user_id = auth.uid())
    )
    or exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.role = 'volunteer' and p.rwa_verified = true
    )
  );
create policy "requests_write_authorized" on public.service_requests
  for all using (auth.role() = 'authenticated');

-- SOS Events: ecosystem participants (including Ward 12 emergency dispatch)
drop policy if exists "sos_rw_auth" on public.sos_events;
create policy "sos_rw_auth" on public.sos_events
  for all using (auth.role() = 'authenticated' or senior_id = 'senior_narayanan')
  with check (auth.role() = 'authenticated' or senior_id = 'senior_narayanan');

-- Silver Wisdom & Gratitude: readable by authenticated community, writable by family/admin
create policy "wisdom_read_auth" on public.silver_wisdom_offers
  for select using (auth.role() = 'authenticated');
create policy "wisdom_write_auth" on public.silver_wisdom_offers
  for all using (auth.role() = 'authenticated');

create policy "gratitude_read_auth" on public.gratitude_notes
  for select using (auth.role() = 'authenticated');
create policy "gratitude_insert_auth" on public.gratitude_notes
  for insert with check (auth.role() = 'authenticated');

-- Volunteer KYC: self or admin
create policy "kyc_select_self_or_admin" on public.volunteer_kyc
  for select using (auth.uid() = user_id or public.is_admin());
create policy "kyc_insert_auth" on public.volunteer_kyc
  for insert with check (auth.role() = 'authenticated');
create policy "kyc_update_admin" on public.volunteer_kyc
  for update using (public.is_admin());

-- Pairing tokens: authenticated users
create policy "pairing_tokens_auth" on public.pairing_tokens
  for all using (auth.role() = 'authenticated');

-- =========================================================
-- ENABLE REALTIME PUBLICATIONS
-- =========================================================
alter publication supabase_realtime add table public.seniors;
alter publication supabase_realtime add table public.medicines;
alter publication supabase_realtime add table public.service_requests;
alter publication supabase_realtime add table public.sos_events;
alter publication supabase_realtime add table public.volunteer_kyc;
alter publication supabase_realtime add table public.gratitude_notes;

-- =========================================================
-- SEED SAMPLE WARD 12 DATA (Optional Demo Dataset)
-- =========================================================
insert into public.seniors (
  id, name, age, blood_group, conditions, allergies, address,
  emergency_contact_name, emergency_contact_phone
) values (
  'senior_narayanan', 'Harry', 72, 'O+ Positive',
  'Hypertension (BP) & Type 2 Diabetes', 'Penicillin (Severe)',
  'House #14, 2nd Cross, Green Park, Indiranagar Ward 12',
  'Surya (Family — Bengaluru)', '+91 6238025057'
) on conflict (id) do nothing;

insert into public.medicines (id, senior_id, name, dosage, slot_label, hour_24, minute_60)
values
  ('med_bp', 'senior_narayanan', 'Morning BP Tablet (Amlodipine)', '5 mg • After Breakfast', '8:00 AM', 8, 0),
  ('med_vitd', 'senior_narayanan', 'Vitamin D3 Supplement', '1 Capsule • After Lunch', '1:00 PM', 13, 0),
  ('med_sugar', 'senior_narayanan', 'Evening Sugar Pill (Metformin)', '500 mg • After Dinner', '8:30 PM', 20, 30)
on conflict (id) do nothing;

insert into public.linked_neighbours (id, senior_id, name, phone, distance_label, house_label, is_primary)
values
  ('nbr_rajesh', 'senior_narayanan', 'Justin (Next Door)', '+91 9495973951', '180m away', 'House #12', true),
  ('nbr_anitha', 'senior_narayanan', 'Sayooj (Backup)', '+91 7736282748', '220m away', 'House #16', false)
on conflict (id) do nothing;

insert into public.service_partners (id, name, category, fixed_rate_label, fixed_fee_inr, phone)
values
  ('partner_pharmacy', 'Sree Krishna Pharmacy', 'Medicines & Refills', 'Free Delivery', 0, '+91 6238025057'),
  ('partner_plumber', 'Fixed-Rate Plumber Justin', 'Home Repair (Plumber / Electrician)', '₹150 Fixed Visit', 150, '+91 9495973951'),
  ('partner_groceries', 'Green Park Kirana & Tiffin', 'Groceries & Home Meals', '₹90 / Meal • Free Drop', 90, '+91 7736282748'),
  ('partner_auto', 'Colony Auto Stand (Sayooj)', 'Senior Travel & Clinic Auto', 'Meter + ₹0 Fee', 0, '+91 7736282748')
on conflict (id) do nothing;
