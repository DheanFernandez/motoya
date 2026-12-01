-- =====================================================================
-- MotoYa · HU-18 Viaje programado
-- Pegar TODO en Supabase > SQL Editor > New query > Run.
-- Se puede ejecutar más de una vez sin problema.
--
-- Qué hace:
--  * Nuevo estado 'programado' y columna programado_para en viajes.
--  * programar_viaje(): el pasajero deja un viaje para una hora
--    (mínimo 15 min, máximo 7 días adelante).
--  * Un reloj en el servidor (pg_cron, cada 15 s):
--      - 10 min antes de la hora lanza la búsqueda del conductor (HU-12),
--        aunque el pasajero tenga la app cerrada;
--      - si el conductor no responde en 25 s, pasa al siguiente
--        (antes esto solo lo hacía la app del pasajero);
--      - si no hubo conductor, reintenta (cada 15 s) hasta 5 min
--        después de la hora pedida. Luego queda en 'sin_conductor'.
-- =====================================================================

-- 1) Reloj automático (gratis en Supabase)
create extension if not exists pg_cron with schema pg_catalog;

-- 2) Columna y nuevo estado
alter table public.viajes add column if not exists programado_para timestamptz;

alter table public.viajes drop constraint if exists viajes_estado_check;
alter table public.viajes add constraint viajes_estado_check check (estado in
  ('programado','buscando','asignado','aceptado','llegue','en_curso',
   'finalizado','sin_conductor','cancelado'));

create index if not exists viajes_programado_idx
  on public.viajes (programado_para) where estado = 'programado';

-- 3) Pasajero: programar un viaje
create or replace function public.programar_viaje(
  p_origen_lat float8, p_origen_lng float8,
  p_destino_lat float8, p_destino_lng float8,
  p_programado_para timestamptz)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_km numeric;
begin
  if not exists (select 1 from public.perfiles where id = auth.uid() and rol = 'pasajero') then
    raise exception 'Solo los pasajeros pueden programar viajes';
  end if;
  -- 1 min de tolerancia por si el reloj del celular está algo adelantado
  if p_programado_para < now() + interval '14 minutes' then
    raise exception 'Programa el viaje con al menos 15 minutos de anticipación';
  end if;
  if p_programado_para > now() + interval '7 days' then
    raise exception 'Solo puedes programar hasta 7 días adelante';
  end if;
  if (select count(*) from public.viajes
       where pasajero_id = auth.uid() and estado = 'programado') >= 3 then
    raise exception 'Ya tienes 3 viajes programados. Cancela uno para programar otro';
  end if;
  if exists (select 1 from public.viajes
              where pasajero_id = auth.uid() and estado = 'programado'
                and abs(extract(epoch from (programado_para - p_programado_para))) < 30 * 60) then
    raise exception 'Ya tienes un viaje programado cerca de esa hora';
  end if;

  v_km := round((public.haversine_km(p_origen_lat, p_origen_lng, p_destino_lat, p_destino_lng) * 1.3)::numeric, 2);

  insert into public.viajes (pasajero_id, origen_lat, origen_lng, destino_lat, destino_lng,
                             distancia_km, tarifa, estado, programado_para)
  values (auth.uid(), p_origen_lat, p_origen_lng, p_destino_lat, p_destino_lng,
          v_km, public.calcular_tarifa(v_km), 'programado', p_programado_para)
  returning id into v_id;
  return v_id;
end $$;

-- 4) Cancelar ahora también sirve para viajes programados
create or replace function public.cancelar_viaje(p_viaje uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.viajes set estado = 'cancelado'
   where id = p_viaje and pasajero_id = auth.uid()
     and estado in ('programado','buscando','asignado','sin_conductor','aceptado','llegue');
end $$;

-- 5) Reloj del servidor: lo llama pg_cron cada 15 s (no la app)
create or replace function public.motoya_reloj()
returns void language plpgsql security definer set search_path = public as $$
declare
  r record;
begin
  -- a) Ofertas vencidas: el conductor no respondió en 25 s → siguiente conductor.
  --    (La app del pasajero lo hace a los 20 s si está abierta; esto cubre la app cerrada.)
  for r in select id, conductor_id from public.viajes
            where estado = 'asignado' and oferta_en <= now() - interval '25 seconds'
            for update skip locked loop
    begin
      insert into public.rechazos (viaje_id, conductor_id)
      values (r.id, r.conductor_id) on conflict do nothing;
      update public.viajes set estado = 'buscando' where id = r.id;
      perform public.asignar_conductor(r.id);
    exception when others then
      raise warning 'motoya_reloj oferta %: %', r.id, sqlerrm;
    end;
  end loop;

  -- b) Viajes programados: 10 min antes de la hora se busca conductor.
  for r in select id, pasajero_id, programado_para from public.viajes
            where estado = 'programado' and programado_para <= now() + interval '10 minutes'
            order by programado_para
            for update skip locked loop
    begin
      if exists (select 1 from public.viajes o
                  where o.pasajero_id = r.pasajero_id and o.id <> r.id
                    and o.estado in ('buscando','asignado','aceptado','llegue','en_curso')) then
        -- El pasajero está en otro viaje: esperamos; si ya pasó la hora, se da por perdido.
        if r.programado_para < now() - interval '5 minutes' then
          update public.viajes set estado = 'sin_conductor' where id = r.id;
        end if;
        continue;
      end if;
      -- creado_en pasa a ser el momento en que se pidió el mototaxi
      -- (así las métricas de espera e historial siguen siendo correctas).
      update public.viajes set estado = 'buscando', creado_en = now() where id = r.id;
      perform public.asignar_conductor(r.id);
    exception when others then
      raise warning 'motoya_reloj programado %: %', r.id, sqlerrm;
    end;
  end loop;

  -- c) Programados sin conductor: reintentar hasta 5 min después de la hora.
  for r in select id from public.viajes
            where estado = 'sin_conductor' and programado_para is not null
              and now() < programado_para + interval '5 minutes'
            for update skip locked loop
    begin
      update public.viajes set estado = 'buscando' where id = r.id;
      perform public.asignar_conductor(r.id);
    exception when others then
      raise warning 'motoya_reloj reintento %: %', r.id, sqlerrm;
    end;
  end loop;
end $$;

-- 6) Permisos
grant execute on function public.programar_viaje(float8, float8, float8, float8, timestamptz) to authenticated;
grant execute on function public.cancelar_viaje(uuid) to authenticated;
revoke execute on function public.motoya_reloj() from public, anon, authenticated;

-- 7) Programar el reloj (nombre fijo: si ya existía, se reemplaza)
select cron.unschedule(jobid) from cron.job where jobname = 'motoya-reloj';
select cron.schedule('motoya-reloj', '15 seconds', 'select public.motoya_reloj()');

-- Para revisar que corre:
--   select * from cron.job;
--   select status, return_message, start_time from cron.job_run_details order by start_time desc limit 10;
