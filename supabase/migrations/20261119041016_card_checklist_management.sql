set local lock_timeout = '5s';
revoke all privileges on public.card_checklists from anon, authenticated;
grant select, insert, delete on public.card_checklists to authenticated;
grant update (title) on public.card_checklists to authenticated;
create policy card_checklists_update on public.card_checklists
  for update to authenticated
  using (private.can_write_board(public.get_board_id_by_card(card_id)))
  with check (private.can_write_board(public.get_board_id_by_card(card_id)));
create policy card_checklists_delete on public.card_checklists
  for delete to authenticated
  using (private.can_write_board(public.get_board_id_by_card(card_id)));
