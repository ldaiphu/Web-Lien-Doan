-- "Tình trạng web" on the admin page: bytes of every file in storage, for masters only
-- (null for everyone else), so the free plan's 1 GB can be watched from a phone.
create or replace function public.storage_usage()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select case when coalesce(public.is_master(), false)
    then coalesce(sum((o.metadata ->> 'size')::bigint), 0)
  end
  from storage.objects o;
$$;

revoke all on function public.storage_usage() from public, anon;
grant execute on function public.storage_usage() to authenticated;
