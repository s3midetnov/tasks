-- =====================================================================
--  Задачи: схема базы для Supabase
--  Как применить: Supabase → SQL Editor → New query → вставить весь файл → Run.
--  Файл можно запускать повторно: он ничего не удаляет.
-- =====================================================================

-- ---------- Таблицы ----------

-- Опубликованные задачи (их видят все)
create table if not exists public.tasks (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (char_length(trim(title)) between 1 and 120),
  description text not null default '' check (char_length(description) <= 4000),
  author      text check (char_length(author) <= 60),
  created_at  timestamptz not null default now()
);

-- Опубликованные дополнения к задачам (их видят все)
create table if not exists public.task_notes (
  id         uuid primary key default gen_random_uuid(),
  task_id    uuid not null references public.tasks(id) on delete cascade,
  body       text not null check (char_length(trim(body)) between 1 and 4000),
  author     text check (char_length(author) <= 60),
  created_at timestamptz not null default now()
);
create index if not exists task_notes_task_id_idx on public.task_notes(task_id);

-- Предложения от гостей: ждут одобрения админа (гости их НЕ видят)
create table if not exists public.suggestions (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null check (kind in ('task', 'note')),   -- новая задача / дополнение
  task_id     uuid references public.tasks(id) on delete cascade,
  title       text check (char_length(title) <= 120),
  body        text not null default '' check (char_length(body) <= 4000),
  author      text check (char_length(author) <= 60),
  status      text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz,
  constraint suggestion_shape check (
       (kind = 'task' and task_id is null and char_length(trim(coalesce(title, ''))) >= 1)
    or (kind = 'note' and task_id is not null and char_length(trim(body)) >= 1)
  )
);
create index if not exists suggestions_status_idx on public.suggestions(status, created_at);

-- Кто админ. Заполняется вручную (см. README, шаг 3)
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- ---------- "Solved" status (safe to re-run) ----------

alter table public.tasks
  add column if not exists solved_at timestamptz,
  add column if not exists solved_by text check (char_length(solved_by) <= 60),
  add column if not exists solution  text check (char_length(solution) <= 4000);

alter table public.suggestions drop constraint if exists suggestions_kind_check;
alter table public.suggestions add constraint suggestions_kind_check
  check (kind in ('task', 'note', 'solved'));

alter table public.suggestions drop constraint if exists suggestion_shape;
alter table public.suggestions add constraint suggestion_shape check (
     (kind = 'task' and task_id is null and char_length(trim(coalesce(title, ''))) >= 1)
  or (kind = 'note' and task_id is not null and char_length(trim(body)) >= 1)
  or (kind = 'solved' and task_id is not null)
);

-- ---------- Проверка «я админ?» ----------

create or replace function public.is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- ---------- Права доступа ----------
-- Сначала забираем всё, что Supabase выдаёт по умолчанию, потом даём ровно нужное.

revoke all on public.tasks, public.task_notes, public.suggestions, public.admins from anon, authenticated;

grant select on public.tasks, public.task_notes to anon, authenticated;
grant insert, update, delete on public.tasks, public.task_notes to authenticated;

-- Гость может только добавить предложение, и только в эти колонки:
-- статус и даты он подделать не может.
grant insert (kind, task_id, title, body, author) on public.suggestions to anon, authenticated;
grant select, update, delete on public.suggestions to authenticated;

-- ---------- Row Level Security ----------

alter table public.tasks       enable row level security;
alter table public.task_notes  enable row level security;
alter table public.suggestions enable row level security;
alter table public.admins      enable row level security;   -- без политик: снаружи недоступна

drop policy if exists "tasks: все читают"      on public.tasks;
drop policy if exists "tasks: админ пишет"     on public.tasks;
create policy "tasks: все читают"  on public.tasks for select using (true);
create policy "tasks: админ пишет" on public.tasks for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "notes: все читают"      on public.task_notes;
drop policy if exists "notes: админ пишет"     on public.task_notes;
create policy "notes: все читают"  on public.task_notes for select using (true);
create policy "notes: админ пишет" on public.task_notes for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "suggestions: все предлагают"   on public.suggestions;
drop policy if exists "suggestions: админ читает"     on public.suggestions;
drop policy if exists "suggestions: админ меняет"     on public.suggestions;
drop policy if exists "suggestions: админ удаляет"    on public.suggestions;
create policy "suggestions: все предлагают" on public.suggestions for insert to anon, authenticated
  with check (status = 'pending' and reviewed_at is null);
create policy "suggestions: админ читает"  on public.suggestions for select to authenticated
  using (public.is_admin());
create policy "suggestions: админ меняет"  on public.suggestions for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy "suggestions: админ удаляет" on public.suggestions for delete to authenticated
  using (public.is_admin());

-- ---------- Одобрение (одной транзакцией) ----------
-- Админ может поправить текст перед публикацией: new_title / new_body.

create or replace function public.approve_suggestion(sid uuid, new_title text default null, new_body text default null)
returns void
language plpgsql security definer
set search_path = public
as $$
declare
  s public.suggestions;
begin
  if not public.is_admin() then
    raise exception 'Only an admin can approve' using errcode = '42501';
  end if;

  select * into s from public.suggestions where id = sid and status = 'pending' for update;
  if not found then
    raise exception 'Suggestion not found or already processed';
  end if;

  if s.kind = 'task' then
    insert into public.tasks (title, description, author)
    values (coalesce(nullif(trim(new_title), ''), s.title), coalesce(new_body, s.body), s.author);
  elsif s.kind = 'note' then
    insert into public.task_notes (task_id, body, author)
    values (s.task_id, coalesce(nullif(trim(new_body), ''), s.body), s.author);
  elsif s.kind = 'solved' then
    update public.tasks
    set solved_at = now(), solved_by = s.author, solution = trim(coalesce(new_body, s.body))
    where id = s.task_id;
  end if;

  update public.suggestions set status = 'approved', reviewed_at = now() where id = sid;
end;
$$;

revoke execute on function public.approve_suggestion(uuid, text, text) from public, anon;
grant  execute on function public.approve_suggestion(uuid, text, text) to authenticated;
grant  execute on function public.is_admin() to anon, authenticated;
