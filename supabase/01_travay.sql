-- Ajanda Travay : depatman yo depoze travay, ajan administratif/lojistik la reyalize yo, epi li voye rapò.
-- Tout tab yo kòmanse ak "travay_". Migrasyon sa a pa modifye okenn tab ki la deja.
create schema if not exists travay_prive;
revoke all on schema travay_prive from public;
grant usage on schema travay_prive to authenticated;

create table public.travay_depatman (
  id bigint generated always as identity primary key,
  non text not null unique check (length(trim(non)) between 2 and 80),
  aktif boolean not null default true
);

create table public.travay_manm (
  id bigint generated always as identity primary key,
  user_id uuid not null unique references auth.users(id) on delete restrict,
  imel text not null,
  non text not null check (length(trim(non)) between 2 and 80),
  wol text not null check (wol in ('admin','responsab','ajan')),
  depatman_id bigint references public.travay_depatman(id),
  aktif boolean not null default true,
  kont_app boolean not null default false,  -- vre si se Ajanda ki te kreye kont koneksyon an
  kreye_a timestamptz not null default now(),
  check (wol <> 'responsab' or depatman_id is not null)
);
create index on public.travay_manm (depatman_id);

create table public.travay_lis (
  id bigint generated always as identity primary key,
  tit text not null check (length(trim(tit)) between 2 and 160),
  detay text not null default '' check (length(detay) <= 4000),
  kote text not null default '' check (length(kote) <= 200),
  depatman_id bigint not null references public.travay_depatman(id),
  priyorite smallint not null default 3 check (priyorite between 1 and 4), -- 1 ijan, 2 wo, 3 nòmal, 4 ba
  dat_pou date not null,
  le_limit time,
  estati text not null default 'pou_fe' check (estati in ('pou_fe','an_kou','fini','pa_ka_fet','anile')),
  rezilta text not null default '' check (length(rezilta) <= 2000),
  kreye_pa bigint not null references public.travay_manm(id),
  kreye_a timestamptz not null default now(),
  fini_a timestamptz,
  fini_pa bigint references public.travay_manm(id)
);
create index on public.travay_lis (dat_pou) where estati in ('pou_fe','an_kou');
create index on public.travay_lis (depatman_id, dat_pou);
create index on public.travay_lis (fini_a);
create index on public.travay_lis (kreye_pa);
create index on public.travay_lis (fini_pa);

create table public.travay_rapo (
  id bigint generated always as identity primary key,
  dat date not null,
  ajan_id bigint not null references public.travay_manm(id),
  rezime text not null default '' check (length(rezime) <= 4000),
  pwoblem text not null default '' check (length(pwoblem) <= 4000),
  pou_demen text not null default '' check (length(pou_demen) <= 4000),
  travay jsonb not null,          -- foto travay yo nan moman rapò a voye (sèvè a ki ranpli l)
  voye_a timestamptz not null default now(),
  unique (dat, ajan_id)
);
create index on public.travay_rapo (ajan_id);

-- ---------- Fonksyon entèn ----------
create function travay_prive.jodi() returns date language sql stable set search_path = '' as
$$ select (now() at time zone 'America/Port-au-Prince')::date $$;

create function travay_prive.mwen() returns public.travay_manm
language sql stable security definer set search_path = '' as
$$ select m from public.travay_manm m where m.user_id = auth.uid() and m.aktif $$;

create function travay_prive.wol() returns text language sql stable security definer set search_path = '' as
$$ select wol from public.travay_manm where user_id = auth.uid() and aktif $$;

create function travay_prive.dep() returns bigint language sql stable security definer set search_path = '' as
$$ select depatman_id from public.travay_manm where user_id = auth.uid() and aktif $$;

create function travay_prive.manm_id() returns bigint language sql stable security definer set search_path = '' as
$$ select id from public.travay_manm where user_id = auth.uid() and aktif $$;

create function travay_prive.t_lis() returns trigger language plpgsql security definer set search_path = '' as $$
declare m public.travay_manm := travay_prive.mwen(); kontni_chanje boolean;
begin
  if m.id is null then raise exception 'Ou pa gen aksè.' using errcode = '42501'; end if;
  new.tit := trim(new.tit);
  if tg_op = 'INSERT' then
    new.kreye_pa := m.id; new.kreye_a := now(); new.estati := 'pou_fe';
    new.rezilta := ''; new.fini_a := null; new.fini_pa := null;
    if new.dat_pou < travay_prive.jodi() then raise exception 'Dat la deja pase.'; end if;
    return new;
  end if;

  new.kreye_pa := old.kreye_pa; new.kreye_a := old.kreye_a;
  new.fini_a := old.fini_a; new.fini_pa := old.fini_pa;
  kontni_chanje := (new.tit, new.detay, new.kote, new.depatman_id, new.priyorite, new.dat_pou, new.le_limit)
    is distinct from (old.tit, old.detay, old.kote, old.depatman_id, old.priyorite, old.dat_pou, old.le_limit);

  if kontni_chanje and old.estati not in ('pou_fe','an_kou') and new.estati <> 'pou_fe' then
    raise exception 'Travay sa a fèmen deja, ou pa ka modifye l.';
  end if;
  if new.dat_pou <> old.dat_pou and new.dat_pou < travay_prive.jodi() then raise exception 'Dat la deja pase.'; end if;

  if m.wol = 'ajan' then
    if kontni_chanje and old.kreye_pa <> m.id then
      raise exception 'Se depatman ki mande travay la ki ka modifye l.' using errcode = '42501'; end if;
    if new.estati <> old.estati and 'anile' in (new.estati, old.estati) and old.kreye_pa <> m.id then
      raise exception 'Se depatman an ki ka anile travay la.' using errcode = '42501'; end if;
  elsif m.wol = 'responsab' then
    if new.rezilta <> old.rezilta then
      raise exception 'Se ajan an ki ekri rezilta a.' using errcode = '42501'; end if;
    if new.estati <> old.estati and not (
         (old.estati in ('pou_fe','an_kou') and new.estati = 'anile')
      or (old.estati in ('pa_ka_fet','anile') and new.estati = 'pou_fe')) then
      raise exception 'Se ajan an ki make travay la fini.' using errcode = '42501'; end if;
  end if;

  if new.estati = 'pa_ka_fet' and trim(new.rezilta) = '' then
    raise exception 'Ekri rezon ki fè travay la pa t ka fèt.'; end if;
  if new.estati <> old.estati then
    if new.estati in ('fini','pa_ka_fet') then new.fini_a := now(); new.fini_pa := m.id;
    else new.fini_a := null; new.fini_pa := null; end if;
  end if;
  return new;
end $$;
create trigger t_travay_lis before insert or update on public.travay_lis
  for each row execute function travay_prive.t_lis();

create function travay_prive.t_rapo() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.dat := travay_prive.jodi(); new.ajan_id := travay_prive.manm_id();
  else
    new.dat := old.dat; new.ajan_id := old.ajan_id;
    if old.dat <> travay_prive.jodi() then raise exception 'Rapò jou ki pase yo fèmen.'; end if;
  end if;
  new.voye_a := now();
  select coalesce(jsonb_agg(jsonb_build_object('tit', t.tit, 'depatman', d.non, 'priyorite', t.priyorite,
           'estati', t.estati, 'rezilta', t.rezilta, 'dat_pou', t.dat_pou, 'fini_a', t.fini_a)
           order by t.priyorite, t.id), '[]'::jsonb)
    into new.travay
    from public.travay_lis t join public.travay_depatman d on d.id = t.depatman_id
   where (t.estati in ('pou_fe','an_kou') and t.dat_pou <= new.dat)
      or (t.estati in ('fini','pa_ka_fet') and (t.fini_a at time zone 'America/Port-au-Prince')::date = new.dat);
  return new;
end $$;
create trigger t_travay_rapo before insert or update on public.travay_rapo
  for each row execute function travay_prive.t_rapo();

-- Yon administratè pa ka retire pwòp aksè pa l : konsa toujou rete omwen youn.
create function travay_prive.t_manm() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.user_id = auth.uid() and (new.wol <> old.wol or new.aktif <> old.aktif) then
    raise exception 'Ou pa ka chanje pwòp aksè ou.'; end if;
  return new;
end $$;
create trigger t_travay_manm before update on public.travay_manm
  for each row execute function travay_prive.t_manm();

revoke all on all functions in schema travay_prive from public;
grant execute on function travay_prive.wol(), travay_prive.dep(), travay_prive.manm_id() to authenticated;

-- Pou fonksyon travay-kont sèlman (service_role) : èske imel sa a gen yon kont deja?
create function public.travay_jwenn_kont(p_imel text) returns uuid
language sql stable security definer set search_path = '' as
$$ select id from auth.users where lower(email) = lower(trim(p_imel)) limit 1 $$;
revoke all on function public.travay_jwenn_kont(text) from public, anon, authenticated;
grant execute on function public.travay_jwenn_kont(text) to service_role;

-- ---------- Dwa ----------
alter table public.travay_depatman enable row level security;
alter table public.travay_manm enable row level security;
alter table public.travay_lis enable row level security;
alter table public.travay_rapo enable row level security;
revoke all on public.travay_depatman, public.travay_manm, public.travay_lis, public.travay_rapo from anon, authenticated;
grant all on public.travay_depatman, public.travay_manm, public.travay_lis, public.travay_rapo to service_role;
grant select on public.travay_depatman, public.travay_manm, public.travay_lis, public.travay_rapo to authenticated;
grant insert (non), update (non, aktif) on public.travay_depatman to authenticated;
grant update (non, wol, depatman_id, aktif) on public.travay_manm to authenticated;
grant insert (tit, detay, kote, depatman_id, priyorite, dat_pou, le_limit),
      update (tit, detay, kote, depatman_id, priyorite, dat_pou, le_limit, estati, rezilta) on public.travay_lis to authenticated;
grant insert (rezime, pwoblem, pou_demen), update (rezime, pwoblem, pou_demen) on public.travay_rapo to authenticated;

create policy dep_li on public.travay_depatman for select to authenticated using ((select travay_prive.wol()) is not null);
create policy dep_ajoute on public.travay_depatman for insert to authenticated with check ((select travay_prive.wol()) = 'admin');
create policy dep_modifye on public.travay_depatman for update to authenticated
  using ((select travay_prive.wol()) = 'admin') with check ((select travay_prive.wol()) = 'admin');

create policy manm_li on public.travay_manm for select to authenticated using ((select travay_prive.wol()) is not null);
create policy manm_modifye on public.travay_manm for update to authenticated
  using ((select travay_prive.wol()) = 'admin') with check ((select travay_prive.wol()) = 'admin');

-- Responsab : sèlman travay depatman pa l. Ajan ak admin : tout.
create policy lis_li on public.travay_lis for select to authenticated
  using ((select travay_prive.wol()) in ('admin','ajan') or depatman_id = (select travay_prive.dep()));
create policy lis_ajoute on public.travay_lis for insert to authenticated
  with check ((select travay_prive.wol()) in ('admin','ajan') or depatman_id = (select travay_prive.dep()));
create policy lis_modifye on public.travay_lis for update to authenticated
  using ((select travay_prive.wol()) in ('admin','ajan') or depatman_id = (select travay_prive.dep()))
  with check ((select travay_prive.wol()) in ('admin','ajan') or depatman_id = (select travay_prive.dep()));

create policy rapo_li on public.travay_rapo for select to authenticated
  using ((select travay_prive.wol()) = 'admin' or ajan_id = (select travay_prive.manm_id()));
create policy rapo_ajoute on public.travay_rapo for insert to authenticated with check ((select travay_prive.wol()) = 'ajan');
create policy rapo_modifye on public.travay_rapo for update to authenticated
  using ((select travay_prive.wol()) = 'ajan' and ajan_id = (select travay_prive.manm_id()));

insert into public.travay_depatman (non) values
 ('Kredi'),('Teren ak Kolèk'),('Sèvis kliyan'),('Kontablite ak Finans'),('Administrasyon ak RH'),
 ('Kominikasyon ak Maketing'),('Enfòmatik ak Done'),('Vant ak Deplwaman');
