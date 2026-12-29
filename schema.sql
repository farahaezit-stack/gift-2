create extension if not exists pgcrypto with schema extensions;
create table admin(hash text not null);
create table gifts(
  code text primary key, slug text unique not null, name text, pass_hash text not null,
  word_hash text, data jsonb default '{}', fails int default 0, locked_until timestamptz);
alter table admin enable row level security;
alter table gifts enable row level security;
-- غيّر كلمة سر الأدمن قبل ما تشغل
insert into admin values (extensions.crypt('CHANGE-ME-ADMIN', extensions.gen_salt('bf')));

create function admin_create(p_admin text, p_name text) returns json
language plpgsql security definer set search_path=public,extensions as $$
declare c text := encode(gen_random_bytes(8),'hex'); p text := encode(gen_random_bytes(5),'hex');
begin
  if not exists(select 1 from admin where hash=crypt(p_admin,hash)) then perform pg_sleep(1); return null; end if;
  insert into gifts(code,slug,name,pass_hash) values(c, encode(gen_random_bytes(8),'hex'), p_name, crypt(p,gen_salt('bf')));
  return json_build_object('code',c,'password',p);
end $$;

create function client_load(p_code text, p_pass text) returns json
language sql security definer set search_path=public,extensions as $$
  select json_build_object('slug',slug,'data',data) from gifts where code=p_code and pass_hash=crypt(p_pass,pass_hash) $$;

create function client_save(p_code text, p_pass text, p_word text, p_data jsonb) returns boolean
language plpgsql security definer set search_path=public,extensions as $$
begin
  update gifts set data=p_data, fails=0, locked_until=null,
    word_hash=case when p_word<>'' then crypt(lower(trim(p_word)),gen_salt('bf')) else word_hash end
  where code=p_code and pass_hash=crypt(p_pass,pass_hash);
  return found;
end $$;

-- 10 محاولات غلط = قفل 10 دقايق
create function open_gift(p_slug text, p_word text) returns jsonb
language plpgsql security definer set search_path=public,extensions as $$
declare g gifts;
begin
  select * into g from gifts where slug=p_slug for update;
  if g.word_hash is null or g.locked_until>now() then return null; end if;
  if g.word_hash=crypt(lower(trim(p_word)),g.word_hash) then
    update gifts set fails=0 where code=g.code; return g.data;
  end if;
  update gifts set fails=case when fails>=9 then 0 else fails+1 end,
    locked_until=case when fails>=9 then now()+interval '10 minutes' end where code=g.code;
  return null;
end $$;

create function is_slug(s text) returns boolean language sql security definer set search_path=public as
$$ select exists(select 1 from gifts where slug=s) $$;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('media','media',true,10485760,array['image/*','audio/*']);
create policy up on storage.objects for insert to anon
with check (bucket_id='media' and public.is_slug((storage.foldername(name))[1]));
