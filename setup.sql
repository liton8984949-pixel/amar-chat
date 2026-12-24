create table public.presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen timestamptz not null default now()
);
create table public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.presence enable row level security;
alter table public.admins enable row level security;

create function public.ping() returns void
language sql security definer set search_path = '' as $$
  insert into public.presence (user_id, last_seen)
  select auth.uid(), now() where auth.uid() is not null
  on conflict (user_id) do update set last_seen = now();
$$;

create function public.admin_users()
returns table (name text, email text, created_at timestamptz,
               last_login timestamptz, last_seen timestamptz, online boolean)
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.admins a where a.user_id = auth.uid()) then
    raise exception 'not admin';
  end if;
  return query
    select (u.raw_user_meta_data->>'name')::text, u.email::text, u.created_at,
           u.last_sign_in_at, p.last_seen,
           coalesce(p.last_seen > now() - interval '90 seconds', false)
    from auth.users u
    left join public.presence p on p.user_id = u.id
    order by p.last_seen desc nulls last;
end;
$$;

revoke execute on function public.ping() from public, anon;
revoke execute on function public.admin_users() from public, anon;
grant execute on function public.ping() to authenticated;
grant execute on function public.admin_users() to authenticated;

insert into public.admins (user_id)
select id from auth.users where email = 'hasagf898@gmail.com';
