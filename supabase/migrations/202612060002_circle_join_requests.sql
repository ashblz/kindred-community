-- Brief, private circle check-ins and member approval workflow.
create table if not exists public.circle_join_requests (
 id uuid primary key default gen_random_uuid(),
 circle_id uuid not null references public.circles(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 feelings text[] not null default '{}' check(cardinality(feelings)<=3),
 looking_for text[] not null default '{}' check(cardinality(looking_for)<=3),
 note text not null default '' check(char_length(note)<=280),
 status text not null default 'pending' check(status in ('pending','approved','declined')),
 reviewed_by uuid references public.profiles(id) on delete set null,
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 unique(circle_id,user_id)
);
create index if not exists circle_join_requests_status on public.circle_join_requests(status,created_at desc);
alter table public.circle_join_requests enable row level security;
-- Membership rows can only be created once a guide approves the request.
drop policy if exists "join as self" on public.circle_members;
create policy "join only after guide approval" on public.circle_members for insert to authenticated
 with check(user_id=auth.uid() and exists(select 1 from public.circle_join_requests r where r.circle_id=circle_id and r.user_id=auth.uid() and r.status='approved'));

create or replace function public.can_review_circle(target_circle uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.circle_members m where m.circle_id=target_circle and m.user_id=auth.uid() and m.role='guide')
 or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin'));
$$;
revoke all on function public.can_review_circle(uuid) from public;
grant execute on function public.can_review_circle(uuid) to authenticated;

create policy "view own or assigned join requests" on public.circle_join_requests for select to authenticated
 using(user_id=auth.uid() or public.can_review_circle(circle_id));
create policy "request membership as self" on public.circle_join_requests for insert to authenticated
 with check(user_id=auth.uid() and status='pending' and not exists(select 1 from public.circle_members m where m.circle_id=circle_id and m.user_id=auth.uid()) and exists(select 1 from public.circles c where c.id=circle_id and c.is_active));
create policy "retry declined request" on public.circle_join_requests for update to authenticated
 using(user_id=auth.uid() and status='declined') with check(user_id=auth.uid() and status='pending');
create policy "guides decide membership requests" on public.circle_join_requests for update to authenticated
 using(status='pending' and public.can_review_circle(circle_id)) with check(public.can_review_circle(circle_id));

create or replace function public.protect_join_request() returns trigger language plpgsql as $$
begin
 if auth.uid()=old.user_id then
  if old.status<>'declined' or new.status<>'pending' then raise exception 'Only declined requests can be resubmitted'; end if;
  new.user_id:=old.user_id; new.circle_id:=old.circle_id; new.reviewed_by:=null; new.reviewed_at:=null; new.created_at:=now();
 else
  if not public.can_review_circle(old.circle_id) or old.status<>'pending' or new.status not in ('approved','declined') then raise exception 'Not authorized to review this request'; end if;
  new.user_id:=old.user_id; new.circle_id:=old.circle_id; new.feelings:=old.feelings; new.looking_for:=old.looking_for; new.note:=old.note; new.reviewed_by:=auth.uid(); new.reviewed_at:=now();
 end if;
 return new;
end $$;
drop trigger if exists protect_circle_join_request on public.circle_join_requests;
create trigger protect_circle_join_request before update on public.circle_join_requests for each row execute function public.protect_join_request();

create or replace function public.approve_circle_join_request() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if new.status='approved' and old.status<>'approved' then
  insert into public.circle_members(circle_id,user_id) values(new.circle_id,new.user_id) on conflict do nothing;
 end if;
 return new;
end $$;
drop trigger if exists add_approved_circle_member on public.circle_join_requests;
create trigger add_approved_circle_member after update of status on public.circle_join_requests for each row execute function public.approve_circle_join_request();

-- Enable secure realtime updates for the feed and membership-review state when available.
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='circle_join_requests') then execute 'alter publication supabase_realtime add table public.circle_join_requests'; end if;
 end if;
end $$;

-- Circle guides may review reports attached to circles they guide.
drop policy if exists "guides review reports" on public.moderation_reports;
create policy "guides review reports" on public.moderation_reports for select to authenticated using(
 exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin'))
 or (post_id is not null and exists(select 1 from public.posts p where p.id=moderation_reports.post_id and public.can_review_circle(p.circle_id))));
drop policy if exists "guides resolve reports" on public.moderation_reports;
create policy "guides resolve reports" on public.moderation_reports for update to authenticated
 using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')) or (post_id is not null and exists(select 1 from public.posts p where p.id=moderation_reports.post_id and public.can_review_circle(p.circle_id))))
 with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')) or (post_id is not null and exists(select 1 from public.posts p where p.id=moderation_reports.post_id and public.can_review_circle(p.circle_id))));
