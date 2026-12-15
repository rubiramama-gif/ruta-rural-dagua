create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  phone text not null default '',
  whatsapp text not null default '',
  role text not null default 'pasajero'
    check (role in ('pasajero', 'conductor', 'administrador')),
  approved boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.trip_requests (
  id uuid primary key default gen_random_uuid(),
  passenger_id uuid not null references public.profiles(id) on delete cascade,
  conductor_id uuid references public.profiles(id),
  origin_text text not null,
  destination_text text not null,
  status text not null default 'pendiente'
    check (status in ('pendiente', 'en_camino', 'finalizado', 'cancelado')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists phone text not null default '';
alter table public.profiles add column if not exists whatsapp text not null default '';
alter table public.profiles add column if not exists approved boolean not null default false;
alter table public.profiles add column if not exists updated_at timestamptz not null default now();
alter table public.trip_requests add column if not exists conductor_id uuid references public.profiles(id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists set_trip_requests_updated_at on public.trip_requests;
create trigger set_trip_requests_updated_at
before update on public.trip_requests
for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;
alter table public.trip_requests enable row level security;

drop policy if exists "Users read own profile" on public.profiles;
create policy "Users read own profile"
on public.profiles for select
to authenticated
using (id = auth.uid() or (auth.jwt() ->> 'email') = 'rubiramama@gmail.com');

drop policy if exists "Users insert own profile" on public.profiles;
create policy "Users insert own profile"
on public.profiles for insert
to authenticated
with check (id = auth.uid());

drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile"
on public.profiles for update
to authenticated
using (id = auth.uid() or (auth.jwt() ->> 'email') = 'rubiramama@gmail.com')
with check (id = auth.uid() or (auth.jwt() ->> 'email') = 'rubiramama@gmail.com');

drop policy if exists "Passengers manage own requests" on public.trip_requests;
create policy "Passengers manage own requests"
on public.trip_requests for all
to authenticated
using (
  passenger_id = auth.uid()
  or conductor_id = auth.uid()
  or (auth.jwt() ->> 'email') = 'rubiramama@gmail.com'
)
with check (
  passenger_id = auth.uid()
  or conductor_id = auth.uid()
  or (auth.jwt() ->> 'email') = 'rubiramama@gmail.com'
);

drop policy if exists "Approved conductors read pending requests" on public.trip_requests;
create policy "Approved conductors read pending requests"
on public.trip_requests for select
to authenticated
using (
  status = 'pendiente'
  and exists (
    select 1 from public.profiles
    where id = auth.uid()
      and role = 'conductor'
      and approved = true
  )
);

drop policy if exists "Approved conductors accept pending requests" on public.trip_requests;
create policy "Approved conductors accept pending requests"
on public.trip_requests for update
to authenticated
using (
  status = 'pendiente'
  and exists (
    select 1 from public.profiles
    where id = auth.uid()
      and role = 'conductor'
      and approved = true
  )
)
with check (conductor_id = auth.uid());
