-- MotoYa: foto de perfil (pasajero y conductor)
-- Pegar una vez en Supabase > SQL Editor > New query > Run. Se puede re-ejecutar.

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
