-- TEENIGRAM DATABASE SETUP
-- Supabase dashboard -> SQL Editor -> New query -> paste ALL of this -> Run.
-- Safe to run more than once. Every object is prefixed tg_ so it never touches other tables in your project.

-- ---------- tables ----------
create table if not exists tg_profiles (
  id uuid primary key references auth.users on delete cascade,
  username text unique,
  display_name text,
  avatar_url text,
  bio text,
  created_at timestamptz default now()
);

create table if not exists tg_conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct','group','channel')),
  title text,
  description text,
  created_by uuid references tg_profiles(id),
  created_at timestamptz default now()
);
alter table tg_conversations add column if not exists description text;

create table if not exists tg_members (
  conversation_id uuid references tg_conversations on delete cascade,
  user_id uuid references tg_profiles on delete cascade,
  role text not null default 'member',
  last_read_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
alter table tg_members add column if not exists last_read_at timestamptz not null default now();

create table if not exists tg_messages (
  id bigint generated always as identity primary key,
  conversation_id uuid not null references tg_conversations on delete cascade,
  sender_id uuid not null references tg_profiles default auth.uid(),
  body text,
  image_url text,
  reply_to bigint references tg_messages,
  edited_at timestamptz,
  deleted boolean not null default false,
  created_at timestamptz default now()
);
alter table tg_messages add column if not exists image_url text;
alter table tg_messages add column if not exists file_url text;
alter table tg_messages add column if not exists file_name text;
alter table tg_messages add column if not exists edited_at timestamptz;
alter table tg_messages add column if not exists deleted boolean not null default false;
create index if not exists tg_messages_conv_idx on tg_messages (conversation_id, created_at);

create table if not exists tg_reactions (
  message_id bigint not null references tg_messages on delete cascade,
  conversation_id uuid not null references tg_conversations on delete cascade,
  user_id uuid not null default auth.uid() references tg_profiles on delete cascade,
  emoji text not null,
  primary key (message_id, user_id, emoji)
);
alter table tg_reactions replica identity full;

-- ---------- helper checks ----------
create or replace function tg_is_member(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from tg_members where conversation_id = cid and user_id = auth.uid())
$$;

-- In channels only owners/admins can post; in chats and groups every member can.
create or replace function tg_can_post(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from tg_members m join tg_conversations c on c.id = m.conversation_id
    where m.conversation_id = cid and m.user_id = auth.uid()
      and (c.kind <> 'channel' or m.role in ('owner','admin')))
$$;

-- ---------- security rules ----------
alter table tg_profiles enable row level security;
alter table tg_conversations enable row level security;
alter table tg_members enable row level security;
alter table tg_messages enable row level security;
alter table tg_reactions enable row level security;

drop policy if exists "tg_profiles readable" on tg_profiles;
create policy "tg_profiles readable" on tg_profiles for select to authenticated using (true);
drop policy if exists "own profile update" on tg_profiles;
create policy "own profile update" on tg_profiles for update to authenticated using (id = auth.uid());

drop policy if exists "tg_members see chats" on tg_conversations;
create policy "tg_members see chats" on tg_conversations for select to authenticated
  using (tg_is_member(id) or kind = 'channel');

drop policy if exists "tg_members see tg_members" on tg_members;
create policy "tg_members see tg_members" on tg_members for select to authenticated
  using (tg_is_member(conversation_id));

drop policy if exists "tg_members read tg_messages" on tg_messages;
create policy "tg_members read tg_messages" on tg_messages for select to authenticated
  using (tg_is_member(conversation_id));
drop policy if exists "tg_members send tg_messages" on tg_messages;
create policy "tg_members send tg_messages" on tg_messages for insert to authenticated
  with check (sender_id = auth.uid() and tg_can_post(conversation_id));
drop policy if exists "edit own tg_messages" on tg_messages;
create policy "edit own tg_messages" on tg_messages for update to authenticated
  using (sender_id = auth.uid()) with check (sender_id = auth.uid());

drop policy if exists "tg_members see tg_reactions" on tg_reactions;
create policy "tg_members see tg_reactions" on tg_reactions for select to authenticated
  using (tg_is_member(conversation_id));
drop policy if exists "tg_members react" on tg_reactions;
create policy "tg_members react" on tg_reactions for insert to authenticated
  with check (user_id = auth.uid() and tg_is_member(conversation_id)
    and exists (select 1 from tg_messages m where m.id = message_id and m.conversation_id = tg_reactions.conversation_id));
drop policy if exists "remove own reaction" on tg_reactions;
create policy "remove own reaction" on tg_reactions for delete to authenticated
  using (user_id = auth.uid());

-- ---------- profile auto-created at signup (email or Google) ----------
create or replace function tg_handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into tg_profiles (id, username, display_name, avatar_url)
  values (
    new.id,
    'user_' || substr(replace(new.id::text, '-', ''), 1, 8),
    coalesce(nullif(new.raw_user_meta_data->>'display_name', ''),
             new.raw_user_meta_data->>'full_name',
             split_part(new.email, '@', 1)),
    new.raw_user_meta_data->>'avatar_url')
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists tg_on_auth_user_created on auth.users;
create trigger tg_on_auth_user_created after insert on auth.users
  for each row execute function tg_handle_new_user();

-- ---------- chat actions ----------
create or replace function tg_create_direct(other uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select c.id into cid from tg_conversations c
   where c.kind = 'direct'
     and exists (select 1 from tg_members where conversation_id = c.id and user_id = auth.uid())
     and exists (select 1 from tg_members where conversation_id = c.id and user_id = other)
   limit 1;
  if cid is null then
    insert into tg_conversations (kind, created_by) values ('direct', auth.uid()) returning id into cid;
    insert into tg_members (conversation_id, user_id, role)
      values (cid, auth.uid(), 'owner'), (cid, other, 'member')
      on conflict do nothing;
  end if;
  return cid;
end $$;

create or replace function tg_create_group(title text, member_ids uuid[]) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  insert into tg_conversations (kind, title, created_by) values ('group', title, auth.uid()) returning id into cid;
  insert into tg_members (conversation_id, user_id, role) values (cid, auth.uid(), 'owner');
  insert into tg_members (conversation_id, user_id)
    select distinct cid, u from unnest(member_ids) as u where u <> auth.uid();
  return cid;
end $$;

create or replace function tg_create_channel(title text, description text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  insert into tg_conversations (kind, title, description, created_by)
    values ('channel', title, description, auth.uid()) returning id into cid;
  insert into tg_members (conversation_id, user_id, role) values (cid, auth.uid(), 'owner');
  return cid;
end $$;

create or replace function tg_join_channel(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from tg_conversations where id = cid and kind = 'channel') then
    raise exception 'not a channel';
  end if;
  insert into tg_members (conversation_id, user_id) values (cid, auth.uid()) on conflict do nothing;
end $$;

create or replace function tg_leave_chat(cid uuid) returns void
language sql security definer set search_path = public as $$
  delete from tg_members where conversation_id = cid and user_id = auth.uid()
$$;

create or replace function tg_mark_read(cid uuid) returns void
language sql security definer set search_path = public as $$
  update tg_members set last_read_at = now() where conversation_id = cid and user_id = auth.uid()
$$;



-- ---------- v2: onboarding, online status, saved messages, pins/mutes ----------
alter table tg_profiles add column if not exists onboarded boolean not null default false;
alter table tg_profiles add column if not exists last_seen timestamptz default now();
alter table tg_conversations drop constraint if exists tg_conversations_kind_check;
alter table tg_conversations add constraint tg_conversations_kind_check
  check (kind in ('direct','group','channel','saved'));
alter table tg_members add column if not exists pinned boolean not null default false;
alter table tg_members add column if not exists muted boolean not null default false;

create or replace function tg_touch() returns void
language sql security definer set search_path = public as $$
  update tg_profiles set last_seen = now() where id = auth.uid()
$$;

create or replace function tg_ensure_profile() returns void
language sql security definer set search_path = public as $$
  insert into tg_profiles (id, username, display_name, avatar_url)
  select u.id, 'user_' || substr(replace(u.id::text, '-', ''), 1, 8),
         coalesce(nullif(u.raw_user_meta_data->>'display_name', ''), u.raw_user_meta_data->>'full_name', split_part(u.email, '@', 1)),
         u.raw_user_meta_data->>'avatar_url'
  from auth.users u where u.id = auth.uid()
  on conflict (id) do nothing
$$;

create or replace function tg_get_saved() returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select c.id into cid from tg_conversations c
    join tg_members m on m.conversation_id = c.id and m.user_id = auth.uid()
    where c.kind = 'saved' limit 1;
  if cid is null then
    insert into tg_conversations (kind, title, created_by) values ('saved', 'Saved Messages', auth.uid())
      returning id into cid;
    insert into tg_members (conversation_id, user_id, role, pinned) values (cid, auth.uid(), 'owner', true);
  end if;
  return cid;
end $$;

create or replace function tg_set_chat_flags(cid uuid, pin boolean default null, mute boolean default null)
returns void language sql security definer set search_path = public as $$
  update tg_members set pinned = coalesce(pin, pinned), muted = coalesce(mute, muted)
  where conversation_id = cid and user_id = auth.uid()
$$;

drop function if exists tg_my_chats();
create or replace function tg_my_chats()
returns table (id uuid, kind text, title text, avatar_url text, last_body text,
               last_at timestamptz, unread bigint, pinned boolean, muted boolean,
               partner_id uuid, partner_seen timestamptz, last_mine boolean, last_read boolean)
language sql stable security definer set search_path = public as $$
  select * from (
    select c.id, c.kind,
      case when c.kind = 'direct' then coalesce(p.display_name, p.username)
           when c.kind = 'saved' then 'Saved Messages'
           else c.title end as title,
      case when c.kind = 'direct' then p.avatar_url end as avatar_url,
      case when lm.id is null then null
           when lm.deleted then 'Message deleted'
           when lm.image_url is not null and coalesce(lm.body,'') = '' then 'Photo'
           when lm.file_url is not null and coalesce(lm.body,'') = '' then coalesce(lm.file_name, 'File')
           else lm.body end as last_body,
      coalesce(lm.created_at, c.created_at) as last_at,
      (select count(*) from tg_messages m
        where m.conversation_id = c.id and m.created_at > me.last_read_at
          and m.sender_id <> auth.uid() and not m.deleted) as unread,
      me.pinned, me.muted,
      p.id as partner_id, p.last_seen as partner_seen,
      coalesce(lm.sender_id = auth.uid(), false) as last_mine,
      coalesce(o.last_read_at >= lm.created_at, false) as last_read
    from tg_conversations c
    join tg_members me on me.conversation_id = c.id and me.user_id = auth.uid()
    left join tg_members o on c.kind = 'direct' and o.conversation_id = c.id and o.user_id <> auth.uid()
    left join tg_profiles p on p.id = o.user_id
    left join lateral (
      select m.id, m.body, m.image_url, m.file_url, m.file_name, m.deleted, m.created_at, m.sender_id from tg_messages m
      where m.conversation_id = c.id order by m.created_at desc limit 1) lm on true
  ) t order by pinned desc, last_at desc
$$;

-- ---------- v2: contacts ----------
create table if not exists tg_contacts (
  owner_id uuid not null default auth.uid() references tg_profiles on delete cascade,
  contact_id uuid not null references tg_profiles on delete cascade,
  primary key (owner_id, contact_id)
);
alter table tg_contacts enable row level security;
drop policy if exists "own contacts" on tg_contacts;
create policy "own contacts" on tg_contacts for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- ---------- v2: stories (last 24 hours; you see stories of people in your contacts) ----------
create table if not exists tg_stories (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references tg_profiles on delete cascade,
  image_url text not null,
  caption text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours'
);
create table if not exists tg_story_views (
  story_id bigint not null references tg_stories on delete cascade,
  viewer_id uuid not null default auth.uid() references tg_profiles on delete cascade,
  primary key (story_id, viewer_id)
);
alter table tg_stories enable row level security;
alter table tg_story_views enable row level security;
drop policy if exists "see stories" on tg_stories;
create policy "see stories" on tg_stories for select to authenticated
  using (expires_at > now() and (user_id = auth.uid() or exists (
    select 1 from tg_contacts c where c.owner_id = auth.uid() and c.contact_id = tg_stories.user_id)));
drop policy if exists "post stories" on tg_stories;
create policy "post stories" on tg_stories for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "delete own stories" on tg_stories;
create policy "delete own stories" on tg_stories for delete to authenticated using (user_id = auth.uid());
drop policy if exists "record story view" on tg_story_views;
create policy "record story view" on tg_story_views for insert to authenticated with check (viewer_id = auth.uid());
drop policy if exists "see story views" on tg_story_views;
create policy "see story views" on tg_story_views for select to authenticated
  using (viewer_id = auth.uid() or exists (
    select 1 from tg_stories s where s.id = story_id and s.user_id = auth.uid()));

-- ---------- v2: chat folders ----------
create table if not exists tg_folders (
  id bigint generated always as identity primary key,
  owner_id uuid not null default auth.uid() references tg_profiles on delete cascade,
  name text not null,
  created_at timestamptz default now()
);
create table if not exists tg_folder_chats (
  folder_id bigint not null references tg_folders on delete cascade,
  conversation_id uuid not null references tg_conversations on delete cascade,
  primary key (folder_id, conversation_id)
);
alter table tg_folders enable row level security;
alter table tg_folder_chats enable row level security;
drop policy if exists "own folders" on tg_folders;
create policy "own folders" on tg_folders for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
drop policy if exists "own folder chats" on tg_folder_chats;
create policy "own folder chats" on tg_folder_chats for all to authenticated
  using (exists (select 1 from tg_folders f where f.id = folder_id and f.owner_id = auth.uid()))
  with check (exists (select 1 from tg_folders f where f.id = folder_id and f.owner_id = auth.uid())
              and tg_is_member(conversation_id));

-- ---------- file storage (profile pictures + photos in chats) ----------
insert into storage.buckets (id, name, public)
  values ('tg-avatars', 'tg-avatars', true), ('tg-media', 'tg-media', true)
  on conflict (id) do nothing;

drop policy if exists "teenigram upload own files" on storage.objects;
create policy "teenigram upload own files" on storage.objects for insert to authenticated
  with check (bucket_id in ('tg-avatars','tg-media') and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "teenigram update own files" on storage.objects;
create policy "teenigram update own files" on storage.objects for update to authenticated
  using (bucket_id in ('tg-avatars','tg-media') and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "teenigram read files" on storage.objects;
create policy "teenigram read files" on storage.objects for select
  using (bucket_id in ('tg-avatars','tg-media'));

-- ---------- realtime ----------
do $$
declare t text;
begin
  foreach t in array array['tg_messages','tg_reactions','tg_members'] loop
    begin
      execute format('alter publication supabase_realtime add table %I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ---------- profiles for accounts that already existed before this setup ----------
insert into tg_profiles (id, username, display_name, avatar_url)
select u.id,
       'user_' || substr(replace(u.id::text, '-', ''), 1, 8),
       coalesce(nullif(u.raw_user_meta_data->>'display_name', ''),
                u.raw_user_meta_data->>'full_name',
                split_part(u.email, '@', 1)),
       u.raw_user_meta_data->>'avatar_url'
from auth.users u
on conflict (id) do nothing;

-- ---------- v3: Explore posts, reactions, reports, notifications and call history ----------
create table if not exists tg_posts (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references tg_profiles(id) on delete cascade,
  body text not null default '',
  image_url text,
  category text not null default 'General',
  visibility text not null default 'public' check (visibility in ('public','contacts')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint tg_posts_content_check check (length(body) <= 5000)
);
alter table tg_posts add column if not exists category text not null default 'General';
create index if not exists tg_posts_created_idx on tg_posts(created_at desc);
create table if not exists tg_post_reactions (
  post_id bigint not null references tg_posts(id) on delete cascade,
  user_id uuid not null default auth.uid() references tg_profiles(id) on delete cascade,
  emoji text not null default '💜',
  created_at timestamptz not null default now(),
  primary key(post_id,user_id,emoji)
);
create table if not exists tg_reports (
  id bigint generated always as identity primary key,
  reporter_id uuid not null default auth.uid() references tg_profiles(id) on delete cascade,
  target_type text not null check (target_type in ('user','post','message','group','channel')),
  target_id text not null,
  reason text not null,
  details text,
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now()
);
create table if not exists tg_notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references tg_profiles(id) on delete cascade,
  title text not null,
  body text not null default '',
  notification_type text not null default 'general',
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists tg_notifications_user_idx on tg_notifications(user_id,created_at desc);
create table if not exists tg_call_logs (
  id bigint generated always as identity primary key,
  caller_id uuid not null references tg_profiles(id) on delete cascade,
  peer_id uuid not null references tg_profiles(id) on delete cascade,
  call_type text not null check (call_type in ('audio','video')),
  direction text not null check (direction in ('incoming','outgoing')),
  status text not null check (status in ('missed','declined','completed','cancelled')),
  duration_seconds integer not null default 0,
  created_at timestamptz not null default now()
);

alter table tg_posts enable row level security;
alter table tg_post_reactions enable row level security;
alter table tg_reports enable row level security;
alter table tg_notifications enable row level security;
alter table tg_call_logs enable row level security;

drop policy if exists "tg_posts_read_public_or_contacts" on tg_posts;
create policy "tg_posts_read_public_or_contacts" on tg_posts for select to authenticated
using (visibility = 'public' or user_id = auth.uid() or exists (
  select 1 from tg_contacts c where c.owner_id = auth.uid() and c.contact_id = tg_posts.user_id
));
drop policy if exists "tg_posts_create_own" on tg_posts;
create policy "tg_posts_create_own" on tg_posts for insert to authenticated
with check (user_id = auth.uid());
drop policy if exists "tg_posts_update_own" on tg_posts;
create policy "tg_posts_update_own" on tg_posts for update to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "tg_posts_delete_own" on tg_posts;
create policy "tg_posts_delete_own" on tg_posts for delete to authenticated using (user_id = auth.uid());

drop policy if exists "tg_post_reactions_read" on tg_post_reactions;
create policy "tg_post_reactions_read" on tg_post_reactions for select to authenticated using (true);
drop policy if exists "tg_post_reactions_add_own" on tg_post_reactions;
create policy "tg_post_reactions_add_own" on tg_post_reactions for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "tg_post_reactions_remove_own" on tg_post_reactions;
create policy "tg_post_reactions_remove_own" on tg_post_reactions for delete to authenticated using (user_id = auth.uid());

drop policy if exists "tg_reports_create_own" on tg_reports;
create policy "tg_reports_create_own" on tg_reports for insert to authenticated with check (reporter_id = auth.uid());
drop policy if exists "tg_reports_read_own" on tg_reports;
create policy "tg_reports_read_own" on tg_reports for select to authenticated using (reporter_id = auth.uid());

drop policy if exists "tg_notifications_read_own" on tg_notifications;
create policy "tg_notifications_read_own" on tg_notifications for select to authenticated using (user_id = auth.uid());
drop policy if exists "tg_notifications_update_own" on tg_notifications;
create policy "tg_notifications_update_own" on tg_notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "tg_call_logs_read_participant" on tg_call_logs;
create policy "tg_call_logs_read_participant" on tg_call_logs for select to authenticated using (caller_id = auth.uid() or peer_id = auth.uid());

-- Add Explore and communication records to Realtime where supported.
do $$ begin
  alter publication supabase_realtime add table tg_posts;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table tg_notifications;
exception when duplicate_object then null; end $$;

-- ---------- v4: user blocking ----------
create table if not exists tg_blocks (
  blocker_id uuid not null default auth.uid() references tg_profiles(id) on delete cascade,
  blocked_id uuid not null references tg_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(blocker_id,blocked_id),
  constraint tg_blocks_no_self check (blocker_id <> blocked_id)
);
alter table tg_blocks enable row level security;
drop policy if exists "tg_blocks_manage_own" on tg_blocks;
create policy "tg_blocks_manage_own" on tg_blocks for all to authenticated
using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

create or replace function tg_create_direct(other uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if other = auth.uid() then raise exception 'cannot message yourself'; end if;
  if exists (select 1 from tg_blocks where (blocker_id = auth.uid() and blocked_id = other) or (blocker_id = other and blocked_id = auth.uid())) then
    raise exception 'messaging is unavailable for this account';
  end if;
  select c.id into cid from tg_conversations c
   where c.kind = 'direct'
     and exists (select 1 from tg_members where conversation_id = c.id and user_id = auth.uid())
     and exists (select 1 from tg_members where conversation_id = c.id and user_id = other)
   limit 1;
  if cid is null then
    insert into tg_conversations (kind, created_by) values ('direct', auth.uid()) returning id into cid;
    insert into tg_members (conversation_id, user_id, role) values (cid, auth.uid(), 'owner'), (cid, other, 'member') on conflict do nothing;
  end if;
  return cid;
end $$;

-- Notification preferences are private to each account.
alter table tg_profiles add column if not exists notification_preferences jsonb not null default '{\"messages\":true,\"groups\":true,\"channels\":true,\"stories\":true,\"calls\":true}'::jsonb;

-- Create in-app notifications for newly received messages.
create or replace function tg_notify_new_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  recipient record;
  chat_title text;
  preview text;
begin
  select coalesce(c.title, p.display_name, 'New message') into chat_title
  from tg_conversations c
  left join tg_members other_member on other_member.conversation_id = c.id and other_member.user_id <> new.sender_id
  left join tg_profiles p on p.id = other_member.user_id
  where c.id = new.conversation_id
  limit 1;
  preview := coalesce(nullif(new.body, ''), case when new.image_url is not null then 'Sent a photo' else 'New message' end);
  for recipient in
    select m.user_id, p.notification_preferences
    from tg_members m join tg_profiles p on p.id = m.user_id
    where m.conversation_id = new.conversation_id and m.user_id <> new.sender_id
      and not exists (select 1 from tg_blocks b where (b.blocker_id = m.user_id and b.blocked_id = new.sender_id) or (b.blocker_id = new.sender_id and b.blocked_id = m.user_id))
  loop
    if coalesce((recipient.notification_preferences->>'messages')::boolean, true) then
      insert into tg_notifications(user_id,title,body,notification_type,data)
      values(recipient.user_id, coalesce(chat_title,'New message'), left(preview,180), 'message', jsonb_build_object('conversation_id',new.conversation_id));
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists tg_message_notification on tg_messages;
create trigger tg_message_notification after insert on tg_messages
for each row execute function tg_notify_new_message();

-- Message attachments (files in addition to photos) are created near the base message table.

-- Respect blocks in existing one-to-one chats as well as new chat creation.
create or replace function tg_can_post(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from tg_members m
    join tg_conversations c on c.id = m.conversation_id
    where m.conversation_id = cid
      and m.user_id = auth.uid()
      and (c.kind <> 'channel' or m.role in ('owner','admin'))
      and (
        c.kind <> 'direct' or not exists (
          select 1
          from tg_members peer
          join tg_blocks b on
            (b.blocker_id = auth.uid() and b.blocked_id = peer.user_id)
            or (b.blocker_id = peer.user_id and b.blocked_id = auth.uid())
          where peer.conversation_id = cid and peer.user_id <> auth.uid()
        )
      )
  )
$$;

-- ---------- v5: security fixes and account deletion ----------
-- A sender must not be able to move a message into another chat.
create or replace function tg_lock_message() returns trigger language plpgsql as $$
begin
  if new.conversation_id <> old.conversation_id or new.sender_id <> old.sender_id
     or new.created_at is distinct from old.created_at then
    raise exception 'message origin cannot be changed';
  end if;
  return new;
end $$;
drop trigger if exists tg_message_lock on tg_messages;
create trigger tg_message_lock before update on tg_messages for each row execute function tg_lock_message();

-- "Contacts only" means people the AUTHOR added, not anyone who added the author.
create or replace function tg_added_me(author uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from tg_contacts where owner_id = author and contact_id = auth.uid())
    and not exists (select 1 from tg_blocks where (blocker_id = author and blocked_id = auth.uid())
                                               or (blocker_id = auth.uid() and blocked_id = author))
$$;
drop policy if exists "tg_posts_read_public_or_contacts" on tg_posts;
create policy "tg_posts_read_public_or_contacts" on tg_posts for select to authenticated
  using (visibility = 'public' or user_id = auth.uid() or tg_added_me(user_id));
drop policy if exists "see stories" on tg_stories;
create policy "see stories" on tg_stories for select to authenticated
  using (expires_at > now() and (user_id = auth.uid() or (tg_added_me(user_id) and exists (
    select 1 from tg_contacts c where c.owner_id = auth.uid() and c.contact_id = tg_stories.user_id))));

-- Stop anyone listing every uploaded file. Owners can list and delete their own.
drop policy if exists "teenigram read files" on storage.objects;
drop policy if exists "teenigram read own files" on storage.objects;
create policy "teenigram read own files" on storage.objects for select to authenticated
  using (bucket_id in ('tg-avatars','tg-media') and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "teenigram delete own files" on storage.objects;
create policy "teenigram delete own files" on storage.objects for delete to authenticated
  using (bucket_id in ('tg-avatars','tg-media') and (storage.foldername(name))[1] = auth.uid()::text);

-- Blocked people cannot pull each other into new groups.
create or replace function tg_create_group(title text, member_ids uuid[]) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  insert into tg_conversations (kind, title, created_by) values ('group', title, auth.uid()) returning id into cid;
  insert into tg_members (conversation_id, user_id, role) values (cid, auth.uid(), 'owner');
  insert into tg_members (conversation_id, user_id)
    select distinct cid, u from unnest(member_ids) as u
    where u <> auth.uid() and not exists (select 1 from tg_blocks b
      where (b.blocker_id = u and b.blocked_id = auth.uid()) or (b.blocker_id = auth.uid() and b.blocked_id = u));
  return cid;
end $$;

-- Correct sender title, respect mute and per-category preferences.
create or replace function tg_notify_new_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; t text; cat text;
begin
  select kind, title into k, t from tg_conversations where id = new.conversation_id;
  if k = 'direct' then
    select coalesce(display_name, username) into t from tg_profiles where id = new.sender_id;
  end if;
  cat := case k when 'group' then 'groups' when 'channel' then 'channels' else 'messages' end;
  insert into tg_notifications(user_id, title, body, notification_type, data)
  select m.user_id, coalesce(t, 'Teenigram'), 'New message', 'message',
         jsonb_build_object('conversation_id', new.conversation_id)
  from tg_members m join tg_profiles p on p.id = m.user_id
  where m.conversation_id = new.conversation_id and m.user_id <> new.sender_id and not m.muted
    and coalesce((p.notification_preferences->>cat)::boolean, true)
    and not exists (select 1 from tg_blocks b where (b.blocker_id = m.user_id and b.blocked_id = new.sender_id)
                                                 or (b.blocker_id = new.sender_id and b.blocked_id = m.user_id));
  return new;
end $$;

create or replace function tg_delete_account() returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from tg_conversations c where c.kind in ('direct','saved')
    and exists (select 1 from tg_members m where m.conversation_id = c.id and m.user_id = me);
  update tg_messages set reply_to = null
    where reply_to in (select id from tg_messages where sender_id = me);
  delete from tg_messages where sender_id = me;
  update tg_conversations set created_by = null where created_by = me;
  delete from tg_members where user_id = me;
  -- hand over groups and channels left without an owner or admin
  update tg_members m set role = 'owner'
    where (m.conversation_id, m.user_id) in (
      select distinct on (x.conversation_id) x.conversation_id, x.user_id from tg_members x
      where not exists (select 1 from tg_members a where a.conversation_id = x.conversation_id and a.role in ('owner','admin'))
      order by x.conversation_id, x.user_id);
  delete from tg_conversations c where not exists (select 1 from tg_members m where m.conversation_id = c.id);
  delete from auth.users where id = me;
end $$;
revoke execute on function tg_delete_account() from public, anon;
grant execute on function tg_delete_account() to authenticated;
