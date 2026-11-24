begin;
update public.boards set is_private=false where id='4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
do $$
declare b uuid:='4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8'; data jsonb; c uuid; n integer;
begin
 if public.has_board_access(b) then raise exception 'Fixture không phải khách'; end if;
 if not public.can_view_public_board(b) then raise exception 'Không xem được bảng công khai'; end if;
 data:=public.read_public_board(b);
 if data->>'joined'<>'false' or jsonb_array_length(data->'columns')<>1 or jsonb_array_length(data->'cards')<>1 then raise exception 'Ảnh chụp không đủ nội dung'; end if;
 if exists(select 1 from jsonb_array_elements(data->'members') m where (m->'profiles') ? 'email') then raise exception 'Lộ email hồ sơ'; end if;
 c:=(data->'cards'->0->>'id')::uuid;
 perform public.read_public_card(c);
 if exists(select 1 from public.boards where id=b) then raise exception 'Bảng khách lọt vào Dashboard'; end if;
 update public.cards set title='Không được ghi' where id=c;
 get diagnostics n=row_count;
 if n<>0 then raise exception 'Khách sửa được thẻ'; end if;
 delete from public.columns where board_id=b;
 get diagnostics n=row_count;
 if n<>0 then raise exception 'Khách xóa được cột'; end if;
 begin
  insert into public.comments(card_id,user_id,content) values(c,auth.uid(),'Không được bình luận');
  raise exception 'Khách bình luận được';
 exception when insufficient_privilege then null;
 end;
 begin
  perform private.public_card_snapshot(c);
  raise exception 'Gọi được hàm dựng nội bộ';
 exception when insufficient_privilege then null;
 end;
 if has_function_privilege('anon','public.read_public_board(uuid)','execute') then raise exception 'Ẩn danh được gọi RPC'; end if;
end $$;
reset role;
update public.boards set is_private=true where id='4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8';
set local role authenticated;
do $$
begin
 if public.can_view_public_board('4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8') then raise exception 'Chưa thu hồi quyền công khai'; end if;
 begin
  perform public.read_public_board('4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8');
  raise exception 'Khách còn đọc được bảng riêng tư';
 exception when insufficient_privilege then null;
 end;
end $$;
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$
begin
 if public.read_public_board('4e32d8a6-ee98-44c2-8f67-686b8d2d6cb8')->>'joined'<>'true' then raise exception 'Chủ bảng mất luồng thành viên'; end if;
end $$;
select 'PASS: public read, no raw SELECT, no write/comment, private revoke, owner route, no anon' as result;
rollback;
