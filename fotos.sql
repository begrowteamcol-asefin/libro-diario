-- Fotos, huella y firma de los clientes (10-dic-2026).
-- Van en una tabla aparte (no dentro del libro) para que el libro siga liviano.
-- Solo se leen/escriben con la clave de 4 números o con una sesión de correo autorizada.
create table if not exists public.fotos(
  id bigserial primary key,
  cliente_id text not null,
  tipo text not null,            -- foto, cedula_frente, cedula_reverso, huella, firma, otro
  img text not null,             -- imagen comprimida (data:image/jpeg;base64,...)
  creado timestamptz not null default now()
);
create index if not exists fotos_cliente_idx on public.fotos(cliente_id);
alter table public.fotos enable row level security;
revoke all on public.fotos from anon, authenticated;

create or replace function public._fotos_ok(p_pin text) returns text
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then return null; end if;
  return public._pin_chequeo(p_pin);
end $$;

create or replace function public.fotos_lista(p_pin text, p_cliente text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text;
begin
  e := public._fotos_ok(p_pin);
  if e is not null then return jsonb_build_object('ok', false, 'error', e); end if;
  return jsonb_build_object('ok', true, 'lista',
    (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'tipo', tipo, 'img', img, 'creado', creado) order by creado), '[]'::jsonb)
       from public.fotos where cliente_id = p_cliente));
end $$;

create or replace function public.foto_guardar(p_pin text, p_cliente text, p_tipo text, p_img text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text; nid bigint;
begin
  e := public._fotos_ok(p_pin);
  if e is not null then return jsonb_build_object('ok', false, 'error', e); end if;
  if coalesce(p_img,'') !~ '^data:image/(jpeg|png|webp);base64,' or length(p_img) > 1500000 then
    return jsonb_build_object('ok', false, 'error', 'imagen');
  end if;
  -- firma y huella: solo una vigente por cliente
  if p_tipo in ('firma','huella') then delete from public.fotos where cliente_id = p_cliente and tipo = p_tipo; end if;
  insert into public.fotos(cliente_id, tipo, img) values (p_cliente, p_tipo, p_img) returning id into nid;
  return jsonb_build_object('ok', true, 'id', nid);
end $$;

create or replace function public.foto_borrar(p_pin text, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text;
begin
  e := public._fotos_ok(p_pin);
  if e is not null then return jsonb_build_object('ok', false, 'error', e); end if;
  delete from public.fotos where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public._fotos_ok(text) from public, anon, authenticated;
revoke execute on function public.fotos_lista(text, text) from public;
revoke execute on function public.foto_guardar(text, text, text, text) from public;
revoke execute on function public.foto_borrar(text, bigint) from public;
grant execute on function public.fotos_lista(text, text) to anon, authenticated;
grant execute on function public.foto_guardar(text, text, text, text) to anon, authenticated;
grant execute on function public.foto_borrar(text, bigint) to anon, authenticated;
