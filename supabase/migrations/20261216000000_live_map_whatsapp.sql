alter table public.profiles
  add column if not exists vehicle_model text,
  add column if not exists is_online boolean not null default false;

alter table public.trip_requests
  add column if not exists requested_conductor_id uuid references public.profiles(id);

create table if not exists public.driver_locations (
  driver_id uuid primary key references public.profiles(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  accuracy_m integer,
  updated_at timestamptz not null default now()
);

create index if not exists driver_locations_updated_at_idx
  on public.driver_locations (updated_at desc);

alter table public.driver_locations enable row level security;
grant select, insert, update, delete on public.driver_locations to authenticated;
grant select on public.profiles to authenticated;
grant update (vehicle_model, is_online) on public.profiles to authenticated;

drop policy if exists "Approved app users view contacts" on public.profiles;
create policy "Approved app users view contacts"
on public.profiles for select
to authenticated
using (
  approved = true
  and role in ('pasajero', 'conductor', 'administrador')
);

drop policy if exists "Approved drivers read live locations" on public.driver_locations;
create policy "Approved drivers read live locations"
on public.driver_locations for select
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = driver_id
      and p.role = 'conductor'
      and p.approved = true
      and p.is_online = true
  )
  and updated_at > now() - interval '45 seconds'
);

drop policy if exists "Drivers publish their own location" on public.driver_locations;
create policy "Drivers publish their own location"
on public.driver_locations for insert
to authenticated
with check (
  driver_id = auth.uid()
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'conductor'
      and p.approved = true
      and p.is_online = true
  )
);

drop policy if exists "Drivers update their own location" on public.driver_locations;
create policy "Drivers update their own location"
on public.driver_locations for update
to authenticated
using (driver_id = auth.uid())
with check (
  driver_id = auth.uid()
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'conductor'
      and p.approved = true
      and p.is_online = true
  )
);

drop policy if exists "Drivers remove their own location" on public.driver_locations;
create policy "Drivers remove their own location"
on public.driver_locations for delete
to authenticated
using (driver_id = auth.uid());

drop policy if exists "Passengers create own requests" on public.trip_requests;
create policy "Passengers create own requests"
on public.trip_requests for insert
to authenticated
with check (
  passenger_id = auth.uid()
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'pasajero'
      and p.approved = true
  )
  and (
    requested_conductor_id is null
    or exists (
      select 1 from public.profiles driver
      where driver.id = requested_conductor_id
        and driver.role = 'conductor'
        and driver.approved = true
        and driver.is_online = true
    )
  )
);

drop policy if exists "Approved conductors read pending requests" on public.trip_requests;
create policy "Approved conductors read pending requests"
on public.trip_requests for select
to authenticated
using (
  status = 'pendiente'
  and (requested_conductor_id is null or requested_conductor_id = auth.uid())
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'conductor'
      and p.approved = true
  )
);

drop policy if exists "Approved conductors accept pending requests" on public.trip_requests;
create policy "Approved conductors accept pending requests"
on public.trip_requests for update
to authenticated
using (
  status = 'pendiente'
  and conductor_id is null
  and (requested_conductor_id is null or requested_conductor_id = auth.uid())
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'conductor'
      and p.approved = true
  )
)
with check (
  conductor_id = auth.uid()
  and status = 'en_camino'
  and (requested_conductor_id is null or requested_conductor_id = auth.uid())
);

drop policy if exists "Drivers read profile media for online vehicles" on storage.objects;
create policy "Drivers read profile media for online vehicles"
on storage.objects for select
to authenticated
using (
  bucket_id = 'ruta-rural-profiles'
  and (storage.foldername(name))[1] = 'profiles'
  and exists (
    select 1 from public.profiles p
    where p.id::text = (storage.foldername(name))[2]
      and p.role = 'conductor'
      and p.approved = true
      and p.is_online = true
  )
);
