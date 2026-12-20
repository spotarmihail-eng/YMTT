-- Вставь весь этот файл в Supabase: SQL Editor -> New query -> Run

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  login text not null check (login ~ '^[A-Za-z0-9_]{3,20}$'),
  is_admin boolean not null default false
);
create unique index profiles_login_key on public.profiles (lower(login));

create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, login) values (new.id, new.raw_user_meta_data->>'login');
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.ratings (
  user_id uuid not null references public.profiles(id) on delete cascade,
  streamer text not null check (streamer ~ '^[a-z0-9_]{2,30}$'),
  stars int not null check (stars between 1 and 5),
  updated_at timestamptz not null default now(),
  primary key (user_id, streamer)
);

create table public.comments (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  streamer text not null check (streamer ~ '^[a-z0-9_]{2,30}$'),
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);

create view public.rating_counts with (security_invoker = true) as
  select streamer, stars, count(*)::int as n from public.ratings group by streamer, stars;
grant select on public.rating_counts to anon, authenticated;

alter table public.profiles enable row level security;
alter table public.ratings  enable row level security;
alter table public.comments enable row level security;

create policy "profiles read" on public.profiles for select using (true);
create policy "ratings read" on public.ratings for select using (true);
create policy "ratings insert own" on public.ratings for insert to authenticated with check (auth.uid() = user_id);
create policy "ratings update own" on public.ratings for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "comments read" on public.comments for select using (true);
create policy "comments insert own" on public.comments for insert to authenticated with check (auth.uid() = user_id);
create policy "comments delete own or admin" on public.comments for delete to authenticated
  using (auth.uid() = user_id or exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_admin));

alter publication supabase_realtime add table public.ratings, public.comments;

-- Чтобы стать админом (удалять любые комменты), после регистрации выполни, подставив свой логин:
-- update public.profiles set is_admin = true where lower(login) = lower('ТВОЙ_ЛОГИН');
