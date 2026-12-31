-- =====================================================================
-- ManaLekka — Unified Supabase Setup (run once in SQL Editor)
-- =====================================================================
-- Creates tables, constraints, indexes, triggers, Row Level Security,
-- Realtime publication, email_registered() RPC, and private PDF report
-- storage bucket ('ledger-reports') for 7-day signed share links.
-- Safe to re-run (idempotent).
--
-- IMPORTANT: Run this in a fresh Supabase project (do NOT mix with the
-- legacy Next.js migrations 001-004).
-- =====================================================================

-- 1. Tables ------------------------------------------------------------
create table if not exists public.profiles (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  email text,
  business_name text not null default 'My Business',
  owner_name text not null default '',
  phone text not null default '',
  upi_id text not null default '',
  reminder_template text not null default '',
  updated_at timestamptz not null default now()
);

-- Upgrade guards if re-running on an older manalekka-app schema
alter table public.profiles add column if not exists reminder_template text not null default '';
alter table public.profiles add column if not exists updated_at timestamptz not null default now();

create table if not exists public.parties (
  id bigint primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  phone text not null default '',
  category text not null default 'Customer' check (category in ('Customer','Supplier','Friend','Family')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);

alter table public.parties add column if not exists created_at timestamptz not null default now();
alter table public.parties add column if not exists updated_at timestamptz not null default now();

create table if not exists public.transactions (
  id bigint primary key,
  user_id uuid not null default auth.uid(),
  party_id bigint not null,
  type text not null check (type in ('GAVE','GOT')),
  amount numeric(14,2) not null check (amount > 0),
  note text not null default '' check (char_length(note) <= 200),
  mode text not null default 'Cash' check (mode in ('Cash','UPI','Bank')),
  at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  -- Enforces that every transaction points only to a party owned by the same user
  foreign key (party_id, user_id) references public.parties(id, user_id) on delete cascade
);

alter table public.transactions add column if not exists created_at timestamptz not null default now();

create index if not exists transactions_idx on public.transactions (user_id, party_id, at);
create index if not exists parties_user_idx on public.parties (user_id);

-- 2. Triggers ----------------------------------------------------------
create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at = now();
  return new;
end $$;

drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch
  before update on public.profiles
  for each row execute function public.touch_updated_at();

drop trigger if exists parties_touch on public.parties;
create trigger parties_touch
  before update on public.parties
  for each row execute function public.touch_updated_at();

create or replace function public.new_account() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (user_id, email)
  values (new.id, new.email)
  on conflict (user_id) do nothing;
  return new;
end $$;

drop trigger if exists on_new_account on auth.users;
create trigger on_new_account
  after insert on auth.users
  for each row execute function public.new_account();

-- Backfill any existing auth.users rows that lack a profile
insert into public.profiles (user_id, email)
select id, email from auth.users
on conflict (user_id) do nothing;

-- 3. Row Level Security & Realtime ------------------------------------
do $$
declare t text;
begin
  foreach t in array array['profiles','parties','transactions'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists own_rows on public.%I', t);
    execute format(
      'create policy own_rows on public.%I for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
      t
    );
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- 4. Email lookup helper for login error UX ----------------------------
-- Security note: lets the login screen distinguish an unregistered email
-- ("Please create an account first.") from a wrong password
-- ("Invalid email or password."). Because it reveals whether an email is
-- registered, consider adding rate limiting or removing it before a
-- large public launch.
create or replace function public.email_registered(p_email text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from auth.users where lower(email) = lower(trim(p_email))
  )
$$;
revoke execute on function public.email_registered(text) from public;
grant execute on function public.email_registered(text) to anon, authenticated;

-- 5. Private Storage Bucket for PDF Statement Share Links --------------
-- Stores temporary PDF reports at <user_id>/<party_id>/report.pdf.
-- Private bucket + 7-day signed URLs; no file is publicly listed.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ledger-reports', 'ledger-reports', false, 5242880, array['application/pdf'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists own_ledger_reports on storage.objects;
create policy own_ledger_reports on storage.objects for all to authenticated
  using (
    bucket_id = 'ledger-reports'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'ledger-reports'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
