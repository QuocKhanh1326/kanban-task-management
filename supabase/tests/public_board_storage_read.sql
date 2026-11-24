begin;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
set local role authenticated;
update public.boards set is_private=false where id='8b985731-109a-493e-b5b0-5846c658c938' and title='Kiểm chứng xem công khai 20/11';
insert into public.attachments(card_id,uploaded_by,file_name,file_url,file_type,file_size)
select id,auth.uid(),'Kiểm chứng.txt',board_id::text||'/'||id::text||'/public_read_test.txt','text/plain',16
from public.cards where board_id='8b985731-109a-493e-b5b0-5846c658c938';
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$
declare data jsonb; path text;
begin
 data:=public.read_public_board('8b985731-109a-493e-b5b0-5846c658c938');
 data:=public.read_public_card((data->'cards'->0->>'id')::uuid);
 if jsonb_array_length(data->'attachments')<>1 then raise exception 'Thiếu siêu dữ liệu tệp'; end if;
 path:=data->'attachments'->0->>'file_url';
 if not private.can_read_public_attachment(path) then raise exception 'Không được đọc tệp công khai'; end if;
 if private.can_read_public_attachment(path||'.khac') then raise exception 'Đọc được đường dẫn ngoài siêu dữ liệu'; end if;
 perform set_config('test.public_path',path,true);
end $$;
select set_config('request.jwt.claims','{"sub":"8a95eb05-5781-4865-872a-b12e12a5e254","role":"authenticated"}',true);
update public.boards set is_private=true where id='8b985731-109a-493e-b5b0-5846c658c938';
select set_config('request.jwt.claims','{"sub":"7366d527-58f8-4237-896c-6ef8f6d739aa","role":"authenticated"}',true);
do $$ begin
 if private.can_read_public_attachment(current_setting('test.public_path')) then raise exception 'Chưa thu hồi quyền tệp'; end if;
end $$;
select 'PASS: attachment metadata, exact object path, private revoke; rollback' as result;
rollback;
