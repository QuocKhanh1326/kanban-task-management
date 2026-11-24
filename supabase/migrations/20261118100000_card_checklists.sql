set local lock_timeout = '5s';

create table public.card_checklists (
  id uuid primary key default gen_random_uuid(),
  card_id uuid not null references public.cards(id) on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 80),
  unique (id, card_id)
);

create index card_checklists_card_id_idx on public.card_checklists(card_id);

alter table public.subtasks add column checklist_id uuid;
alter table public.subtasks add constraint subtasks_checklist_card_fkey
  foreign key (checklist_id, card_id)
  references public.card_checklists(id, card_id) on delete cascade;
create index subtasks_checklist_id_idx on public.subtasks(checklist_id)
  where checklist_id is not null;

alter table public.card_checklists enable row level security;
grant select, insert on public.card_checklists to authenticated;

create policy card_checklists_read on public.card_checklists
  for select to authenticated using (
    public.has_board_access(public.get_board_id_by_card(card_id))
  );
create policy card_checklists_create on public.card_checklists
  for insert to authenticated with check (
    private.can_write_board(public.get_board_id_by_card(card_id))
  );

alter publication supabase_realtime add table public.card_checklists;
