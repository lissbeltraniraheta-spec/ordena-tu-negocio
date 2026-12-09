-- Solicitudes de prueba del sistema para lotificadoras.
-- Cualquiera puede pedir su prueba (con o sin cuenta); solo la administradora las ve y las activa.

create table if not exists public.lotif_solicitudes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid default auth.uid() references auth.users(id) on delete cascade,
  nombre text not null check (char_length(trim(nombre)) between 2 and 90),
  lotificacion text not null default '' check (char_length(lotificacion) <= 90),
  telefono text not null check (char_length(trim(telefono)) between 8 and 30),
  email text not null default '' check (char_length(email) <= 120),
  creado timestamptz not null default now(),
  atendida boolean not null default false
);
alter table public.lotif_solicitudes enable row level security;

create policy "cualquiera pide su prueba" on public.lotif_solicitudes for insert to anon, authenticated
  with check ((user_id is null or user_id = auth.uid()) and atendida = false);
create policy "cliente ve su solicitud, admin ve todas" on public.lotif_solicitudes for select to authenticated
  using (user_id = auth.uid() or public.lotif_es_admin());
create policy "admin atiende solicitudes" on public.lotif_solicitudes for update to authenticated
  using (public.lotif_es_admin()) with check (public.lotif_es_admin());

grant insert on public.lotif_solicitudes to anon;

-- Activar la prueba de alguien que ya tiene cuenta (pidió la prueba después de entrar).
create or replace function public.lotif_aprobar(p_sol uuid, p_dias int default 30)
returns void language plpgsql security definer set search_path = ''
as $$
declare s public.lotif_solicitudes; v_email text;
begin
  if not public.lotif_es_admin() then raise exception 'Solo la administradora puede activar pruebas'; end if;
  if p_dias is null or p_dias < 1 or p_dias > 365 then raise exception 'Los días deben ser entre 1 y 365'; end if;
  select * into s from public.lotif_solicitudes where id = p_sol;
  if not found then raise exception 'No se encontró la solicitud'; end if;
  if s.user_id is null then raise exception 'Esta persona no tiene cuenta: créele un usuario'; end if;
  select email into v_email from auth.users where id = s.user_id;
  insert into public.lotif_cuentas (user_id, nombre, usuario, vence)
  values (s.user_id, left(coalesce(nullif(trim(s.lotificacion),''), trim(s.nombre)), 90), left(v_email, 80),
          (now() at time zone 'America/El_Salvador')::date + p_dias)
  on conflict (user_id) do update set vence = excluded.vence;
  update public.lotif_solicitudes set atendida = true where id = p_sol;
end $$;

revoke all on function public.lotif_aprobar(uuid, int) from public, anon;
grant execute on function public.lotif_aprobar(uuid, int) to authenticated;
