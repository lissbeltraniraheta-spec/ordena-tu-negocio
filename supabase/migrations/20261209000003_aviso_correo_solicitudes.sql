-- Aviso por correo a la dueña cuando alguien pide la prueba de lotificadoras.
-- La página llama a /api/aviso-solicitud con el id de la solicitud recién creada.
-- Esta función entrega los datos UNA sola vez y solo si la solicitud tiene menos de 10 minutos,
-- así nadie puede usar el aviso para mandar correos repetidos.

alter table public.lotif_solicitudes add column if not exists avisada boolean not null default false;

create or replace function public.lotif_tomar_aviso(p_id uuid)
returns table (nombre text, lotificacion text, telefono text, tiene_cuenta boolean, email text, creado timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
  return query
  update public.lotif_solicitudes s set avisada = true
  where s.id = p_id and not s.avisada and s.creado > now() - interval '10 minutes'
  returning s.nombre, s.lotificacion, s.telefono, s.user_id is not null, s.email, s.creado;
end $$;

revoke all on function public.lotif_tomar_aviso(uuid) from public;
grant execute on function public.lotif_tomar_aviso(uuid) to anon, authenticated;
