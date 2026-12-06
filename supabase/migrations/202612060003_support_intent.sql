-- Save the member's chosen starting point without treating it as a fixed identity.
alter table public.profiles add column if not exists support_intent text not null default 'seeking';
alter table public.profiles drop constraint if exists profiles_support_intent_check;
alter table public.profiles add constraint profiles_support_intent_check check(support_intent in ('seeking','offering','both'));

create or replace function public.create_profile_for_user() returns trigger
language plpgsql security definer set search_path=public as $$
declare requested_intent text;
begin
 requested_intent:=new.raw_user_meta_data->>'support_intent';
 if coalesce(requested_intent,'') not in ('seeking','offering','both') then requested_intent:='seeking'; end if;
 insert into public.profiles(id,display_name,support_intent)
 values(new.id,coalesce(nullif(new.raw_user_meta_data->>'display_name',''),'Kindred member'),requested_intent);
 return new;
end $$;
