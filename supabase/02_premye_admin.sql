-- Premye administratè a : lè kont ki gen imel sa a kreye epi konfime, li vin admin otomatikman (yon sèl fwa).
create table travay_prive.premye_admin (imel text primary key, non text not null);

create function travay_prive.t_premye_admin() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.email_confirmed_at is not null and not exists (select 1 from public.travay_manm) then
    insert into public.travay_manm (user_id, imel, non, wol, kont_app)
    select new.id, lower(new.email), p.non, 'admin', true
      from travay_prive.premye_admin p where lower(p.imel) = lower(new.email);
    if found then delete from travay_prive.premye_admin; end if;
  end if;
  return new;
end $$;
revoke all on function travay_prive.t_premye_admin() from public;
create trigger t_travay_premye_admin after insert or update of email_confirmed_at on auth.users
  for each row execute function travay_prive.t_premye_admin();
