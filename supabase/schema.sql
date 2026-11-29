-- Waiting Line: database setup for Supabase.
-- Run this whole file once in Supabase → SQL Editor → New query → Run.
-- Running it again is safe.

-- Staff: people who may call numbers and change settings.
create table if not exists public.staff (email text primary key);

-- Shared brand and announcement settings (one row).
create table if not exists public.config (
  id int primary key default 1 check (id = 1),
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
insert into public.config (id) values (1) on conflict do nothing;

-- Daily ticket counter.
create table if not exists public.counters (day date primary key, last int not null default 0);

-- Tickets: public, holds no personal data.
create table if not exists public.tickets (
  id bigint generated always as identity primary key,
  day date not null,
  n int not null,
  status text not null default 'waiting'
    check (status in ('waiting', 'called', 'done', 'noshow', 'removed', 'cancelled')),
  station text not null default '',
  called_by text not null default '',
  created_at timestamptz not null default now(),
  called_at timestamptz,
  done_at timestamptz,
  unique (day, n)
);
create index if not exists tickets_day_idx on public.tickets (day);

-- Customer names and cancel tokens: staff-only.
create table if not exists public.ticket_private (
  ticket_id bigint primary key references public.tickets (id) on delete cascade,
  name text not null default '',
  token uuid not null default gen_random_uuid()
);

-- Who counts as staff: a signed-in user whose email is in public.staff.
create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from staff where lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

-- Row-level security.
alter table public.staff enable row level security;
alter table public.config enable row level security;
alter table public.counters enable row level security;
alter table public.tickets enable row level security;
alter table public.ticket_private enable row level security;

drop policy if exists "anyone reads tickets" on public.tickets;
create policy "anyone reads tickets" on public.tickets for select using (true);
drop policy if exists "staff update tickets" on public.tickets;
create policy "staff update tickets" on public.tickets for update using (public.is_staff()) with check (public.is_staff());
drop policy if exists "staff delete tickets" on public.tickets;
create policy "staff delete tickets" on public.tickets for delete using (public.is_staff());

drop policy if exists "staff read names" on public.ticket_private;
create policy "staff read names" on public.ticket_private for select using (public.is_staff());

drop policy if exists "anyone reads config" on public.config;
create policy "anyone reads config" on public.config for select using (true);
drop policy if exists "staff update config" on public.config;
create policy "staff update config" on public.config for update using (public.is_staff()) with check (public.is_staff());

drop policy if exists "staff delete counters" on public.counters;
create policy "staff delete counters" on public.counters for delete using (public.is_staff());
-- public.staff has no policies: only the owner (SQL editor) can read or change it.

-- Take a number (anyone). Returns the ticket and a secret token for leaving the line.
create or replace function public.take_number(p_day date, p_name text default '')
returns table (ticket_id bigint, ticket_n int, ticket_token uuid)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare v_n int; v_id bigint; v_token uuid;
begin
  if p_day is null or p_day < current_date - 1 or p_day > current_date + 1 then
    raise exception 'invalid day';
  end if;
  insert into counters as c (day, last) values (p_day, 1)
    on conflict (day) do update set last = c.last + 1
    returning c.last into v_n;
  if v_n > 999 then raise exception 'too many tickets today'; end if;
  insert into tickets (day, n) values (p_day, v_n) returning id into v_id;
  insert into ticket_private (ticket_id, name) values (v_id, left(coalesce(btrim(p_name), ''), 40))
    returning token into v_token;
  return query select v_id, v_n, v_token;
end $$;

-- Leave the line (the customer who holds the token).
create or replace function public.cancel_ticket(p_id bigint, p_token uuid)
returns void language sql security definer set search_path = public as $$
  update tickets t set status = 'cancelled', done_at = now()
  from ticket_private p
  where p.ticket_id = t.id and t.id = p_id and p.token = p_token and t.status = 'waiting';
$$;

-- Call the next customer, or a chosen one (staff). Two staff can never get the same ticket.
create or replace function public.call_ticket(p_day date, p_station text, p_by text,
                                              p_id bigint default null, p_finish bigint default null)
returns setof public.tickets
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_staff() then raise exception 'not staff'; end if;
  if p_finish is not null then
    update tickets set status = 'done', done_at = now() where id = p_finish and status = 'called';
  end if;
  return query
    with picked as (
      update tickets set status = 'called', station = left(coalesce(p_station, ''), 24),
                         called_by = left(coalesce(p_by, ''), 64), called_at = now()
      where id = (select t.id from tickets t
                  where t.day = p_day and t.status = 'waiting' and (p_id is null or t.id = p_id)
                  order by t.n limit 1 for update skip locked)
      returning *)
    select * from picked;
end $$;

revoke all on function public.take_number(date, text) from public;
revoke all on function public.cancel_ticket(bigint, uuid) from public;
revoke all on function public.call_ticket(date, text, text, bigint, bigint) from public;
revoke all on function public.is_staff() from public;
grant execute on function public.take_number(date, text) to anon, authenticated;
grant execute on function public.cancel_ticket(bigint, uuid) to anon, authenticated;
grant execute on function public.call_ticket(date, text, text, bigint, bigint) to authenticated;
grant execute on function public.is_staff() to anon, authenticated;

-- Live updates for tickets and settings.
do $$ begin
  alter publication supabase_realtime add table public.tickets;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.config;
exception when duplicate_object then null; end $$;

-- ADD YOUR STAFF: replace the address below with each staff member's email,
-- then create the same users in Supabase → Authentication → Users → Add user.
-- insert into public.staff (email) values ('owner@your-business.com') on conflict do nothing;
