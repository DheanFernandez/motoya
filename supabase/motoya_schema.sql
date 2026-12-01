-- =====================================================================
-- MotoYa PMV · Script completo de base de datos para Supabase
-- Pegar TODO en: Supabase > SQL Editor > New query > Run
-- Se puede volver a ejecutar: borra y recrea las tablas y funciones.
-- =====================================================================

-- ---------- Limpieza (permite re-ejecutar el script) ----------
drop trigger if exists on_auth_user_created on auth.users;
drop table if exists public.calificaciones cascade;
drop table if exists public.rechazos cascade;
drop table if exists public.viajes cascade;
drop table if exists public.conductores cascade;
drop table if exists public.perfiles cascade;

-- ---------- Parámetros del negocio ----------
-- Tarifa = max(minima, base + por_km * distancia_km)
-- distancia_km = Haversine * 1.3 (factor de calles)
-- IMPORTANTE: si cambias estos valores, cambia también lib/config.dart
create or replace function public.calcular_tarifa(p_km numeric)
returns numeric language sql immutable as $$
  select round(greatest(3.00, 2.00 + 1.00 * p_km), 1);
$$;

create or replace function public.haversine_km(lat1 float8, lng1 float8, lat2 float8, lng2 float8)
returns float8 language sql immutable as $$
  select 6371 * 2 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  ));
$$;

-- ---------- Tablas ----------
create table public.perfiles (
  id        uuid primary key references auth.users(id) on delete cascade,
  rol       text not null check (rol in ('pasajero', 'conductor')),
  nombre    text not null,
  telefono  text not null unique,
  creado_en timestamptz not null default now()
);

create table public.conductores (
  id                     uuid primary key references public.perfiles(id) on delete cascade,
  placa                  text not null,
  n_autorizacion         text not null,
  disponible             boolean not null default false,
  lat                    float8,
  lng                    float8,
  calificacion_promedio  numeric(3,2) not null default 0,
  total_calificaciones   int not null default 0,
  ultima_actualizacion   timestamptz
);

create table public.viajes (
  id            uuid primary key default gen_random_uuid(),
  pasajero_id   uuid not null references public.perfiles(id),
  conductor_id  uuid references public.conductores(id),
  origen_lat    float8 not null,
  origen_lng    float8 not null,
  destino_lat   float8 not null,
  destino_lng   float8 not null,
  distancia_km  numeric(6,2) not null,
  tarifa        numeric(6,2) not null,
  comision      numeric(6,2),               -- 5 % de la tarifa, al finalizar
  estado        text not null default 'buscando' check (estado in
                ('buscando','asignado','aceptado','llegue','en_curso','finalizado','sin_conductor','cancelado')),
  oferta_en     timestamptz,                -- cuándo se ofreció al conductor actual (contador de 20 s)
  creado_en     timestamptz not null default now(),
  aceptado_en   timestamptz,
  llegada_en    timestamptz,
  inicio_en     timestamptz,
  fin_en        timestamptz
);
create index viajes_conductor_idx on public.viajes(conductor_id);
create index viajes_pasajero_idx on public.viajes(pasajero_id);

create table public.rechazos (
  viaje_id     uuid references public.viajes(id) on delete cascade,
  conductor_id uuid references public.conductores(id) on delete cascade,
  creado_en    timestamptz not null default now(),
  primary key (viaje_id, conductor_id)
);

create table public.calificaciones (
  viaje_id     uuid primary key references public.viajes(id) on delete cascade, -- 1 por viaje
  pasajero_id  uuid not null references public.perfiles(id),
  conductor_id uuid not null references public.conductores(id),
  estrellas    int not null check (estrellas between 1 and 5),
  comentario   text,
  creado_en    timestamptz not null default now()
);

-- ---------- Registro: crea perfil (y conductor) al crear el usuario ----------
-- La app envía en signUp los datos: rol, nombre, telefono, placa, n_autorizacion
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_rol text := coalesce(new.raw_user_meta_data->>'rol', 'pasajero');
begin
  insert into public.perfiles (id, rol, nombre, telefono)
  values (new.id, v_rol,
          coalesce(new.raw_user_meta_data->>'nombre', ''),
          coalesce(new.raw_user_meta_data->>'telefono', new.id::text));

  if v_rol = 'conductor' then
    if coalesce(trim(new.raw_user_meta_data->>'placa'), '') = ''
       or coalesce(trim(new.raw_user_meta_data->>'n_autorizacion'), '') = '' then
      raise exception 'El conductor necesita placa y numero de autorizacion';
    end if;
    insert into public.conductores (id, placa, n_autorizacion)
    values (new.id, upper(trim(new.raw_user_meta_data->>'placa')),
            trim(new.raw_user_meta_data->>'n_autorizacion'));
  end if;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ¿El celular ya está registrado? (se llama antes del registro, sin sesión)
create or replace function public.telefono_existe(p_telefono text)
returns boolean language sql security definer set search_path = public as $$
  select exists (select 1 from public.perfiles where telefono = p_telefono);
$$;

-- ---------- Conductor: disponibilidad y ubicación (HU-03, HU-09) ----------
create or replace function public.actualizar_ubicacion(p_lat float8, p_lng float8, p_disponible boolean default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.conductores
     set lat = p_lat, lng = p_lng,
         disponible = coalesce(p_disponible, disponible),
         ultima_actualizacion = now()
   where id = auth.uid();
end $$;

create or replace function public.set_disponible(p_disponible boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.conductores set disponible = p_disponible where id = auth.uid();
end $$;

-- ---------- Asignación automática al más cercano (HU-12) ----------
-- Busca el conductor disponible más cercano dentro de 2 km que:
--  * envió su ubicación en los últimos 2 minutos,
--  * no rechazó (ni dejó vencer) este viaje,
--  * no está ocupado con otro viaje.
create or replace function public.asignar_conductor(p_viaje uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  v   public.viajes;
  v_c uuid;
begin
  select * into v from public.viajes where id = p_viaje for update;
  if not found then raise exception 'Viaje no existe'; end if;
  if v.estado not in ('buscando', 'asignado') then return v.estado; end if;

  select c.id into v_c
    from public.conductores c
   where c.disponible
     and c.lat is not null
     and c.ultima_actualizacion > now() - interval '2 minutes'
     and c.id <> v.pasajero_id
     and not exists (select 1 from public.rechazos r where r.viaje_id = p_viaje and r.conductor_id = c.id)
     and not exists (select 1 from public.viajes o
                      where o.conductor_id = c.id and o.id <> p_viaje
                        and o.estado in ('asignado','aceptado','llegue','en_curso'))
     and public.haversine_km(v.origen_lat, v.origen_lng, c.lat, c.lng) <= 2.0
   order by public.haversine_km(v.origen_lat, v.origen_lng, c.lat, c.lng)
   limit 1
   for update of c skip locked;

  if v_c is null then
    update public.viajes set estado = 'sin_conductor', conductor_id = null, oferta_en = null where id = p_viaje;
    return 'sin_conductor';
  end if;

  update public.viajes set estado = 'asignado', conductor_id = v_c, oferta_en = now() where id = p_viaje;
  return 'asignado';
end $$;

-- ---------- Pasajero: solicitar viaje (HU-04, HU-05) ----------
create or replace function public.solicitar_viaje(
  p_origen_lat float8, p_origen_lng float8, p_destino_lat float8, p_destino_lng float8)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_km numeric;
begin
  if not exists (select 1 from public.perfiles where id = auth.uid() and rol = 'pasajero') then
    raise exception 'Solo los pasajeros pueden solicitar viajes';
  end if;
  -- cancela cualquier solicitud anterior que siga pendiente
  update public.viajes set estado = 'cancelado'
   where pasajero_id = auth.uid() and estado in ('buscando','asignado','sin_conductor');
  if exists (select 1 from public.viajes where pasajero_id = auth.uid()
              and estado in ('aceptado','llegue','en_curso')) then
    raise exception 'Ya tienes un viaje en curso';
  end if;

  v_km := round((public.haversine_km(p_origen_lat, p_origen_lng, p_destino_lat, p_destino_lng) * 1.3)::numeric, 2);

  insert into public.viajes (pasajero_id, origen_lat, origen_lng, destino_lat, destino_lng, distancia_km, tarifa)
  values (auth.uid(), p_origen_lat, p_origen_lng, p_destino_lat, p_destino_lng, v_km, public.calcular_tarifa(v_km))
  returning id into v_id;

  perform public.asignar_conductor(v_id);
  return v_id;
end $$;

-- Pasajero: el conductor no respondió en 20 s → pasa al siguiente
create or replace function public.verificar_timeout(p_viaje uuid)
returns text language plpgsql security definer set search_path = public as $$
declare v public.viajes;
begin
  select * into v from public.viajes where id = p_viaje and pasajero_id = auth.uid() for update;
  if not found then raise exception 'Viaje no encontrado'; end if;
  if v.estado = 'asignado' and v.oferta_en <= now() - interval '19 seconds' then
    insert into public.rechazos (viaje_id, conductor_id) values (p_viaje, v.conductor_id) on conflict do nothing;
    update public.viajes set estado = 'buscando' where id = p_viaje;
    return public.asignar_conductor(p_viaje);
  end if;
  return v.estado;
end $$;

-- Pasajero: volver a buscar (después de "sin conductor"); da otra oportunidad a todos
create or replace function public.reintentar_busqueda(p_viaje uuid)
returns text language plpgsql security definer set search_path = public as $$
begin
  update public.viajes set estado = 'buscando'
   where id = p_viaje and pasajero_id = auth.uid() and estado = 'sin_conductor';
  if not found then return 'no_aplica'; end if;
  delete from public.rechazos where viaje_id = p_viaje;
  return public.asignar_conductor(p_viaje);
end $$;

create or replace function public.cancelar_viaje(p_viaje uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.viajes set estado = 'cancelado'
   where id = p_viaje and pasajero_id = auth.uid()
     and estado in ('buscando','asignado','sin_conductor','aceptado','llegue');
end $$;

-- ---------- Conductor: aceptar / rechazar (HU-06) ----------
create or replace function public.aceptar_viaje(p_viaje uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.viajes set estado = 'aceptado', aceptado_en = now()
   where id = p_viaje and conductor_id = auth.uid() and estado = 'asignado'
     and oferta_en > now() - interval '25 seconds';
  if not found then raise exception 'La solicitud ya no esta disponible'; end if;
end $$;

create or replace function public.rechazar_viaje(p_viaje uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform 1 from public.viajes where id = p_viaje and conductor_id = auth.uid() and estado = 'asignado' for update;
  if not found then return; end if;
  insert into public.rechazos (viaje_id, conductor_id) values (p_viaje, auth.uid()) on conflict do nothing;
  update public.viajes set estado = 'buscando' where id = p_viaje;
  perform public.asignar_conductor(p_viaje);
end $$;

-- ---------- Conductor: estados del viaje con hora (HU-08) ----------
-- aceptado → llegue → en_curso → finalizado
create or replace function public.avanzar_estado(p_viaje uuid)
returns text language plpgsql security definer set search_path = public as $$
declare v public.viajes; v_nuevo text;
begin
  select * into v from public.viajes where id = p_viaje and conductor_id = auth.uid() for update;
  if not found then raise exception 'Viaje no encontrado'; end if;

  if v.estado = 'aceptado' then
    update public.viajes set estado = 'llegue', llegada_en = now() where id = p_viaje; v_nuevo := 'llegue';
  elsif v.estado = 'llegue' then
    update public.viajes set estado = 'en_curso', inicio_en = now() where id = p_viaje; v_nuevo := 'en_curso';
  elsif v.estado = 'en_curso' then
    update public.viajes set estado = 'finalizado', fin_en = now(), comision = round(tarifa * 0.05, 2)
     where id = p_viaje; v_nuevo := 'finalizado';
  else
    raise exception 'No se puede avanzar desde el estado %', v.estado;
  end if;
  return v_nuevo;
end $$;

-- ---------- Pasajero: calificar (HU-10) ----------
create or replace function public.calificar_viaje(p_viaje uuid, p_estrellas int, p_comentario text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.viajes;
begin
  select * into v from public.viajes where id = p_viaje and pasajero_id = auth.uid();
  if not found or v.estado <> 'finalizado' then raise exception 'Solo puedes calificar viajes finalizados'; end if;
  if exists (select 1 from public.calificaciones where viaje_id = p_viaje) then
    raise exception 'Este viaje ya fue calificado';
  end if;

  insert into public.calificaciones (viaje_id, pasajero_id, conductor_id, estrellas, comentario)
  values (p_viaje, auth.uid(), v.conductor_id, p_estrellas, nullif(trim(p_comentario), ''));

  update public.conductores c
     set total_calificaciones = s.n, calificacion_promedio = s.prom
    from (select count(*) n, round(avg(estrellas), 2) prom
            from public.calificaciones where conductor_id = v.conductor_id) s
   where c.id = v.conductor_id;
end $$;

-- ---------- Seguridad (RLS) ----------
alter table public.perfiles       enable row level security;
alter table public.conductores    enable row level security;
alter table public.viajes         enable row level security;
alter table public.rechazos       enable row level security;
alter table public.calificaciones enable row level security;

-- Perfil: el propio, o el de la otra persona de un viaje compartido (nombre y teléfono, HU-07)
create policy perfiles_select on public.perfiles for select to authenticated using (
  id = auth.uid()
  or exists (select 1 from public.viajes v
              where (v.pasajero_id = auth.uid() and v.conductor_id = perfiles.id)
                 or (v.conductor_id = auth.uid() and v.pasajero_id = perfiles.id))
);
create policy perfiles_update on public.perfiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Conductores: lectura para usuarios con sesión (placa, calificación y ubicación en el mapa)
create policy conductores_select on public.conductores for select to authenticated using (true);

-- Viajes: solo el pasajero y el conductor asignado. Todo cambio pasa por las funciones de arriba.
create policy viajes_select on public.viajes for select to authenticated
  using (pasajero_id = auth.uid() or conductor_id = auth.uid());

create policy calificaciones_select on public.calificaciones for select to authenticated
  using (pasajero_id = auth.uid() or conductor_id = auth.uid());
-- rechazos: sin políticas = nadie lo lee desde la app (solo las funciones).

-- Permisos de tablas (los proyectos nuevos de Supabase ya no los dan por defecto).
-- La app solo LEE tablas (filtradas por RLS); todo cambio pasa por las funciones.
grant usage on schema public to anon, authenticated;
grant select on public.perfiles, public.conductores, public.viajes, public.calificaciones to authenticated;

-- Permisos de las funciones
revoke execute on all functions in schema public from public, anon;
grant execute on function public.telefono_existe(text) to anon, authenticated;
grant execute on function public.calcular_tarifa(numeric) to anon, authenticated;
grant execute on function public.haversine_km(float8, float8, float8, float8) to anon, authenticated;
grant execute on function public.actualizar_ubicacion(float8, float8, boolean) to authenticated;
grant execute on function public.set_disponible(boolean) to authenticated;
grant execute on function public.solicitar_viaje(float8, float8, float8, float8) to authenticated;
grant execute on function public.verificar_timeout(uuid) to authenticated;
grant execute on function public.reintentar_busqueda(uuid) to authenticated;
grant execute on function public.cancelar_viaje(uuid) to authenticated;
grant execute on function public.aceptar_viaje(uuid) to authenticated;
grant execute on function public.rechazar_viaje(uuid) to authenticated;
grant execute on function public.avanzar_estado(uuid) to authenticated;
grant execute on function public.calificar_viaje(uuid, int, text) to authenticated;
revoke execute on function public.asignar_conductor(uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;

-- ---------- Tiempo real (HU-06, HU-08, HU-09) ----------
alter table public.viajes replica identity full;
alter table public.conductores replica identity full;
do $$ begin
  begin alter publication supabase_realtime add table public.viajes;      exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.conductores; exception when duplicate_object then null; end;
end $$;

-- ---------- Métricas para la HU-11 / hipótesis (consultar en SQL Editor) ----------
create or replace view public.metricas_viajes with (security_invoker = true) as
select id, estado, tarifa, comision, distancia_km,
       extract(epoch from (aceptado_en - creado_en))::int as seg_hasta_aceptar,
       extract(epoch from (llegada_en - aceptado_en))::int as seg_espera_llegada,
       extract(epoch from (fin_en - inicio_en))::int      as seg_duracion_viaje,
       creado_en
  from public.viajes;
-- Ejemplo: select avg(seg_espera_llegada), count(*), sum(comision) from metricas_viajes where estado = 'finalizado';

-- ---------- Reparar usuarios que ya existían ----------
-- Si re-ejecutas el script, las cuentas de auth.users siguen ahí: se les recrea el perfil.
insert into public.perfiles (id, rol, nombre, telefono)
select u.id, coalesce(u.raw_user_meta_data->>'rol', 'pasajero'),
       coalesce(u.raw_user_meta_data->>'nombre', ''),
       coalesce(u.raw_user_meta_data->>'telefono', u.id::text)
  from auth.users u
 where not exists (select 1 from public.perfiles p where p.id = u.id)
on conflict do nothing;
insert into public.conductores (id, placa, n_autorizacion)
select u.id, upper(coalesce(u.raw_user_meta_data->>'placa', 'SIN-PLACA')),
       coalesce(u.raw_user_meta_data->>'n_autorizacion', '-')
  from auth.users u
 where u.raw_user_meta_data->>'rol' = 'conductor'
   and not exists (select 1 from public.conductores c where c.id = u.id)
on conflict do nothing;

-- =====================================================================
-- Perfil: edición, contacto de emergencia y foto (igual que supabase/migraciones/)
-- =====================================================================

alter table public.perfiles
  add column if not exists contacto_emergencia_nombre   text,
  add column if not exists contacto_emergencia_telefono text;

-- Editar mi perfil (nombre, contacto y placa si es conductor)
create or replace function public.actualizar_perfil(
  p_nombre text,
  p_contacto_nombre text default null,
  p_contacto_telefono text default null,
  p_placa text default null
) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(trim(p_nombre), '') = '' then
    raise exception 'El nombre no puede estar vacío';
  end if;
  update perfiles set nombre = trim(p_nombre),
         contacto_emergencia_nombre = nullif(trim(p_contacto_nombre), ''),
         contacto_emergencia_telefono = nullif(trim(p_contacto_telefono), '')
   where id = auth.uid();
  if p_placa is not null and trim(p_placa) <> '' then
    update conductores set placa = upper(trim(p_placa)) where id = auth.uid();
  end if;
end $$;

grant execute on function public.actualizar_perfil(text, text, text, text) to authenticated;

-- 1) Columna para la URL de la foto
alter table public.perfiles add column if not exists foto_url text;

-- 2) Bucket público "avatares" (cualquiera puede ver las fotos por su URL)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatares', 'avatares', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- 3) Cada usuario solo puede escribir en su carpeta: avatares/<su id>/...
drop policy if exists avatares_select on storage.objects;
drop policy if exists avatares_insert on storage.objects;
drop policy if exists avatares_update on storage.objects;
drop policy if exists avatares_delete on storage.objects;

create policy avatares_select on storage.objects for select to authenticated
  using (bucket_id = 'avatares');
create policy avatares_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatares_update on storage.objects for update to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatares_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);

-- 4) Guardar (o quitar, con null) la URL de mi foto
create or replace function public.actualizar_foto(p_url text)
returns void language plpgsql security definer set search_path = public as $$
begin
  update perfiles set foto_url = nullif(trim(p_url), '') where id = auth.uid();
end $$;

grant execute on function public.actualizar_foto(text) to authenticated;

-- =====================================================================
-- HU-18 Viaje programado (igual que supabase/migraciones/003_viaje_programado.sql)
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
