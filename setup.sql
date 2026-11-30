-- MVK R5 election: candidates table, own-only edit rules, and photo/video storage

create table if not exists public.candidates (
  id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 30),
  tagline text not null check (char_length(tagline) between 1 and 80),
  cp text check (cp is null or char_length(cp) <= 20),
  online text check (online is null or char_length(online) <= 60),
  why text check (why is null or char_length(why) <= 600),
  promises text[] not null default '{}' check (coalesce(array_length(promises, 1), 0) <= 3),
  events text check (events is null or char_length(events) <= 140),
  focus text[] not null default '{}' check (coalesce(array_length(focus, 1), 0) <= 3),
  video_url text check (video_url is null or video_url ~ '^https://'),
  photo_path text,
  video_path text,
  shots jsonb not null default '[]'::jsonb check (jsonb_typeof(shots) = 'array' and jsonb_array_length(shots) <= 6),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.candidates enable row level security;

grant select on public.candidates to anon, authenticated;
grant insert, update, delete on public.candidates to authenticated;

drop policy if exists "Anyone can read candidates" on public.candidates;
create policy "Anyone can read candidates" on public.candidates
  for select using (true);

drop policy if exists "Add your own candidacy" on public.candidates;
create policy "Add your own candidacy" on public.candidates
  for insert to authenticated with check (id = auth.uid());

drop policy if exists "Edit your own candidacy" on public.candidates;
create policy "Edit your own candidacy" on public.candidates
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "Withdraw your own candidacy" on public.candidates;
create policy "Withdraw your own candidacy" on public.candidates
  for delete to authenticated using (id = auth.uid());

-- live updates on the wall
do $$ begin
  alter publication supabase_realtime add table public.candidates;
exception when duplicate_object then null; end $$;

-- storage for profile pics, screenshots and campaign videos (50 MB per file)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 52428800,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/quicktime','video/webm','video/x-m4v','video/3gpp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Upload to your own folder" on storage.objects;
create policy "Upload to your own folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "See your own files" on storage.objects;
create policy "See your own files" on storage.objects
  for select to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Delete your own files" on storage.objects;
create policy "Delete your own files" on storage.objects
  for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
