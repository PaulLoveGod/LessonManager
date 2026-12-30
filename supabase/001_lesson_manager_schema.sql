-- 레슨 매니저 (lesson manager) cloud schema. Every table is prefixed lm_ so it stays apart from anything else in this project.

-- ---------- profiles ----------
create table public.lm_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  name text,
  role text not null default '회원' check (role in ('관리자','회원')),
  approved boolean not null default true,
  share_slug text not null unique default substr(replace(gen_random_uuid()::text,'-',''),1,16),
  created_at timestamptz not null default now()
);
alter table public.lm_profiles enable row level security;

create or replace function public.lm_is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.lm_profiles where id = (select auth.uid()) and role = '관리자') $$;
revoke all on function public.lm_is_admin() from public, anon;
grant execute on function public.lm_is_admin() to authenticated;

create policy lm_profiles_select on public.lm_profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.lm_is_admin()));
create policy lm_profiles_update on public.lm_profiles for update to authenticated
  using (id = (select auth.uid()) or (select public.lm_is_admin()))
  with check (id = (select auth.uid()) or (select public.lm_is_admin()));

-- non-admins may change only their own name and share link; at least one admin always stays
create or replace function public.lm_profiles_guard()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  new.id := old.id; new.email := old.email; new.created_at := old.created_at;
  if not public.lm_is_admin() then
    new.role := old.role; new.approved := old.approved;
  end if;
  if old.role = '관리자' and new.role <> '관리자'
     and not exists(select 1 from public.lm_profiles where role = '관리자' and id <> old.id) then
    raise exception '관리자가 한 명은 있어야 합니다.';
  end if;
  if new.share_slug !~ '^[a-z0-9]{12,32}$' then new.share_slug := old.share_slug; end if;
  return new;
end $$;
create trigger lm_profiles_guard before update on public.lm_profiles
  for each row execute function public.lm_profiles_guard();

-- new sign-up -> profile (the first person becomes 관리자)
create or replace function public.lm_handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.lm_profiles (id, email, name, role)
  values (new.id, new.email,
          coalesce(nullif(new.raw_user_meta_data->>'name',''), nullif(new.raw_user_meta_data->>'full_name',''), split_part(new.email,'@',1)),
          case when exists(select 1 from public.lm_profiles where role = '관리자') then '회원' else '관리자' end)
  on conflict (id) do nothing;
  return new;
end $$;
create trigger lm_on_auth_user_created after insert on auth.users
  for each row execute function public.lm_handle_new_user();

-- ---------- per-user settings ----------
create table public.lm_settings (
  owner_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.lm_settings enable row level security;
create policy lm_settings_owner on public.lm_settings for all to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));

-- ---------- collections (one row per record, the record kept as jsonb) ----------
do $$
declare t text;
begin
  foreach t in array array['lm_lessons','lm_members','lm_companies','lm_places','lm_categories','lm_blocks','lm_bookings'] loop
    execute format($f$
      create table public.%1$I (
        owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
        id text not null check (length(id) between 1 and 64),
        data jsonb not null,
        created_at timestamptz not null default now(),
        updated_at timestamptz not null default now(),
        primary key (owner_id, id)
      );
      alter table public.%1$I enable row level security;
      create policy %2$I on public.%1$I for all to authenticated
        using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
    $f$, t, t || '_owner');
  end loop;
end $$;
alter table public.lm_lessons add column date text generated always as (data->>'date') stored;
create index lm_lessons_owner_date on public.lm_lessons (owner_id, date);
alter table public.lm_blocks add column date text generated always as (data->>'date') stored;
create index lm_blocks_owner_date on public.lm_blocks (owner_id, date);
alter table public.lm_bookings add column date text generated always as (data->>'date') stored;
alter table public.lm_bookings add column status text generated always as (data->>'status') stored;
create index lm_bookings_owner_date on public.lm_bookings (owner_id, date);

-- ---------- customer chat (share link) ----------
create table public.lm_chat_messages (
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  id text not null check (length(id) between 1 and 64),
  chat_key text not null check (length(chat_key) between 1 and 120),
  sender text not null check (sender in ('customer','me')),
  body text not null check (length(body) between 1 and 2000),
  read boolean not null default false,
  customer_token uuid,
  created_at timestamptz not null default now(),
  primary key (owner_id, id)
);
create index lm_chat_owner_key on public.lm_chat_messages (owner_id, chat_key, created_at);
create index lm_chat_token on public.lm_chat_messages (owner_id, customer_token) where customer_token is not null;
alter table public.lm_chat_messages enable row level security;
create policy lm_chat_owner on public.lm_chat_messages for all to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));

-- ---------- 관리자와 채팅 ----------
create table public.lm_admin_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  sender text not null check (sender in ('me','admin')),
  body text not null check (length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index lm_admin_messages_user on public.lm_admin_messages (user_id, created_at);
alter table public.lm_admin_messages enable row level security;
create policy lm_admin_messages_select on public.lm_admin_messages for select to authenticated
  using (user_id = (select auth.uid()) or (select public.lm_is_admin()));
create policy lm_admin_messages_insert on public.lm_admin_messages for insert to authenticated
  with check ((sender = 'me' and user_id = (select auth.uid())) or (sender = 'admin' and (select public.lm_is_admin())));
create policy lm_admin_messages_delete on public.lm_admin_messages for delete to authenticated
  using (user_id = (select auth.uid()));

-- ---------- public share link: read free slots, book, ask ----------
create or replace function public.lm_share_view(p_slug text, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare o uuid; s jsonb;
begin
  if p_slug !~ '^[a-z0-9]{12,32}$' or p_from !~ '^\d{4}-\d{2}-\d{2}$' or p_to !~ '^\d{4}-\d{2}-\d{2}$' then return null; end if;
  select id into o from public.lm_profiles where share_slug = p_slug and approved;
  if o is null then return null; end if;
  select data into s from public.lm_settings where owner_id = o;
  s := coalesce(s, '{}'::jsonb);
  return jsonb_build_object(
    'settings', jsonb_build_object(
       'patterns', coalesce(s->'patterns', 'null'::jsonb),
       'dayPattern', coalesce((select jsonb_object_agg(k, v) from jsonb_each(coalesce(s->'dayPattern','{}'::jsonb)) as x(k, v) where k between p_from and p_to), '{}'::jsonb),
       'shareBilingual', coalesce(s->'shareBilingual', 'true'::jsonb),
       'shareBrowserNotice', coalesce(s->'shareBrowserNotice', 'false'::jsonb),
       'adminInfo', coalesce((select jsonb_agg(jsonb_build_object('label', e->>'label', 'value', e->>'value'))
                     from jsonb_array_elements(case when jsonb_typeof(s->'adminInfo') = 'array' then s->'adminInfo' else '[]'::jsonb end) e
                     where coalesce((e->>'pub')::boolean, false) and coalesce(e->>'value','') <> ''), '[]'::jsonb)),
    'categories', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.data->>'name') order by c.created_at)
                    from public.lm_categories c where c.owner_id = o and coalesce((c.data->>'active')::boolean, true)), '[]'::jsonb),
    'busy', coalesce((select jsonb_agg(b) from (
        select jsonb_build_object('date', l.date, 'start', l.data->>'start', 'end', l.data->>'end') b
          from public.lm_lessons l where l.owner_id = o and l.date between p_from and p_to and coalesce(l.data->>'status','') <> '취소'
        union all
        select jsonb_build_object('date', k.date, 'start', k.data->>'start', 'end', k.data->>'end')
          from public.lm_blocks k where k.owner_id = o and k.date between p_from and p_to
        union all
        select jsonb_build_object('date', g.date, 'start', g.data->>'start', 'end', g.data->>'end')
          from public.lm_bookings g where g.owner_id = o and g.date between p_from and p_to and g.status = '접수'
      ) q), '[]'::jsonb)
  );
end $$;

create or replace function public.lm_share_book(p_slug text, p_date text, p_start text, p_end text, p_category text, p_name text, p_phone text, p_memo text)
returns text language plpgsql volatile security definer set search_path = ''
as $$
declare o uuid; nid text; a int; b int;
begin
  if p_slug !~ '^[a-z0-9]{12,32}$' or p_date !~ '^\d{4}-\d{2}-\d{2}$' or p_start !~ '^\d{2}:\d{2}$' or p_end !~ '^\d{2}:\d{2}$' then return 'invalid'; end if;
  p_name := btrim(coalesce(p_name,'')); p_phone := btrim(coalesce(p_phone,'')); p_memo := btrim(coalesce(p_memo,''));
  if length(p_name) not between 1 and 60 or length(p_phone) > 40 or length(p_memo) > 300 or length(coalesce(p_category,'')) > 64 then return 'invalid'; end if;
  if p_date::date < (now() at time zone 'Asia/Shanghai')::date - 1 then return 'past'; end if;
  select id into o from public.lm_profiles where share_slug = p_slug and approved;
  if o is null then return 'not_found'; end if;
  if (select count(*) from public.lm_bookings where owner_id = o and status = '접수') >= 300 then return 'full'; end if;
  a := split_part(p_start,':',1)::int*60 + split_part(p_start,':',2)::int;
  b := split_part(p_end,':',1)::int*60 + split_part(p_end,':',2)::int;
  if exists(
    select 1 from (
      select l.data->>'start' s, l.data->>'end' e from public.lm_lessons l where l.owner_id = o and l.date = p_date and coalesce(l.data->>'status','') <> '취소'
      union all select k.data->>'start', k.data->>'end' from public.lm_blocks k where k.owner_id = o and k.date = p_date
      union all select g.data->>'start', g.data->>'end' from public.lm_bookings g where g.owner_id = o and g.date = p_date and g.status = '접수'
    ) x
    where x.s ~ '^\d{1,2}:\d{2}$' and x.e ~ '^\d{1,2}:\d{2}$'
      and (split_part(x.s,':',1)::int*60 + split_part(x.s,':',2)::int) < b
      and (case when (split_part(x.e,':',1)::int*60 + split_part(x.e,':',2)::int) = 0 then 1440 else split_part(x.e,':',1)::int*60 + split_part(x.e,':',2)::int end) > a
  ) then return 'busy'; end if;
  nid := 'bk' || substr(replace(gen_random_uuid()::text,'-',''),1,14);
  insert into public.lm_bookings (owner_id, id, data) values (o, nid, jsonb_build_object(
    'id', nid, 'name', p_name, 'phone', p_phone, 'date', p_date, 'start', p_start, 'end', p_end,
    'categoryId', coalesce(p_category,''), 'memo', p_memo, 'status', '접수', 'at', (extract(epoch from now())*1000)::bigint));
  return 'ok';
end $$;

create or replace function public.lm_share_chat_send(p_slug text, p_name text, p_phone text, p_text text, p_token uuid)
returns text language plpgsql volatile security definer set search_path = ''
as $$
declare o uuid; k text;
begin
  if p_slug !~ '^[a-z0-9]{12,32}$' or p_token is null then return 'invalid'; end if;
  p_name := btrim(coalesce(p_name,'')); p_phone := btrim(coalesce(p_phone,'')); p_text := btrim(coalesce(p_text,''));
  if length(p_name) not between 1 and 60 or length(p_phone) > 40 or length(p_text) not between 1 and 1000 then return 'invalid'; end if;
  select id into o from public.lm_profiles where share_slug = p_slug and approved;
  if o is null then return 'not_found'; end if;
  if (select count(*) from public.lm_chat_messages where owner_id = o and customer_token = p_token and created_at > now() - interval '1 hour') >= 30 then return 'slow_down'; end if;
  select chat_key into k from public.lm_chat_messages where owner_id = o and customer_token = p_token order by created_at limit 1;
  if k is null then k := p_name || case when p_phone <> '' then ' (' || p_phone || ')' else '' end; end if;
  insert into public.lm_chat_messages (owner_id, id, chat_key, sender, body, read, customer_token)
  values (o, 'cm' || substr(replace(gen_random_uuid()::text,'-',''),1,14), k, 'customer', p_text, false, p_token);
  return 'ok';
end $$;

create or replace function public.lm_share_chat_fetch(p_slug text, p_token uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare o uuid; k text;
begin
  if p_slug !~ '^[a-z0-9]{12,32}$' or p_token is null then return '[]'::jsonb; end if;
  select id into o from public.lm_profiles where share_slug = p_slug and approved;
  if o is null then return '[]'::jsonb; end if;
  select chat_key into k from public.lm_chat_messages where owner_id = o and customer_token = p_token order by created_at limit 1;
  if k is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('from', m.sender, 'text', m.body, 'at', (extract(epoch from m.created_at)*1000)::bigint) order by m.created_at)
    from (select * from public.lm_chat_messages where owner_id = o and chat_key = k order by created_at desc limit 200) m), '[]'::jsonb);
end $$;

revoke all on function public.lm_share_view(text,text,text) from public;
revoke all on function public.lm_share_book(text,text,text,text,text,text,text,text) from public;
revoke all on function public.lm_share_chat_send(text,text,text,text,uuid) from public;
revoke all on function public.lm_share_chat_fetch(text,uuid) from public;
grant execute on function public.lm_share_view(text,text,text) to anon, authenticated;
grant execute on function public.lm_share_book(text,text,text,text,text,text,text,text) to anon, authenticated;
grant execute on function public.lm_share_chat_send(text,text,text,text,uuid) to anon, authenticated;
grant execute on function public.lm_share_chat_fetch(text,uuid) to anon, authenticated;
revoke all on function public.lm_handle_new_user() from public, anon, authenticated;
revoke all on function public.lm_profiles_guard() from public, anon, authenticated;

-- live updates for new bookings and chat messages
alter publication supabase_realtime add table public.lm_bookings, public.lm_chat_messages;
