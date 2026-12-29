-- Lè ki pa disponib : yon travay ka rezève yon tranch lè nan jounen ajan an.
-- Lòt depatman yo wè lè yo sèlman : ni tit, ni detay, ni ki depatman ki pran l.
alter table public.travay_lis add column le_komanse time;
alter table public.travay_lis add constraint travay_lis_le_ok
  check (le_komanse is null or (le_limit is not null and le_limit > le_komanse));
grant insert (le_komanse), update (le_komanse) on public.travay_lis to authenticated;

create function travay_prive.le_okipe(p_dat date, p_sof bigint) returns table (komanse time, fini time)
language sql stable security definer set search_path = '' as $$
  select t.le_komanse, t.le_limit from public.travay_lis t
   where travay_prive.wol() is not null
     and t.dat_pou = p_dat and t.le_komanse is not null
     and t.estati in ('pou_fe','an_kou') and t.id is distinct from p_sof
   order by 1, 2 $$;
revoke all on function travay_prive.le_okipe(date, bigint) from public;
grant execute on function travay_prive.le_okipe(date, bigint) to authenticated;

create function public.travay_le_okipe(p_dat date, p_sof bigint default null) returns table (komanse time, fini time)
language sql stable security invoker set search_path = '' as
$$ select * from travay_prive.le_okipe(p_dat, p_sof) $$;
revoke all on function public.travay_le_okipe(date, bigint) from public, anon;
grant execute on function public.travay_le_okipe(date, bigint) to authenticated;

create function travay_prive.t_lis_le() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.le_komanse is distinct from old.le_komanse then
      if travay_prive.wol() = 'ajan' and old.kreye_pa <> travay_prive.manm_id() then
        raise exception 'Se depatman ki mande travay la ki ka modifye l.' using errcode = '42501'; end if;
      if old.estati not in ('pou_fe','an_kou') and new.estati <> 'pou_fe' then
        raise exception 'Travay sa a fèmen deja, ou pa ka modifye l.'; end if;
    end if;
    -- Yon senp chanjman estati (egzanp : ajan an dekoche yon travay) pa refè verifikasyon an.
    if (new.dat_pou, new.le_komanse, new.le_limit) is not distinct from (old.dat_pou, old.le_komanse, old.le_limit)
       and not (travay_prive.wol() <> 'ajan' and new.estati = 'pou_fe' and old.estati in ('pa_ka_fet','anile')) then
      return new; end if;
  end if;
  if new.le_komanse is null or new.estati not in ('pou_fe','an_kou') then return new; end if;
  perform pg_advisory_xact_lock(hashtext('travay_lis'), new.dat_pou - date '2000-01-01'); -- de chèf an menm tan
  if exists (select 1 from travay_prive.le_okipe(new.dat_pou, case when tg_op = 'UPDATE' then new.id end) o
              where o.komanse < new.le_limit and o.fini > new.le_komanse) then
    raise exception 'Ajan an pa disponib nan lè sa a. Chwazi yon lòt lè.'; end if;
  return new;
end $$;
revoke all on function travay_prive.t_lis_le() from public;
-- Non an fè l pase apre t_travay_lis (lòd alfabetik).
create trigger t_travay_lis_le before insert or update on public.travay_lis
  for each row execute function travay_prive.t_lis_le();
