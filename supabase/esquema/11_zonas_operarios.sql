-- =====================================================================
--  11 - Asignación inteligente de operarios por zonas
--
--  - El admin asigna barrios (zonas) a cada operario.
--  - Cuando el vecino crea un reclamo, la base elige SOLA al operario:
--    de los operarios activos que atienden ese barrio, el que tiene
--    MENOS reclamos pendientes asignados (reparte el trabajo).
--  - RLS: cada operario ve y resuelve solo lo que le corresponde.
--    Si en un barrio no hay operario, el reclamo queda sin asignar y lo
--    ven los operarios de esa zona o los que no tienen zonas cargadas.
--
--  Se ejecuta UNA vez, después de los archivos 01 a 10.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1) Zonas: qué barrios atiende cada operario
-- ---------------------------------------------------------------------
create table public.operario_barrios (
  operario_id  uuid not null references public.perfiles(id),
  barrio_id    integer not null references public.barrios(id),
  primary key (operario_id, barrio_id)
);

-- A quién se le asignó cada reclamo (lo completa la base)
alter table public.reclamos add column asignado_a uuid references public.perfiles(id);


-- ---------------------------------------------------------------------
-- 2) Elegir operario: el de la zona con menos pendientes asignados
-- ---------------------------------------------------------------------
create function public.elegir_operario(p_barrio integer)
returns uuid
language sql stable security definer set search_path = public
as $$
  select ob.operario_id
  from public.operario_barrios ob
  join public.perfiles p on p.id = ob.operario_id and p.activo
  where ob.barrio_id = p_barrio
  order by (select count(*) from public.reclamos r
            where r.asignado_a = ob.operario_id and r.estado = 'pendiente'),
           p.apellido
  limit 1
$$;


-- Al crear el reclamo, se asigna solo
create function public.asignar_operario_reclamo()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.asignado_a := public.elegir_operario(new.barrio_id);
  return new;
end;
$$;

create trigger asignar_operario_al_crear
  before insert on public.reclamos
  for each row execute function public.asignar_operario_reclamo();


-- Desde la app nadie puede cambiar a quién está asignado
create function public.proteger_asignacion()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.asignado_a := old.asignado_a;
  end if;
  return new;
end;
$$;

create trigger antes_de_cambiar_asignacion
  before update on public.reclamos
  for each row execute function public.proteger_asignacion();


-- ---------------------------------------------------------------------
-- 3) ¿Este reclamo le corresponde al operario que está usando la app?
--    - si está asignado a él: sí
--    - si no está asignado a nadie: sí, si el barrio es de su zona
--      o si él todavía no tiene zonas cargadas
-- ---------------------------------------------------------------------
create function public.le_corresponde(p_asignado uuid, p_barrio integer)
returns boolean
language sql stable security definer set search_path = public
as $$
  select p_asignado = auth.uid()
      or (p_asignado is null and (
            exists (select 1 from public.operario_barrios
                    where operario_id = auth.uid() and barrio_id = p_barrio)
            or not exists (select 1 from public.operario_barrios
                           where operario_id = auth.uid())
         ))
$$;

grant execute on function public.le_corresponde(uuid, integer) to authenticated;


-- ---------------------------------------------------------------------
-- 4) RLS de reclamos para el operario (reemplaza las del módulo 07)
-- ---------------------------------------------------------------------
drop policy "operario ve reclamos" on public.reclamos;
drop policy "operario realiza reclamos pendientes" on public.reclamos;

-- Ve los que le corresponden y los que ya resolvió él
create policy "operario ve sus reclamos"
  on public.reclamos for select to authenticated
  using (
    public.mi_rol() = 'operario'
    and (operario_id = auth.uid() or public.le_corresponde(asignado_a, barrio_id))
  );

-- Resuelve solo los pendientes que le corresponden
create policy "operario realiza sus reclamos pendientes"
  on public.reclamos for update to authenticated
  using (
    public.mi_rol() = 'operario'
    and estado = 'pendiente'
    and public.le_corresponde(asignado_a, barrio_id)
  )
  with check (public.mi_rol() = 'operario');


-- ---------------------------------------------------------------------
-- 5) RLS de las zonas
-- ---------------------------------------------------------------------
alter table public.operario_barrios enable row level security;
grant select, insert, delete on public.operario_barrios to authenticated;

create policy "admin ve zonas"
  on public.operario_barrios for select to authenticated
  using (public.mi_rol() = 'admin');

create policy "admin asigna zonas"
  on public.operario_barrios for insert to authenticated
  with check (
    public.mi_rol() = 'admin'
    and exists (select 1 from public.perfiles
                where id = operario_id and rol = 'operario')
  );

create policy "admin quita zonas"
  on public.operario_barrios for delete to authenticated
  using (public.mi_rol() = 'admin');

create policy "operario ve sus zonas"
  on public.operario_barrios for select to authenticated
  using (operario_id = auth.uid());
