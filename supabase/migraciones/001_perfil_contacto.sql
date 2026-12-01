-- MotoYa: editar perfil y contacto de emergencia (pasajero)
-- Pegar una vez en Supabase > SQL Editor > New query > Run. Se puede re-ejecutar.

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
