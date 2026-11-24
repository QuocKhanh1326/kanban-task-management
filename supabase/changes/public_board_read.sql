-- Khách đăng nhập chỉ đọc ảnh chụp bảng công khai, không mở rộng RLS bảng gốc.
create function private.can_view_public_board(target_board uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(
   select 1 from public.boards where id=target_board and not is_private and not is_archived);
$$;

-- Hàm dựng dữ liệu chỉ được gọi từ các hàm đã kiểm tra quyền.
create function private.public_card_snapshot(target_card uuid)
returns jsonb language sql stable security invoker set search_path='' as $$
 select to_jsonb(c) || jsonb_build_object(
 'subtasks',coalesce((select jsonb_agg(to_jsonb(s) order by s.position,s.id) from public.subtasks s where s.card_id=c.id),'[]'::jsonb),
 'card_checklists',coalesce((select jsonb_agg(to_jsonb(k) order by k.id) from public.card_checklists k where k.card_id=c.id),'[]'::jsonb),
 'card_labels',coalesce((select jsonb_agg(jsonb_build_object('label',to_jsonb(l)) order by l.id) from public.card_labels cl join public.labels l on l.id=cl.label_id where cl.card_id=c.id),'[]'::jsonb),
 'card_assignees',coalesce((select jsonb_agg(jsonb_build_object('user_id',a.user_id,'profiles',jsonb_build_object('id',p.id,'full_name',p.full_name,'avatar_url',p.avatar_url)) order by a.user_id) from public.card_assignees a join public.profiles p on p.id=a.user_id where a.card_id=c.id),'[]'::jsonb),
 'comments',coalesce((select jsonb_agg(jsonb_build_object('id',m.id)) from public.comments m where m.card_id=c.id),'[]'::jsonb),
 'attachments',coalesce((select jsonb_agg(jsonb_build_object('id',a.id)) from public.attachments a where a.card_id=c.id),'[]'::jsonb))
 from public.cards c where c.id=target_card;
$$;
revoke all on function private.public_card_snapshot(uuid) from public,anon,authenticated;

create function private.read_public_board(target_board uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare b public.boards%rowtype;
begin
 if auth.uid() is null then raise exception 'Vui lòng đăng nhập để xem bảng.' using errcode='42501'; end if;
 select * into b from public.boards where id=target_board;
 if not found or b.is_archived then raise exception 'Bảng không còn khả dụng.' using errcode='42501'; end if;
 if public.has_board_access(target_board) then
   return jsonb_build_object('board',to_jsonb(b),'joined',true);
 end if;
 if b.is_private then raise exception 'Bảng đã chuyển riêng tư hoặc bạn không có quyền truy cập.' using errcode='42501'; end if;
 return jsonb_build_object('board',to_jsonb(b),'joined',false,
 'columns',coalesce((select jsonb_agg(to_jsonb(c) order by c.position,c.id) from public.columns c where c.board_id=b.id and not c.is_archived),'[]'::jsonb),
 'cards',coalesce((select jsonb_agg(private.public_card_snapshot(c.id) order by c.position,c.id) from public.cards c join public.columns col on col.id=c.column_id where c.board_id=b.id and col.board_id=b.id and not col.is_archived),'[]'::jsonb),
 'members',coalesce((select jsonb_agg(to_jsonb(m)||jsonb_build_object('profiles',jsonb_build_object('id',p.id,'full_name',p.full_name,'avatar_url',p.avatar_url)) order by m.id) from public.board_members m join public.profiles p on p.id=m.user_id where m.board_id=b.id),'[]'::jsonb),
 'labels',coalesce((select jsonb_agg(to_jsonb(l) order by l.id) from public.labels l where l.board_id=b.id),'[]'::jsonb));
end;
$$;

create function private.read_public_card(target_card uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare b uuid;
begin
 select c.board_id into b from public.cards c join public.columns col on col.id=c.column_id and col.board_id=c.board_id
 where c.id=target_card and not col.is_archived;
 if b is null or not private.can_view_public_board(b) then
   raise exception 'Thẻ không còn khả dụng hoặc bảng đã chuyển riêng tư.' using errcode='42501';
 end if;
 return jsonb_build_object(
 'comments',coalesce((select jsonb_agg(to_jsonb(m)||jsonb_build_object('profiles',jsonb_build_object('id',p.id,'full_name',p.full_name,'avatar_url',p.avatar_url)) order by m.created_at,m.id) from public.comments m left join public.profiles p on p.id=m.user_id where m.card_id=target_card),'[]'::jsonb),
 'activity_logs',coalesce((select jsonb_agg(to_jsonb(a)||jsonb_build_object('profiles',jsonb_build_object('id',p.id,'full_name',p.full_name,'avatar_url',p.avatar_url)) order by a.created_at,a.id) from public.activity_logs a left join public.profiles p on p.id=a.user_id where a.card_id=target_card),'[]'::jsonb),
 'attachments',coalesce((select jsonb_agg(to_jsonb(a) order by a.created_at,a.id) from public.attachments a where a.card_id=target_card),'[]'::jsonb));
end;
$$;

create function public.can_view_public_board(target_board uuid)
returns boolean language sql stable security invoker set search_path='' as $$ select private.can_view_public_board(target_board); $$;
create function public.read_public_board(target_board uuid)
returns jsonb language sql stable security invoker set search_path='' as $$ select private.read_public_board(target_board); $$;
create function public.read_public_card(target_card uuid)
returns jsonb language sql stable security invoker set search_path='' as $$ select private.read_public_card(target_card); $$;
revoke all on function private.can_view_public_board(uuid),private.read_public_board(uuid),private.read_public_card(uuid),
 public.can_view_public_board(uuid),public.read_public_board(uuid),public.read_public_card(uuid) from public,anon,authenticated;
grant execute on function private.can_view_public_board(uuid),private.read_public_board(uuid),private.read_public_card(uuid),
 public.can_view_public_board(uuid),public.read_public_board(uuid),public.read_public_card(uuid) to authenticated;

create function private.can_read_public_attachment(object_name text)
returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(
 select 1 from public.attachments a
 join public.cards c on c.id=a.card_id
 join public.columns col on col.id=c.column_id and col.board_id=c.board_id
 join public.boards b on b.id=c.board_id
 where a.file_url=object_name and not b.is_private and not b.is_archived and not col.is_archived);
$$;
revoke all on function private.can_read_public_attachment(text) from public,anon,authenticated;
grant execute on function private.can_read_public_attachment(text) to authenticated;
create policy attachments_public_board_select on storage.objects for select to authenticated
using(bucket_id='attachments' and private.can_read_public_attachment(name));

