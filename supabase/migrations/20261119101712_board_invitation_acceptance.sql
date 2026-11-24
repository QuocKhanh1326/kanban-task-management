set local lock_timeout = '5s';

create table public.board_invitations (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards(id) on delete cascade,
  board_title text not null,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invitee_id uuid not null references public.profiles(id) on delete cascade,
  invitee_email text not null,
  role text not null check (role in ('MEMBER', 'OBSERVER')),
  status text not null default 'PENDING' check (status in ('PENDING','ACCEPTED','DECLINED')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (inviter_id <> invitee_id)
);
create unique index board_invitations_pending_idx on public.board_invitations(board_id,invitee_id) where status='PENDING';
create index board_invitations_invitee_idx on public.board_invitations(invitee_id);
create index board_invitations_inviter_idx on public.board_invitations(inviter_id);
alter table public.board_invitations enable row level security;
revoke all on public.board_invitations from anon, authenticated;
grant select on public.board_invitations to authenticated;
create policy board_invitations_read on public.board_invitations for select to authenticated
  using (invitee_id=(select auth.uid()) or public.is_owner_of_board(board_id));

create function private.send_board_invitation(target_board uuid, recipient_email text, member_role text)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  caller uuid := auth.uid();
  target public.boards%rowtype;
  recipient uuid;
  invite public.board_invitations%rowtype;
begin
  if caller is null then raise exception 'Bạn cần đăng nhập để gửi lời mời.'; end if;
  select * into target from public.boards where id=target_board for update;
  if not found or target.owner_id<>caller then raise exception 'Chỉ chủ bảng được gửi lời mời.'; end if;
  if target.is_archived then raise exception 'Hãy mở lại bảng trước khi mời thành viên.'; end if;
  if member_role is null or member_role not in ('MEMBER','OBSERVER') then raise exception 'Vai trò thành viên không hợp lệ.'; end if;
  select id into recipient from public.profiles where lower(email)=lower(btrim(recipient_email));
  if recipient is null then raise exception 'Không tìm thấy người dùng với email này trong hệ thống.'; end if;
  if recipient=caller or exists(select 1 from public.board_members where board_id=target_board and user_id=recipient) then
    raise exception 'Người dùng này đã là thành viên của bảng.';
  end if;
  select * into invite from public.board_invitations where board_id=target_board and invitee_id=recipient and status='PENDING';
  if not found then
    insert into public.board_invitations(board_id,board_title,inviter_id,invitee_id,invitee_email,role)
      values(target_board,target.title,caller,recipient,lower(btrim(recipient_email)),member_role) returning * into invite;
  elsif invite.inviter_id<>caller or invite.role<>member_role then
    raise exception 'Đã có lời mời đang chờ với vai trò khác hoặc từ chủ bảng trước đó.';
  end if;
  insert into public.notifications(id,user_id,actor_id,board_id,type,title,message)
    values(invite.id,recipient,caller,target_board,'BOARD_INVITATION_REQUEST','Lời mời tham gia bảng',
      'Bạn được mời tham gia bảng "'||target.title||'". Hãy chấp nhận hoặc từ chối lời mời.')
    on conflict(id) do nothing;
  return invite.id;
end;
$$;

create function private.respond_board_invitation(invitation_id uuid, accept_invitation boolean)
returns text language plpgsql security definer set search_path='' as $$
declare
  caller uuid := auth.uid();
  invite public.board_invitations%rowtype;
  target public.boards%rowtype;
  next_status text := case when accept_invitation then 'ACCEPTED' else 'DECLINED' end;
begin
  if caller is null or accept_invitation is null then raise exception 'Yêu cầu xử lý lời mời không hợp lệ.'; end if;
  select * into invite from public.board_invitations where id=invitation_id and invitee_id=caller;
  if not found then raise exception 'Lời mời không còn tồn tại hoặc không thuộc tài khoản hiện tại.'; end if;
  select * into target from public.boards where id=invite.board_id for update;
  if not found then raise exception 'Bảng đã bị xóa.'; end if;
  select * into invite from public.board_invitations where id=invitation_id and invitee_id=caller for update;
  if not found then raise exception 'Lời mời không còn tồn tại.'; end if;
  if invite.status=next_status then return invite.status; end if;
  if invite.status<>'PENDING' then raise exception 'Lời mời này đã được xử lý. Hãy mở lại thông báo.'; end if;
  if accept_invitation then
    if target.owner_id<>invite.inviter_id or target.is_archived then
      raise exception 'Lời mời không còn hiệu lực. Hãy liên hệ chủ bảng.';
    end if;
    insert into public.board_members(board_id,user_id,role)
      values(invite.board_id,caller,invite.role) on conflict(board_id,user_id) do nothing;
  end if;
  update public.board_invitations set status=next_status,responded_at=now() where id=invite.id;
  update public.notifications set is_read=true where id=invite.id and user_id=caller;
  return next_status;
end;
$$;

create function public.send_board_invitation(target_board uuid,recipient_email text,member_role text default 'MEMBER')
returns uuid language sql security invoker set search_path='' as $$
  select private.send_board_invitation(target_board,recipient_email,member_role);
$$;
create function public.respond_board_invitation(invitation_id uuid,accept_invitation boolean)
returns text language sql security invoker set search_path='' as $$
  select private.respond_board_invitation(invitation_id,accept_invitation);
$$;
revoke all on function private.send_board_invitation(uuid,text,text), private.respond_board_invitation(uuid,boolean),
  public.send_board_invitation(uuid,text,text),public.respond_board_invitation(uuid,boolean) from public,anon,authenticated;
grant execute on function private.send_board_invitation(uuid,text,text), private.respond_board_invitation(uuid,boolean),
  public.send_board_invitation(uuid,text,text),public.respond_board_invitation(uuid,boolean) to authenticated;

-- Chỉ tạo trực tiếp tư cách chủ bảng của chính mình; thành viên mới qua giao dịch chấp nhận.
alter policy board_members_insert_policy on public.board_members
  with check (public.is_owner_of_board(board_id) and user_id=(select auth.uid()) and role='OWNER');
revoke update on public.board_members from authenticated;
grant update(role) on public.board_members to authenticated;
