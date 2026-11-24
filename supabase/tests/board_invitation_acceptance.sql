-- Chỉ chạy sau migration; mọi dữ liệu thử và thông báo đều được rollback.
begin;
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
insert into public.boards(id,title,owner_id,is_private)
  values('c7abacbf-18fb-4fbe-8c89-f60b5e755405','Kiểm chứng lời mời 1911','7366d527-58f8-4237-896c-6ef8f6d739aa',true);
insert into public.board_members(board_id,user_id,role)
  values('c7abacbf-18fb-4fbe-8c89-f60b5e755405','7366d527-58f8-4237-896c-6ef8f6d739aa','OWNER') on conflict do nothing;

set local role authenticated;
select set_config('kanban.test_invite',public.send_board_invitation(
  'c7abacbf-18fb-4fbe-8c89-f60b5e755405','khanhlunbe@gmail.com','OBSERVER')::text,true);
do $$ declare same_id uuid; blocked boolean:=false; begin
  same_id:=public.send_board_invitation('c7abacbf-18fb-4fbe-8c89-f60b5e755405','KHANHLUNBE@gmail.com','OBSERVER');
  if same_id::text<>current_setting('kanban.test_invite') then raise exception 'Gửi lặp tạo lời mời trùng'; end if;
  begin
    insert into public.board_members(board_id,user_id,role)
      values('c7abacbf-18fb-4fbe-8c89-f60b5e755405','8a95eb05-5781-4865-872a-b12e12a5e254','OBSERVER');
  exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Chủ bảng còn thêm thẳng thành viên được'; end if;
end $$;
reset role;
do $$ begin
  if exists(select 1 from public.board_members where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405' and user_id='8a95eb05-5781-4865-872a-b12e12a5e254') then raise exception 'Đã cấp quyền khi lời mời còn chờ'; end if;
  if (select count(*) from public.notifications where id=current_setting('kanban.test_invite')::uuid)<>1 then raise exception 'Thông báo thiếu hoặc bị trùng'; end if;
  if has_function_privilege('anon','public.send_board_invitation(uuid,text,text)','EXECUTE') then raise exception 'Khách được gọi RPC'; end if;
  if has_column_privilege('authenticated','public.board_members','user_id','UPDATE') then raise exception 'Còn chuyển tư cách thành viên sang tài khoản khác được'; end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$ declare blocked boolean:=false; begin
  if exists(select 1 from public.boards where id='c7abacbf-18fb-4fbe-8c89-f60b5e755405') then raise exception 'Người nhận đọc được bảng trước chấp nhận'; end if;
  if not exists(select 1 from public.board_invitations where id=current_setting('kanban.test_invite')::uuid) then raise exception 'Người nhận không đọc được lời mời'; end if;
  begin
    update public.board_invitations set status='ACCEPTED' where id=current_setting('kanban.test_invite')::uuid;
  exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Người nhận sửa thẳng trạng thái được'; end if;
  perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,false);
  perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,false);
  blocked:=false;
  begin
    perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,true);
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Lời mời từ chối còn chấp nhận được'; end if;
end $$;

select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
select set_config('kanban.test_invite',public.send_board_invitation(
  'c7abacbf-18fb-4fbe-8c89-f60b5e755405','khanhlunbe@gmail.com','OBSERVER')::text,true);
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$ begin
  perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,true);
  perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,true);
  if (select count(*) from public.board_members where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405' and user_id=auth.uid() and role='OBSERVER')<>1 then raise exception 'Chấp nhận không giữ đúng vai trò hoặc bị trùng'; end if;
  if not exists(select 1 from public.boards where id='c7abacbf-18fb-4fbe-8c89-f60b5e755405') then raise exception 'Chấp nhận xong chưa đọc được bảng'; end if;
end $$;

select set_config('request.jwt.claims','{"sub":"41349c07-cf3e-4f75-a7d7-5f2e5c51d10b","role":"authenticated"}',true);
do $$ declare blocked boolean:=false; begin
  if exists(select 1 from public.board_invitations where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405') then raise exception 'Người ngoài đọc được lời mời'; end if;
  begin
    perform public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,true);
  exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Người ngoài phản hồi thay được'; end if;
end $$;

reset role;
delete from public.board_members where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405' and user_id='8a95eb05-5781-4865-872a-b12e12a5e254';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
select public.respond_board_invitation(current_setting('kanban.test_invite')::uuid,true);
reset role;
do $$ begin
  if exists(select 1 from public.board_members where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405' and user_id='8a95eb05-5781-4865-872a-b12e12a5e254') then raise exception 'Thông báo cũ cho vào lại sau thu hồi quyền'; end if;
end $$;
delete from public.boards where id='c7abacbf-18fb-4fbe-8c89-f60b5e755405';
do $$ begin
  if exists(select 1 from public.board_invitations where board_id='c7abacbf-18fb-4fbe-8c89-f60b5e755405') then raise exception 'Xóa bảng chưa dọn lời mời'; end if;
end $$;
select 'Đạt: chờ, từ chối, chấp nhận, gửi/phản hồi lặp, sai tài khoản, thu hồi quyền và xóa bảng' as result;
rollback;
