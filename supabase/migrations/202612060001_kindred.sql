-- Kindred peer-support schema. Apply in Supabase SQL Editor or with `supabase db push`.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null default 'Kindred member' check (char_length(display_name) between 1 and 40),
 bio text not null default '' check (char_length(bio)<=180),
 avatar_emoji text not null default '🌿',
 role text not null default 'member' check(role in ('member','guide','professional','admin')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.circles (
 id uuid primary key default gen_random_uuid(), slug text not null unique,
 name text not null, description text not null, topic text not null, icon text not null default '🌱',
 is_active boolean not null default true, member_count integer not null default 0 check(member_count>=0),
 created_at timestamptz not null default now()
);
create table if not exists public.circle_members (
 circle_id uuid not null references public.circles(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 role text not null default 'member' check(role in ('member','guide')),
 joined_at timestamptz not null default now(), primary key(circle_id,user_id)
);
create table if not exists public.posts (
 id uuid primary key default gen_random_uuid(), circle_id uuid not null references public.circles(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(title) between 1 and 100),
 body text not null check(char_length(body) between 1 and 3000),
 status text not null default 'published' check(status in ('published','hidden','removed')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.replies (
 id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 1500),
 created_at timestamptz not null default now()
);
create table if not exists public.post_reactions (
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(post_id,user_id)
);
create table if not exists public.moderation_reports (
 id uuid primary key default gen_random_uuid(), reporter_id uuid not null references public.profiles(id) on delete cascade,
 post_id uuid references public.posts(id) on delete set null,
 reason text not null check(char_length(reason) between 1 and 2000),
 status text not null default 'open' check(status in ('open','reviewing','resolved','dismissed')),
 created_at timestamptz not null default now(), resolved_at timestamptz
);
create table if not exists public.guide_requests (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 message text not null check(char_length(message) between 1 and 2000),
 status text not null default 'open' check(status in ('open','reviewing','resolved')),
 created_at timestamptz not null default now()
);
create table if not exists public.events (
 id uuid primary key default gen_random_uuid(), circle_id uuid not null references public.circles(id) on delete cascade,
 title text not null, description text not null default '', starts_at timestamptz not null,
 is_active boolean not null default true, created_by uuid references public.profiles(id), created_at timestamptz not null default now()
);
create table if not exists public.event_rsvps (
 event_id uuid not null references public.events(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(event_id,user_id)
);
create index if not exists posts_circle_created on public.posts(circle_id,created_at desc);
create index if not exists replies_post_created on public.replies(post_id,created_at);
create index if not exists reports_status_created on public.moderation_reports(status,created_at);

-- User signup creates a profile; the trigger prevents members from changing their role.
create or replace function public.create_profile_for_user() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into public.profiles(id,display_name) values(new.id,coalesce(nullif(new.raw_user_meta_data->>'display_name',''),'Kindred member')); return new; end $$;
drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile after insert on auth.users for each row execute function public.create_profile_for_user();
create or replace function public.protect_profile_role() returns trigger language plpgsql as $$
begin if current_user not in ('postgres','service_role','supabase_admin') then new.role:=old.role; end if; new.updated_at:=now(); return new; end $$;
drop trigger if exists protect_profile_role_update on public.profiles;
create trigger protect_profile_role_update before update on public.profiles for each row execute function public.protect_profile_role();
create or replace function public.keep_member_role() returns trigger language plpgsql as $$
begin if current_user not in ('postgres','service_role','supabase_admin') then new.role:='member'; end if; return new; end $$;
drop trigger if exists protect_circle_member_role on public.circle_members;
create trigger protect_circle_member_role before insert or update on public.circle_members for each row execute function public.keep_member_role();
create or replace function public.count_circle_members() returns trigger language plpgsql security definer set search_path=public as $$
begin if tg_op='INSERT' then update public.circles set member_count=member_count+1 where id=new.circle_id; return new; else update public.circles set member_count=greatest(member_count-1,0) where id=old.circle_id; return old; end if; end $$;
drop trigger if exists circle_member_count on public.circle_members;
create trigger circle_member_count after insert or delete on public.circle_members for each row execute function public.count_circle_members();

create or replace function public.protect_post_update() returns trigger language plpgsql as $$
begin
 if auth.uid()=old.user_id then
  new.user_id:=old.user_id; new.circle_id:=old.circle_id; new.status:=old.status;
 else
  if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')) then raise exception 'Not authorized to moderate this post'; end if;
  new.user_id:=old.user_id; new.circle_id:=old.circle_id;
 end if;
 new.updated_at:=now(); return new;
end $$;
drop trigger if exists protect_post_update on public.posts;
create trigger protect_post_update before update on public.posts for each row execute function public.protect_post_update();
alter table public.profiles enable row level security;
alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.posts enable row level security;
alter table public.replies enable row level security;
alter table public.post_reactions enable row level security;
alter table public.moderation_reports enable row level security;
alter table public.guide_requests enable row level security;
alter table public.events enable row level security;
alter table public.event_rsvps enable row level security;
create or replace function public.shares_circle(target_user uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.circle_members a join public.circle_members b on b.circle_id=a.circle_id where a.user_id=auth.uid() and b.user_id=target_user);
$$;
revoke all on function public.shares_circle(uuid) from public;
grant execute on function public.shares_circle(uuid) to authenticated;
create policy "profiles visible within shared circles" on public.profiles for select to authenticated using(id=auth.uid() or public.shares_circle(id));
create policy "members update own profile" on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy "active circles visible to members" on public.circles for select to authenticated using(is_active);
create policy "memberships visible to self" on public.circle_members for select to authenticated using(user_id=auth.uid());
create policy "join as self" on public.circle_members for insert to authenticated with check(user_id=auth.uid() and role='member' and exists(select 1 from public.circles c where c.id=circle_id and c.is_active));
create policy "leave own circle" on public.circle_members for delete to authenticated using(user_id=auth.uid());
create policy "circle posts visible to members and guides" on public.posts for select to authenticated using((status='published' and exists(select 1 from public.circle_members m where m.circle_id=posts.circle_id and m.user_id=auth.uid())) or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "members create posts in their circles" on public.posts for insert to authenticated with check(user_id=auth.uid() and status='published' and exists(select 1 from public.circle_members m where m.circle_id=posts.circle_id and m.user_id=auth.uid()));
create policy "authors edit own posts" on public.posts for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "guides moderate posts" on public.posts for update to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin'))) with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "authors delete own posts" on public.posts for delete to authenticated using(user_id=auth.uid());
create policy "replies visible to circle members" on public.replies for select to authenticated using(exists(select 1 from public.posts p join public.circle_members m on m.circle_id=p.circle_id where p.id=replies.post_id and p.status='published' and m.user_id=auth.uid()));
create policy "members reply in their circles" on public.replies for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.posts p join public.circle_members m on m.circle_id=p.circle_id where p.id=replies.post_id and p.status='published' and m.user_id=auth.uid()));
create policy "authors delete own replies" on public.replies for delete to authenticated using(user_id=auth.uid());
create policy "reactions visible to circle members" on public.post_reactions for select to authenticated using(exists(select 1 from public.posts p join public.circle_members m on m.circle_id=p.circle_id where p.id=post_reactions.post_id and m.user_id=auth.uid()));
create policy "members react in their circles" on public.post_reactions for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.posts p join public.circle_members m on m.circle_id=p.circle_id where p.id=post_reactions.post_id and p.status='published' and m.user_id=auth.uid()));
create policy "remove own reaction" on public.post_reactions for delete to authenticated using(user_id=auth.uid());
create policy "send private report" on public.moderation_reports for insert to authenticated with check(reporter_id=auth.uid());
create policy "guides review reports" on public.moderation_reports for select to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "guides resolve reports" on public.moderation_reports for update to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin'))) with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "request guide privately" on public.guide_requests for insert to authenticated with check(user_id=auth.uid());
create policy "view own or managed guide requests" on public.guide_requests for select to authenticated using(user_id=auth.uid() or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "guides update requests" on public.guide_requests for update to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin'))) with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('guide','admin')));
create policy "events visible to circle members" on public.events for select to authenticated using(is_active and exists(select 1 from public.circle_members m where m.circle_id=events.circle_id and m.user_id=auth.uid()));
create policy "rsvp as self in circle" on public.event_rsvps for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.events e join public.circle_members m on m.circle_id=e.circle_id where e.id=event_rsvps.event_id and e.is_active and m.user_id=auth.uid()));
create policy "view rsvps in joined circles" on public.event_rsvps for select to authenticated using(exists(select 1 from public.events e join public.circle_members m on m.circle_id=e.circle_id where e.id=event_rsvps.event_id and m.user_id=auth.uid()));
create policy "cancel own rsvp" on public.event_rsvps for delete to authenticated using(user_id=auth.uid());

insert into public.circles(slug,name,description,topic,icon) values
('starting-over','Starting Over, Together','A gentle space for life’s unexpected turns and fresh starts.','Life changes','🌱'),
('finding-calm','Finding Calm with Anxiety','Small tools and kind company for anxious days.','Anxiety','☁️'),
('career-crossroads','Career Crossroads','Make your next move with people in your corner.','Work & purpose','🧭'),
('self-worth','Building Self-Worth','Practice self-compassion and make room to grow.','Self-growth','💛'),
('grief-remembrance','Grief & Remembrance','A gentle space to honor loss and be with people who understand.','Grief','🕯️'),
('caregivers-corner','Caregivers’ Corner','Care for someone else while making room for yourself.','Caregiving','☕')
on conflict(slug) do nothing;


