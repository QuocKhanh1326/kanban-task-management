-- Mọi dữ liệu và thay đổi quyền thành viên thử nghiệm đều được hoàn tác.
begin;
do $$ declare board uuid; begin
  perform set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
  insert into public.boards(title,owner_id,is_private) values('Kiểm chứng liên kết mời 1911','7366d527-58f8-4237-896c-6ef8f6d739aa',true) returning id into board;
  perform set_config('kanban.link_board',board::text,true);
  insert into public.board_members(board_id,user_id,role) values(board,'7366d527-58f8-4237-896c-6ef8f6d739aa','OWNER') on conflict do nothing;
end $$;
set local role authenticated;
do $$ declare invitation jsonb; repeated jsonb; blocked boolean:=false; begin
  invitation:=public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'OBSERVER');
  repeated:=public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'OBSERVER');
  if invitation<>repeated or length(invitation->>'token')<>64 then raise exception 'Liên kết tạo lặp hoặc mã không hợp lệ'; end if;
  perform set_config('kanban.link_token',invitation->>'token',true);
  begin perform public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'OWNER');
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Tạo liên kết vai trò chủ bảng được'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$ declare preview jsonb; blocked boolean:=false; begin
  preview:=public.preview_board_invite_link(current_setting('kanban.link_token'));
  if preview->>'status'<>'PENDING' or preview->>'role'<>'OBSERVER' then raise exception 'Sai dữ liệu xem trước'; end if;
  if exists(select 1 from public.boards where id=current_setting('kanban.link_board')::uuid) then raise exception 'Xem trước cấp quyền bảng'; end if;
  begin perform public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'MEMBER');
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Người ngoài tạo liên kết được'; end if;
  blocked:=false;
  begin perform public.revoke_board_invite_links(current_setting('kanban.link_board')::uuid);
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Người ngoài thu hồi liên kết được'; end if;
  perform public.accept_board_invite_link(current_setting('kanban.link_token'));
  perform public.accept_board_invite_link(current_setting('kanban.link_token'));
  if (select count(*) from public.board_members where board_id=current_setting('kanban.link_board')::uuid and user_id=auth.uid() and role='OBSERVER')<>1 then raise exception 'Chấp nhận sai vai trò hoặc bị trùng'; end if;
  preview:=public.preview_board_invite_link(current_setting('kanban.link_token'));
  if preview->>'status'<>'ACCEPTED' then raise exception 'Không nhận diện thành viên hiện hữu'; end if;
end $$;
reset role;
delete from public.board_members where board_id=current_setting('kanban.link_board')::uuid and user_id='8a95eb05-5781-4865-872a-b12e12a5e254';
set local role authenticated;
do $$ declare blocked boolean:=false; begin
  begin perform public.accept_board_invite_link(current_setting('kanban.link_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Thành viên bị xóa dùng lại liên kết cũ được'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$ declare invitation jsonb; begin
  invitation:=public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'MEMBER');
  if invitation->>'token'=current_setting('kanban.link_token') then raise exception 'Đổi vai trò chưa xoay mã'; end if;
  perform set_config('kanban.new_token',invitation->>'token',true);
end $$;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$ declare blocked boolean:=false; begin
  begin perform public.accept_board_invite_link(current_setting('kanban.link_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Liên kết cũ vẫn dùng được sau xoay mã'; end if;
end $$;
reset role;
update private.board_invite_links set expires_at=now()-interval '1 second' where token=current_setting('kanban.new_token');
set local role authenticated;
do $$ declare blocked boolean:=false; begin
  begin perform public.accept_board_invite_link(current_setting('kanban.new_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Liên kết hết hạn vẫn dùng được'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$ declare invitation jsonb; begin
  invitation:=public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'MEMBER');
  perform set_config('kanban.new_token',invitation->>'token',true);
  perform public.revoke_board_invite_links(current_setting('kanban.link_board')::uuid);
end $$;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$ declare blocked boolean:=false; begin
  begin perform public.preview_board_invite_link(current_setting('kanban.new_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Liên kết thu hồi vẫn xem được'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$ declare invitation jsonb; begin
  invitation:=public.create_board_invite_link(current_setting('kanban.link_board')::uuid,'MEMBER');
  perform set_config('kanban.facebook_token',invitation->>'token',true);
end $$;
select set_config('request.jwt.claims','{"sub":"5fd350c6-12df-4d89-9a56-7897e67c8e0b","role":"authenticated"}',true);
do $$ begin
  perform public.preview_board_invite_link(current_setting('kanban.facebook_token'));
  perform public.accept_board_invite_link(current_setting('kanban.facebook_token'));
  if not exists(select 1 from public.board_members where board_id=current_setting('kanban.link_board')::uuid and user_id=auth.uid()) then raise exception 'Tài khoản không có email không tham gia được'; end if;
end $$;
reset role;
update public.board_members set role='OBSERVER' where board_id=current_setting('kanban.link_board')::uuid and user_id='5fd350c6-12df-4d89-9a56-7897e67c8e0b';
set local role authenticated;
do $$ begin
  perform public.accept_board_invite_link(current_setting('kanban.facebook_token'));
  if not exists(select 1 from public.board_members where board_id=current_setting('kanban.link_board')::uuid and user_id=auth.uid() and role='OBSERVER') then raise exception 'Chấp nhận lặp tự đổi quyền thành viên'; end if;
end $$;
reset role;
update public.boards set is_archived=true where id=current_setting('kanban.link_board')::uuid;
set local role authenticated;
do $$ declare blocked boolean:=false; begin
  begin perform public.accept_board_invite_link(current_setting('kanban.facebook_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Bảng lưu trữ vẫn nhận lời mời được'; end if;
end $$;
reset role;
update public.boards set is_archived=false,owner_id='8a95eb05-5781-4865-872a-b12e12a5e254' where id=current_setting('kanban.link_board')::uuid;
set local role authenticated;
do $$ declare blocked boolean:=false; begin
  begin perform public.preview_board_invite_link(current_setting('kanban.facebook_token'));
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Liên kết chủ cũ vẫn xem được sau đổi chủ'; end if;
end $$;
reset role;
do $$ begin
  if has_function_privilege('anon','public.accept_board_invite_link(text)','EXECUTE') then raise exception 'Khách chưa đăng nhập gọi được RPC'; end if;
  if has_table_privilege('authenticated','private.board_invite_links','SELECT') or has_table_privilege('authenticated','private.board_invite_link_redemptions','INSERT') then raise exception 'App truy cập thẳng bảng liên kết được'; end if;
end $$;
rollback;
