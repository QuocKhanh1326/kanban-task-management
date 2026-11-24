set local lock_timeout = '5s';

create schema if not exists private;
grant usage on schema private to authenticated;

-- Quyền đọc và bình luận tiếp tục theo chính sách hiện hành của bảng.
create function private.can_write_board(target_board uuid) returns boolean
language sql stable security invoker
set search_path = ''
as $$
  select public.is_owner_of_board(target_board)
    or exists (
      select 1
      from public.board_members as membership
      where membership.board_id = target_board
        and membership.user_id = (select auth.uid())
        and membership.role in ('OWNER', 'MEMBER')
    )
$$;

revoke all on function private.can_write_board(uuid) from public, anon, authenticated;
grant execute on function private.can_write_board(uuid) to authenticated;

-- Điều kiện bổ sung giữ nguyên các giới hạn riêng của từng thao tác hiện có.
do $policies$
declare
  target record;
begin
  for target in select * from (values
    ('public', 'cards', 'private.can_write_board(board_id)'),
    ('public', 'columns', 'private.can_write_board(board_id)'),
    ('public', 'labels', 'private.can_write_board(board_id)'),
    ('public', 'card_labels', 'private.can_write_board(public.get_board_id_by_card(card_id))'),
    ('public', 'card_assignees', 'private.can_write_board(public.get_board_id_by_card(card_id))'),
    ('public', 'subtasks', 'private.can_write_board(public.get_board_id_by_card(card_id))'),
    ('public', 'attachments', 'private.can_write_board(public.get_board_id_by_card(card_id))'),
    ('storage', 'objects', $storage$
      case
        when bucket_id not in ('covers', 'attachments') then true
        when pg_input_is_valid((storage.foldername(name))[1], 'uuid')
          then private.can_write_board(((storage.foldername(name))[1])::uuid)
        else false
      end
    $storage$)
  ) as tables(schema_name, table_name, condition) loop
    execute format(
      'create policy board_writer_insert on %I.%I as restrictive for insert to authenticated with check (%s)',
      target.schema_name, target.table_name, target.condition
    );
    execute format(
      'create policy board_writer_update on %I.%I as restrictive for update to authenticated using (%s) with check (%s)',
      target.schema_name, target.table_name, target.condition, target.condition
    );
    execute format(
      'create policy board_writer_delete on %I.%I as restrictive for delete to authenticated using (%s)',
      target.schema_name, target.table_name, target.condition
    );
  end loop;
end
$policies$;
