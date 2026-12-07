-- Prueba gratis del sistema para lotificadoras (/demo-lotes).
-- La dueña (admin) crea un usuario por cliente con 30 días de prueba.
-- Cada cliente solo ve y guarda sus propios datos, y solo mientras su prueba esté vigente.

create table if not exists public.lotif_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.lotif_admins enable row level security;
create policy "admin ve su fila" on public.lotif_admins for select to authenticated using (user_id = auth.uid());

create or replace function public.lotif_es_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.lotif_admins a where a.user_id = auth.uid()) $$;

create table if not exists public.lotif_cuentas (
  user_id uuid primary key references auth.users(id) on delete cascade,
  nombre text not null check (char_length(nombre) between 1 and 90),
  usuario text not null unique check (char_length(usuario) between 3 and 80),
  creado timestamptz not null default now(),
  vence date not null
);
alter table public.lotif_cuentas enable row level security;
create policy "cliente ve su cuenta, admin ve todas" on public.lotif_cuentas for select to authenticated
  using (user_id = auth.uid() or public.lotif_es_admin());
create policy "admin cambia cuentas" on public.lotif_cuentas for update to authenticated
  using (public.lotif_es_admin()) with check (public.lotif_es_admin());

create or replace function public.lotif_activo()
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.lotif_es_admin() or exists (
    select 1 from public.lotif_cuentas c
    where c.user_id = auth.uid() and c.vence >= (now() at time zone 'America/El_Salvador')::date)
$$;

create table if not exists public.lotif_datos (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  datos jsonb not null default '{}'::jsonb check (pg_column_size(datos) < 3000000),
  actualizado timestamptz not null default now()
);
alter table public.lotif_datos enable row level security;
create policy "cliente lee sus datos" on public.lotif_datos for select to authenticated
  using (user_id = auth.uid() and public.lotif_activo());
create policy "cliente crea sus datos" on public.lotif_datos for insert to authenticated
  with check (user_id = auth.uid() and public.lotif_activo());
create policy "cliente cambia sus datos" on public.lotif_datos for update to authenticated
  using (user_id = auth.uid() and public.lotif_activo())
  with check (user_id = auth.uid() and public.lotif_activo());

-- Crear un usuario de prueba (solo la admin). Usuario sin @ → correo interno que no recibe mensajes.
create or replace function public.lotif_crear_cliente(p_usuario text, p_clave text, p_nombre text, p_dias int default 30)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid := gen_random_uuid();
  v_user text := lower(trim(p_usuario));
  v_email text;
begin
  if not public.lotif_es_admin() then raise exception 'Solo la administradora puede crear usuarios'; end if;
  if v_user !~ '^[a-z0-9._-]{3,30}$' then raise exception 'El usuario debe tener de 3 a 30 letras o números, sin espacios'; end if;
  if char_length(coalesce(p_clave,'')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  if coalesce(trim(p_nombre),'') = '' then raise exception 'Escriba el nombre del cliente'; end if;
  if p_dias is null or p_dias < 1 or p_dias > 365 then raise exception 'Los días deben ser entre 1 y 365'; end if;
  v_email := v_user || '@prueba-lotes.ordenatunegocio.app';
  if exists (select 1 from auth.users u where lower(u.email) = v_email) then raise exception 'Ese usuario ya existe. Escoja otro'; end if;

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
    extensions.crypt(p_clave, extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('nombre', trim(p_nombre), 'prueba_lotes', true), now(), now(),
    '', '', '', '', '', '', '', '');

  insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (v_id::text, v_id, jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true),
    'email', now(), now(), now());

  insert into public.lotif_cuentas (user_id, nombre, usuario, vence)
  values (v_id, trim(p_nombre), v_user, (now() at time zone 'America/El_Salvador')::date + p_dias);
  return v_id;
end $$;

-- Cambiar la contraseña de un cliente de prueba (solo la admin, solo usuarios de prueba).
create or replace function public.lotif_cambiar_clave(p_user uuid, p_clave text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.lotif_es_admin() then raise exception 'Solo la administradora puede cambiar contraseñas'; end if;
  if char_length(coalesce(p_clave,'')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  if not exists (select 1 from public.lotif_cuentas c join auth.users u on u.id = c.user_id
                 where c.user_id = p_user and u.email like '%@prueba-lotes.ordenatunegocio.app') then
    raise exception 'Ese usuario no es de prueba';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_clave, extensions.gen_salt('bf')), updated_at = now()
  where id = p_user;
end $$;

revoke all on function public.lotif_es_admin(), public.lotif_activo(),
  public.lotif_crear_cliente(text, text, text, int), public.lotif_cambiar_clave(uuid, text) from public, anon;
grant execute on function public.lotif_es_admin(), public.lotif_activo(),
  public.lotif_crear_cliente(text, text, text, int), public.lotif_cambiar_clave(uuid, text) to authenticated;
