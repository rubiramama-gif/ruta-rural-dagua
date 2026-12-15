create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  phone text not null default '',
  whatsapp text not null default '',
  role text not null default 'pasajero',
  approved boolean not null default false,
  avatar_path text,
  vehicle_image_path text,
  vehicle_plate text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists name text not null default '';
alter table public.profiles add column if not exists phone text not null default '';
alter table public.profiles add column if not exists whatsapp text not null default '';
alter table public.profiles add column if not exists role text not null default 'pasajero';
alter table public.profiles add column if not exists approved boolean not null default false;
alter table public.profiles add column if not exists avatar_path text;
alter table public.profiles add column if not exists vehicle_image_path text;
alter table public.profiles add column if not exists vehicle_plate text;
alter table public.profiles add column if not exists created_at timestamptz not null default now();
alter table public.profiles add column if not exists updated_at timestamptz not null default now();

do $$
declare
  constraint_row record;
begin
  for constraint_row in
    select conname
    from pg_constraint
    where conrelid = 'public.profiles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%role%'
  loop
    execute format('alter table public.profiles drop constraint %I', constraint_row.conname);
  end loop;
end;
$$;

alter table public.profiles
  add constraint profiles_role_check
  check (role in ('pasajero', 'conductor', 'administrador'));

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

alter table public.trip_requests add column if not exists conductor_id uuid references public.profiles(id);
alter table public.trip_requests add column if not exists updated_at timestamptz not null default now();

create table if not exists public.home_gallery (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  object_path text,
  data_url text,
  media_type text not null check (media_type like 'image/%' or media_type = 'application/pdf'),
  selected boolean not null default false,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

alter table public.home_gallery add column if not exists data_url text;
alter table public.home_gallery alter column object_path drop not null;

update public.home_gallery
set selected = false
where selected
  and id <> (
    select id from public.home_gallery
    where selected
    order by created_at desc
    limit 1
  );
create unique index if not exists home_gallery_one_featured
  on public.home_gallery (selected)
  where selected;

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

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  assigned_role text;
begin
  if lower(new.email) = 'rubiramama@gmail.com' then
    assigned_role := 'administrador';
  elsif new.raw_user_meta_data ->> 'role' = 'conductor' then
    assigned_role := 'conductor';
  else
    assigned_role := 'pasajero';
  end if;

  insert into public.profiles (id, name, role, approved)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'name', ''),
    assigned_role,
    assigned_role = 'administrador'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

update public.profiles p
set role = 'administrador', approved = true
from auth.users u
where p.id = u.id
  and lower(u.email) = 'rubiramama@gmail.com';

create or replace function public.enforce_profile_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  account_email text;
  account_role text;
begin
  select lower(email), raw_user_meta_data ->> 'role'
  into account_email, account_role
  from auth.users
  where id = new.id;

  if account_email = 'rubiramama@gmail.com' then
    new.role := 'administrador';
    new.approved := true;
  elsif tg_op = 'INSERT' then
    new.role := case when account_role = 'conductor' then 'conductor' else 'pasajero' end;
    new.approved := false;
  elsif (new.role is distinct from old.role or new.approved is distinct from old.approved)
    and lower(coalesce(auth.jwt() ->> 'email', '')) <> 'rubiramama@gmail.com' then
    raise exception 'El rol y la aprobación solo pueden cambiarse desde la administración';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_profile_role on public.profiles;
create trigger enforce_profile_role
before insert or update on public.profiles
for each row execute function public.enforce_profile_role();

create or replace function public.admin_set_profile_approval(
  target_profile_id uuid,
  is_approved boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'administrador'
      and p.approved = true
  ) then
    raise exception 'Solo el administrador puede aprobar perfiles';
  end if;

  update public.profiles
  set approved = is_approved
  where id = target_profile_id;
end;
$$;

create or replace function public.set_featured_gallery_item(target_item_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'administrador'
      and p.approved = true
  ) then
    raise exception 'Solo el administrador puede publicar archivos';
  end if;

  update public.home_gallery set selected = false where selected;
  update public.home_gallery set selected = true where id = target_item_id;
  if not found then
    raise exception 'No se encontró el archivo seleccionado';
  end if;
end;
$$;

revoke all on function public.admin_set_profile_approval(uuid, boolean) from public;
grant execute on function public.admin_set_profile_approval(uuid, boolean) to authenticated;
revoke all on function public.set_featured_gallery_item(uuid) from public;
grant execute on function public.set_featured_gallery_item(uuid) to authenticated;

create or replace function public.is_gallery_admin()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com' then
    return true;
  end if;

  return exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'administrador'
      and p.approved = true
  );
end;
$$;

revoke all on function public.is_gallery_admin() from public;
grant execute on function public.is_gallery_admin() to authenticated;

alter table public.profiles enable row level security;
alter table public.trip_requests enable row level security;
alter table public.home_gallery enable row level security;

-- Embedded gallery files are stored directly in the table. RLS remains
-- disabled here because the app and RPC publish/feature checks control access.
alter table public.home_gallery disable row level security;
grant select, insert, update, delete on public.home_gallery to anon, authenticated;

grant select on public.home_gallery to anon, authenticated;
grant insert, update, delete on public.home_gallery to authenticated;

drop policy if exists "Users read own profile" on public.profiles;
drop policy if exists "Users insert own profile" on public.profiles;
drop policy if exists "Users update own profile" on public.profiles;
create policy "Users read own profile"
on public.profiles for select
to authenticated
using (id = auth.uid() or lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com');

create policy "Users insert own profile"
on public.profiles for insert
to authenticated
with check (id = auth.uid());

create policy "Users update own profile"
on public.profiles for update
to authenticated
using (id = auth.uid() or lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com')
with check (id = auth.uid() or lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com');

revoke update on public.profiles from authenticated;
grant update (name, phone, whatsapp, avatar_path, vehicle_image_path, vehicle_plate)
on public.profiles to authenticated;

drop policy if exists "Passengers manage own requests" on public.trip_requests;
drop policy if exists "Passengers read own requests" on public.trip_requests;
drop policy if exists "Passengers create own requests" on public.trip_requests;
drop policy if exists "Approved conductors read pending requests" on public.trip_requests;
drop policy if exists "Approved conductors accept pending requests" on public.trip_requests;
drop policy if exists "Admin manages requests" on public.trip_requests;
create policy "Passengers read own requests"
on public.trip_requests for select
to authenticated
using (
  passenger_id = auth.uid()
  or conductor_id = auth.uid()
  or lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com'
);

create policy "Passengers create own requests"
on public.trip_requests for insert
to authenticated
with check (
  passenger_id = auth.uid()
  and exists (
    select 1 from public.profiles
    where id = auth.uid()
      and role = 'pasajero'
      and approved = true
  )
);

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

create policy "Approved conductors accept pending requests"
on public.trip_requests for update
to authenticated
using (
  status = 'pendiente'
  and conductor_id is null
  and exists (
    select 1 from public.profiles
    where id = auth.uid()
      and role = 'conductor'
      and approved = true
  )
)
with check (conductor_id = auth.uid() and status = 'en_camino');

create policy "Admin manages requests"
on public.trip_requests for all
to authenticated
using (lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com')
with check (lower(coalesce(auth.jwt() ->> 'email', '')) = 'rubiramama@gmail.com');

drop policy if exists "Public reads featured gallery" on public.home_gallery;
drop policy if exists "Admin manages gallery" on public.home_gallery;
drop policy if exists "Admin updates gallery" on public.home_gallery;
drop policy if exists "Admin deletes gallery" on public.home_gallery;
drop policy if exists "Admin inserts gallery items" on public.home_gallery;
create policy "Public reads featured gallery"
on public.home_gallery for select
to anon, authenticated
using (
  selected
  or exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'administrador'
      and p.approved = true
  )
);

create policy "Admin updates gallery"
on public.home_gallery for update
to authenticated
using (public.is_gallery_admin())
with check (public.is_gallery_admin());

create policy "Admin deletes gallery"
on public.home_gallery for delete
to authenticated
using (public.is_gallery_admin());

create policy "Admin inserts gallery items"
on public.home_gallery for insert
to authenticated
with check (
  created_by = auth.uid()
  and public.is_gallery_admin()
);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ruta-rural-profiles',
  'ruta-rural-profiles',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ruta-rural-gallery',
  'ruta-rural-gallery',
  true,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'application/pdf']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users read their own profile media" on storage.objects;
create policy "Users read their own profile media"
on storage.objects for select
to authenticated
using (
  bucket_id = 'ruta-rural-profiles'
  and (storage.foldername(name))[1] = 'profiles'
  and (
    (storage.foldername(name))[2] = auth.uid()::text
    or exists (
      select 1 from public.profiles p
      where p.id = auth.uid()
        and p.role = 'administrador'
        and p.approved = true
    )
  )
);

drop policy if exists "Users upload their own profile media" on storage.objects;
create policy "Users upload their own profile media"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'ruta-rural-profiles'
  and (storage.foldername(name))[1] = 'profiles'
  and (storage.foldername(name))[2] = auth.uid()::text
);

drop policy if exists "Users update their own profile media" on storage.objects;
create policy "Users update their own profile media"
on storage.objects for update
to authenticated
using (
  bucket_id = 'ruta-rural-profiles'
  and (storage.foldername(name))[1] = 'profiles'
  and (storage.foldername(name))[2] = auth.uid()::text
)
with check (
  bucket_id = 'ruta-rural-profiles'
  and (storage.foldername(name))[1] = 'profiles'
  and (storage.foldername(name))[2] = auth.uid()::text
);

drop policy if exists "Admin uploads gallery media" on storage.objects;
create policy "Admin uploads gallery media"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'ruta-rural-gallery'
  and (storage.foldername(name))[1] = 'gallery'
  and auth.uid() is not null
);
