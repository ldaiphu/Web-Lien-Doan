-- Visitors (anon) read published posts without calling is_admin(), which anon
-- may not execute; signed-in users keep "published or admin".
alter policy posts_read on public.posts to authenticated;
create policy posts_read_public on public.posts
  for select to anon using (published);
