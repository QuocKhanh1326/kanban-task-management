-- Liên kết chỉ cấp quyền sau xác nhận của người nhận đã đăng nhập.
create table private.board_invite_links (
  token text primary key default encode(extensions.gen_random_bytes(32),'hex'),
  board_id uuid not null references public.boards(id) on delete cascade,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('MEMBER','OBSERVER')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now()+interval '7 days',
  revoked_at timestamptz,
  check (token ~ '^[0-9a-f]{64}$')
);
create unique index board_invite_link_active on private.board_invite_links(board_id) where revoked_at is null;
create table private.board_invite_link_redemptions (
  token text not null references private.board_invite_links(token) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  accepted_at timestamptz not null default now(),
  primary key(token,user_id)
);
alter table private.board_invite_links enable row level security;
alter table private.board_invite_link_redemptions enable row level security;
revoke all on private.board_invite_links,private.board_invite_link_redemptions from public,anon,authenticated;

create function private.create_board_invite_link(target_board uuid,member_role text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  target public.boards%rowtype;
  invitation private.board_invite_links%rowtype;
  caller uuid := auth.uid();
begin
  if caller is null or member_role is null or member_role not in ('MEMBER','OBSERVER') then
    raise exception 'Yêu cầu tạo liên kết không hợp lệ.';
  end if;
  select * into target from public.boards where id=target_board for update;
  if not found or target.owner_id<>caller or target.is_archived then
    raise exception 'Chỉ chủ bảng đang hoạt động được tạo liên kết mời.';
  end if;
  select * into invitation from private.board_invite_links
    where board_id=target_board and revoked_at is null for update;
  if not found or invitation.expires_at<=now() or invitation.role<>member_role or invitation.inviter_id<>caller then
    update private.board_invite_links set revoked_at=now() where board_id=target_board and revoked_at is null;
    insert into private.board_invite_links(board_id,inviter_id,role)
      values(target_board,caller,member_role) returning * into invitation;
  end if;
  return jsonb_build_object('token',invitation.token,'role',invitation.role,'expires_at',invitation.expires_at);
end;
$$;

create function private.revoke_board_invite_links(target_board uuid)
returns void language plpgsql security definer set search_path='' as $$
declare target public.boards%rowtype;
begin
  select * into target from public.boards where id=target_board for update;
  if auth.uid() is null or not found or target.owner_id<>auth.uid() then
    raise exception 'Chỉ chủ bảng được thu hồi liên kết mời.';
  end if;
  update private.board_invite_links set revoked_at=now() where board_id=target_board and revoked_at is null;
end;
$$;

create function private.preview_board_invite_link(link_token text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  invitation private.board_invite_links%rowtype;
  target public.boards%rowtype;
  caller uuid := auth.uid();
  joined boolean;
begin
  if caller is null then raise exception 'Vui lòng đăng nhập để xem lời mời.'; end if;
  select * into invitation from private.board_invite_links where token=link_token and revoked_at is null and expires_at>now();
  if not found then raise exception 'Liên kết không hợp lệ, đã hết hạn hoặc đã được thu hồi.'; end if;
  select * into target from public.boards where id=invitation.board_id;
  if not found or target.is_archived or target.owner_id<>invitation.inviter_id then
    raise exception 'Liên kết mời không còn hiệu lực. Hãy liên hệ chủ bảng.';
  end if;
  joined := target.owner_id=caller or exists(select 1 from public.board_members where board_id=target.id and user_id=caller);
  if not joined and exists(select 1 from private.board_invite_link_redemptions where token=link_token and user_id=caller) then
    raise exception 'Quyền tham gia đã bị thu hồi. Hãy liên hệ chủ bảng.';
  end if;
  return jsonb_build_object('id',link_token,'board_id',target.id,'board_title',target.title,
    'role',invitation.role,'status',case when joined then 'ACCEPTED' else 'PENDING' end);
end;
$$;

create function private.accept_board_invite_link(link_token text)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  invitation private.board_invite_links%rowtype;
  target public.boards%rowtype;
  caller uuid := auth.uid();
begin
  if caller is null then raise exception 'Vui lòng đăng nhập để tham gia bảng.'; end if;
  select * into invitation from private.board_invite_links where token=link_token;
  if not found then raise exception 'Liên kết mời không hợp lệ.'; end if;
  -- Khóa bảng trước liên kết, cùng thứ tự với tạo và thu hồi.
  select * into target from public.boards where id=invitation.board_id for update;
  select * into invitation from private.board_invite_links where token=link_token for update;
  if target.id is null or target.is_archived or target.owner_id<>invitation.inviter_id
      or invitation.revoked_at is not null or invitation.expires_at<=now() then
    raise exception 'Liên kết không hợp lệ, đã hết hạn hoặc đã được thu hồi.';
  end if;
  if target.owner_id<>caller and not exists(select 1 from public.board_members where board_id=target.id and user_id=caller) then
    if exists(select 1 from private.board_invite_link_redemptions where token=link_token and user_id=caller) then
      raise exception 'Quyền tham gia đã bị thu hồi. Hãy liên hệ chủ bảng.';
    end if;
    insert into public.board_members(board_id,user_id,role) values(target.id,caller,invitation.role);
  end if;
  insert into private.board_invite_link_redemptions(token,user_id) values(link_token,caller) on conflict do nothing;
  return target.id;
end;
$$;

create function public.create_board_invite_link(target_board uuid,member_role text default 'MEMBER')
returns jsonb language sql security invoker set search_path='' as $$ select private.create_board_invite_link(target_board,member_role); $$;
create function public.revoke_board_invite_links(target_board uuid)
returns void language sql security invoker set search_path='' as $$ select private.revoke_board_invite_links(target_board); $$;
create function public.preview_board_invite_link(link_token text)
returns jsonb language sql security invoker set search_path='' as $$ select private.preview_board_invite_link(link_token); $$;
create function public.accept_board_invite_link(link_token text)
returns uuid language sql security invoker set search_path='' as $$ select private.accept_board_invite_link(link_token); $$;
revoke all on function private.create_board_invite_link(uuid,text),private.revoke_board_invite_links(uuid),
  private.preview_board_invite_link(text),private.accept_board_invite_link(text),
  public.create_board_invite_link(uuid,text),public.revoke_board_invite_links(uuid),
  public.preview_board_invite_link(text),public.accept_board_invite_link(text) from public,anon,authenticated;
grant execute on function private.create_board_invite_link(uuid,text),private.revoke_board_invite_links(uuid),
  private.preview_board_invite_link(text),private.accept_board_invite_link(text),
  public.create_board_invite_link(uuid,text),public.revoke_board_invite_links(uuid),
  public.preview_board_invite_link(text),public.accept_board_invite_link(text) to authenticated;

