-- =============================================================================
-- KBoard - Ảnh chụp toàn bộ lược đồ CSDL Supabase (Schema Snapshot)
-- Xuất trực tiếp từ PostgreSQL catalog ngày 2026-11-22.
-- Dùng để dựng mới toàn bộ CSDL trên một project Supabase trắng trong 1 bước.
-- KHÔNG chạy file này đè lên project đã áp dụng chuỗi supabase/migrations/.
-- =============================================================================

-- 1. Schema & Extensions
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA public;

-- 1b. Bảng nội bộ trong schema private (chỉ truy cập qua RPC xác thực)
CREATE TABLE IF NOT EXISTS private."board_invite_links" (
  token text DEFAULT encode(extensions.gen_random_bytes(32), 'hex'::text) NOT NULL,
  board_id uuid NOT NULL,
  inviter_id uuid NOT NULL,
  role text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  expires_at timestamp with time zone DEFAULT (now() + '7 days'::interval) NOT NULL,
  revoked_at timestamp with time zone,
  CONSTRAINT board_invite_links_pkey PRIMARY KEY (token),
  CONSTRAINT board_invite_links_role_check CHECK ((role = ANY (ARRAY['MEMBER'::text, 'OBSERVER'::text]))),
  CONSTRAINT board_invite_links_token_check CHECK ((token ~ '^[0-9a-f]{64}$'::text))
);

CREATE TABLE IF NOT EXISTS private."board_invite_link_redemptions" (
  token text NOT NULL,
  user_id uuid NOT NULL,
  accepted_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT board_invite_link_redemptions_pkey PRIMARY KEY (token, user_id)
);

ALTER TABLE private."board_invite_links" ENABLE ROW LEVEL SECURITY;
ALTER TABLE private."board_invite_link_redemptions" ENABLE ROW LEVEL SECURITY;

-- 2. Bảng dữ liệu công khai (không gồm khóa ngoại để tránh phụ thuộc thứ tự)
CREATE TABLE IF NOT EXISTS public."activity_logs" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  board_id uuid NOT NULL,
  card_id uuid,
  user_id uuid NOT NULL,
  action_type character varying(50) NOT NULL,
  details jsonb,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT activity_logs_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."attachments" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  uploaded_by uuid NOT NULL,
  file_name character varying(255) NOT NULL,
  file_url text NOT NULL,
  file_type character varying(100) NOT NULL,
  file_size integer NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT attachments_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."board_invitations" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  board_id uuid NOT NULL,
  board_title text NOT NULL,
  inviter_id uuid NOT NULL,
  invitee_id uuid NOT NULL,
  invitee_email text NOT NULL,
  role text NOT NULL,
  status text DEFAULT 'PENDING'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  responded_at timestamp with time zone,
  CONSTRAINT board_invitations_pkey PRIMARY KEY (id),
  CONSTRAINT board_invitations_check CHECK ((inviter_id <> invitee_id)),
  CONSTRAINT board_invitations_role_check CHECK ((role = ANY (ARRAY['MEMBER'::text, 'OBSERVER'::text]))),
  CONSTRAINT board_invitations_status_check CHECK ((status = ANY (ARRAY['PENDING'::text, 'ACCEPTED'::text, 'DECLINED'::text])))
);

CREATE TABLE IF NOT EXISTS public."board_members" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  board_id uuid NOT NULL,
  user_id uuid NOT NULL,
  role character varying(20) DEFAULT 'MEMBER'::character varying NOT NULL,
  joined_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT board_members_pkey PRIMARY KEY (id),
  CONSTRAINT board_members_board_id_user_id_key UNIQUE (board_id, user_id),
  CONSTRAINT board_members_role_check CHECK (((role)::text = ANY ((ARRAY['OWNER'::character varying, 'MEMBER'::character varying, 'OBSERVER'::character varying])::text[])))
);

CREATE TABLE IF NOT EXISTS public."board_stars" (
  user_id uuid NOT NULL,
  board_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT board_stars_pkey PRIMARY KEY (user_id, board_id)
);

CREATE TABLE IF NOT EXISTS public."boards" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  title character varying(150) NOT NULL,
  description text,
  background_color character varying(30) DEFAULT '#0079bf'::character varying,
  background_image text,
  is_private boolean DEFAULT true NOT NULL,
  is_archived boolean DEFAULT false NOT NULL,
  owner_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT boards_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."card_assignees" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  user_id uuid NOT NULL,
  assigned_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT card_assignees_pkey PRIMARY KEY (id),
  CONSTRAINT card_assignees_card_id_user_id_key UNIQUE (card_id, user_id)
);

CREATE TABLE IF NOT EXISTS public."card_checklists" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  title text NOT NULL,
  CONSTRAINT card_checklists_pkey PRIMARY KEY (id),
  CONSTRAINT card_checklists_id_card_id_key UNIQUE (id, card_id),
  CONSTRAINT card_checklists_title_check CHECK (((length(btrim(title)) >= 1) AND (length(btrim(title)) <= 80)))
);

CREATE TABLE IF NOT EXISTS public."card_labels" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  label_id uuid NOT NULL,
  CONSTRAINT card_labels_pkey PRIMARY KEY (id),
  CONSTRAINT card_labels_card_id_label_id_key UNIQUE (card_id, label_id)
);

CREATE TABLE IF NOT EXISTS public."cards" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  column_id uuid NOT NULL,
  board_id uuid NOT NULL,
  title character varying(255) NOT NULL,
  description text,
  "position" double precision NOT NULL,
  due_date timestamp with time zone,
  is_completed boolean DEFAULT false NOT NULL,
  cover_url text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  created_by uuid DEFAULT auth.uid(),
  start_date timestamp with time zone,
  CONSTRAINT cards_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."columns" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  board_id uuid NOT NULL,
  title character varying(100) NOT NULL,
  "position" double precision NOT NULL,
  is_archived boolean DEFAULT false NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT columns_pkey PRIMARY KEY (id),
  CONSTRAINT columns_id_board_id_key UNIQUE (id, board_id)
);

CREATE TABLE IF NOT EXISTS public."comments" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  user_id uuid NOT NULL,
  content text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT comments_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."labels" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  board_id uuid NOT NULL,
  name character varying(50) NOT NULL,
  color_hex character varying(10) NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT labels_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."notifications" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  user_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  board_id uuid NOT NULL,
  card_id uuid,
  type character varying(50) NOT NULL,
  title character varying(200) NOT NULL,
  message text NOT NULL,
  is_read boolean DEFAULT false NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  comment_id uuid,
  CONSTRAINT notifications_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."profiles" (
  id uuid NOT NULL,
  email character varying(255),
  full_name character varying(100) NOT NULL,
  avatar_url text,
  bio character varying(255),
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT profiles_pkey PRIMARY KEY (id),
  CONSTRAINT profiles_email_key UNIQUE (email)
);

CREATE TABLE IF NOT EXISTS public."subtasks" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  card_id uuid NOT NULL,
  title character varying(255) NOT NULL,
  is_completed boolean DEFAULT false NOT NULL,
  "position" double precision NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  checklist_id uuid,
  CONSTRAINT subtasks_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public."user_device_tokens" (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  user_id uuid NOT NULL,
  token text NOT NULL,
  device_type text DEFAULT 'android'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT user_device_tokens_pkey PRIMARY KEY (id),
  CONSTRAINT uq_user_device_token UNIQUE (user_id, token)
);

-- 3. Ràng buộc khóa ngoại (Foreign Keys)
ALTER TABLE private."board_invite_links" ADD CONSTRAINT board_invite_links_board_id_fkey FOREIGN KEY (board_id) REFERENCES public.boards(id) ON DELETE CASCADE;
ALTER TABLE private."board_invite_links" ADD CONSTRAINT board_invite_links_inviter_id_fkey FOREIGN KEY (inviter_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE private."board_invite_link_redemptions" ADD CONSTRAINT board_invite_link_redemptions_token_fkey FOREIGN KEY (token) REFERENCES private.board_invite_links(token) ON DELETE CASCADE;
ALTER TABLE private."board_invite_link_redemptions" ADD CONSTRAINT board_invite_link_redemptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE public."activity_logs" ADD CONSTRAINT activity_logs_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."activity_logs" ADD CONSTRAINT activity_logs_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE SET NULL;
ALTER TABLE public."activity_logs" ADD CONSTRAINT activity_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."attachments" ADD CONSTRAINT attachments_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."attachments" ADD CONSTRAINT attachments_uploaded_by_fkey FOREIGN KEY (uploaded_by) REFERENCES profiles(id) ON DELETE RESTRICT;
ALTER TABLE public."board_invitations" ADD CONSTRAINT board_invitations_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."board_invitations" ADD CONSTRAINT board_invitations_invitee_id_fkey FOREIGN KEY (invitee_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."board_invitations" ADD CONSTRAINT board_invitations_inviter_id_fkey FOREIGN KEY (inviter_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."board_members" ADD CONSTRAINT board_members_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."board_members" ADD CONSTRAINT board_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."board_stars" ADD CONSTRAINT board_stars_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."board_stars" ADD CONSTRAINT board_stars_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public."boards" ADD CONSTRAINT boards_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES profiles(id) ON DELETE RESTRICT;
ALTER TABLE public."card_assignees" ADD CONSTRAINT card_assignees_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."card_assignees" ADD CONSTRAINT card_assignees_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."card_checklists" ADD CONSTRAINT card_checklists_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."card_labels" ADD CONSTRAINT card_labels_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."card_labels" ADD CONSTRAINT card_labels_label_id_fkey FOREIGN KEY (label_id) REFERENCES labels(id) ON DELETE CASCADE;
ALTER TABLE public."cards" ADD CONSTRAINT cards_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."cards" ADD CONSTRAINT cards_column_board_fkey FOREIGN KEY (column_id, board_id) REFERENCES columns(id, board_id) ON DELETE CASCADE;
ALTER TABLE public."cards" ADD CONSTRAINT cards_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id) ON DELETE SET NULL;
ALTER TABLE public."columns" ADD CONSTRAINT columns_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."comments" ADD CONSTRAINT comments_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."comments" ADD CONSTRAINT comments_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."labels" ADD CONSTRAINT labels_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."notifications" ADD CONSTRAINT notifications_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."notifications" ADD CONSTRAINT notifications_board_id_fkey FOREIGN KEY (board_id) REFERENCES boards(id) ON DELETE CASCADE;
ALTER TABLE public."notifications" ADD CONSTRAINT notifications_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."notifications" ADD CONSTRAINT notifications_comment_id_fkey FOREIGN KEY (comment_id) REFERENCES comments(id) ON DELETE CASCADE;
ALTER TABLE public."notifications" ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE;
ALTER TABLE public."profiles" ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public."subtasks" ADD CONSTRAINT subtasks_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE;
ALTER TABLE public."subtasks" ADD CONSTRAINT subtasks_checklist_card_fkey FOREIGN KEY (checklist_id, card_id) REFERENCES card_checklists(id, card_id) ON DELETE CASCADE;
ALTER TABLE public."user_device_tokens" ADD CONSTRAINT user_device_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- 4. Chỉ mục (Indexes)
CREATE INDEX IF NOT EXISTS board_invitations_invitee_idx ON public.board_invitations USING btree (invitee_id);
CREATE INDEX IF NOT EXISTS board_invitations_inviter_idx ON public.board_invitations USING btree (inviter_id);
CREATE INDEX IF NOT EXISTS card_checklists_card_id_idx ON public.card_checklists USING btree (card_id);
CREATE INDEX IF NOT EXISTS idx_board_stars_user_id ON public.board_stars USING btree (user_id);
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_token ON public.user_device_tokens USING btree (token);
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_user_id ON public.user_device_tokens USING btree (user_id);
CREATE INDEX IF NOT EXISTS subtasks_checklist_id_idx ON public.subtasks USING btree (checklist_id) WHERE (checklist_id IS NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS board_invitations_pending_idx ON public.board_invitations USING btree (board_id, invitee_id) WHERE (status = 'PENDING'::text);
CREATE UNIQUE INDEX IF NOT EXISTS idx_labels_board_color ON public.labels USING btree (board_id, lower((color_hex)::text));

-- 5. Bật Row Level Security (RLS)
ALTER TABLE public."activity_logs" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."attachments" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."board_invitations" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."board_members" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."board_stars" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."boards" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."card_assignees" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."card_checklists" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."card_labels" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."cards" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."columns" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."comments" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."labels" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."notifications" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."profiles" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."subtasks" ENABLE ROW LEVEL SECURITY;
ALTER TABLE public."user_device_tokens" ENABLE ROW LEVEL SECURITY;

-- 6. Hàm nghiệp vụ & bảo mật (private trước, public sau)
CREATE OR REPLACE FUNCTION private.accept_board_invite_link(link_token text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.can_read_public_attachment(object_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT auth.uid() IS NOT NULL
    AND object_name IS NOT NULL
    AND position('..' in object_name) = 0
    AND position(E'\\' in object_name) = 0
    AND EXISTS (
      SELECT 1
      FROM public.attachments a
      JOIN public.cards c ON c.id = a.card_id
      JOIN public.columns col ON col.id = c.column_id AND col.board_id = c.board_id
      JOIN public.boards b ON b.id = c.board_id
      WHERE a.file_url = object_name
        AND object_name LIKE (b.id::text || '/' || c.id::text || '/%')
        AND NOT b.is_private
        AND NOT b.is_archived
        AND NOT col.is_archived
    );
$function$;

CREATE OR REPLACE FUNCTION private.can_read_public_cover(object_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT auth.uid() IS NOT NULL
    AND object_name IS NOT NULL
    AND position('..' in object_name) = 0
    AND position(E'\\' in object_name) = 0
    AND EXISTS (
      SELECT 1
      FROM public.cards c
      JOIN public.columns col ON col.id = c.column_id AND col.board_id = c.board_id
      JOIN public.boards b ON b.id = c.board_id
      WHERE object_name LIKE (b.id::text || '/' || c.id::text || '/%')
        AND NOT b.is_private
        AND NOT b.is_archived
        AND NOT col.is_archived
    );
$function$;

CREATE OR REPLACE FUNCTION private.can_view_profile(_target_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT auth.uid() IS NOT NULL
    AND _target_id IS NOT NULL
    AND (
      -- 1. Chính mình
      _target_id = auth.uid()
      -- 2. Chung bảng (chủ bảng hoặc thành viên)
      OR EXISTS (
        SELECT 1
        FROM public.boards b
        WHERE (
          b.owner_id = auth.uid()
          OR EXISTS (
            SELECT 1
            FROM public.board_members bm_me
            WHERE bm_me.board_id = b.id
              AND bm_me.user_id = auth.uid()
          )
        )
        AND (
          b.owner_id = _target_id
          OR EXISTS (
            SELECT 1
            FROM public.board_members bm_other
            WHERE bm_other.board_id = b.id
              AND bm_other.user_id = _target_id
          )
        )
      )
      -- 3. Tác giả bình luận trên bảng mình có quyền truy cập
      OR EXISTS (
        SELECT 1
        FROM public.comments cm
        JOIN public.cards c ON c.id = cm.card_id
        JOIN public.boards b ON b.id = c.board_id
        WHERE cm.user_id = _target_id
          AND (
            b.owner_id = auth.uid()
            OR EXISTS (
              SELECT 1
              FROM public.board_members bm
              WHERE bm.board_id = b.id
                AND bm.user_id = auth.uid()
            )
          )
      )
      -- 4. Tác giả nhật ký hoạt động trên bảng mình có quyền truy cập
      OR EXISTS (
        SELECT 1
        FROM public.activity_logs al
        JOIN public.boards b ON b.id = al.board_id
        WHERE al.user_id = _target_id
          AND (
            b.owner_id = auth.uid()
            OR EXISTS (
              SELECT 1
              FROM public.board_members bm
              WHERE bm.board_id = b.id
                AND bm.user_id = auth.uid()
            )
          )
      )
      -- 5. Tác nhân trong thông báo gửi tới chính mình
      OR EXISTS (
        SELECT 1
        FROM public.notifications n
        WHERE n.user_id = auth.uid()
          AND n.actor_id = _target_id
      )
      -- 6. Cùng lời mời tham gia bảng
      OR EXISTS (
        SELECT 1
        FROM public.board_invitations bi
        WHERE (bi.inviter_id = auth.uid() AND bi.invitee_id = _target_id)
           OR (bi.invitee_id = auth.uid() AND bi.inviter_id = _target_id)
      )
    );
$function$;

CREATE OR REPLACE FUNCTION private.can_view_public_board(target_board uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select auth.uid() is not null and exists(
   select 1 from public.boards where id=target_board and not is_private and not is_archived);
$function$;

CREATE OR REPLACE FUNCTION private.can_write_board(target_board uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select public.is_owner_of_board(target_board)
    or exists (
      select 1
      from public.board_members as membership
      where membership.board_id = target_board
        and membership.user_id = (select auth.uid())
        and membership.role in ('OWNER', 'MEMBER')
    )
$function$;

CREATE OR REPLACE FUNCTION private.create_board_invite_link(target_board uuid, member_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.enforce_attachment_file_url()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NOT private.is_valid_attachment_path(NEW.card_id, NEW.file_url) THEN
    RAISE EXCEPTION 'Đường dẫn tệp đính kèm không thuộc bảng và thẻ đích.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.is_valid_attachment_path(_card_id uuid, _file_url text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT _card_id IS NOT NULL
    AND _file_url IS NOT NULL
    AND position('..' in _file_url) = 0
    AND position(E'\\' in _file_url) = 0
    AND EXISTS (
      SELECT 1
      FROM public.cards c
      WHERE c.id = _card_id
        AND _file_url LIKE (c.board_id::text || '/' || c.id::text || '/%')
        AND length(_file_url) > length(c.board_id::text || '/' || c.id::text || '/')
        AND strpos(
          substr(_file_url, length(c.board_id::text || '/' || c.id::text || '/') + 1),
          '/'
        ) = 0
    );
$function$;

CREATE OR REPLACE FUNCTION private.preview_board_invite_link(link_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.public_card_snapshot(target_card uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select to_jsonb(c) || jsonb_build_object(
 'subtasks',coalesce((select jsonb_agg(to_jsonb(s) order by s.position,s.id) from public.subtasks s where s.card_id=c.id),'[]'::jsonb),
 'card_checklists',coalesce((select jsonb_agg(to_jsonb(k) order by k.id) from public.card_checklists k where k.card_id=c.id),'[]'::jsonb),
 'card_labels',coalesce((select jsonb_agg(jsonb_build_object('label',to_jsonb(l)) order by l.id) from public.card_labels cl join public.labels l on l.id=cl.label_id where cl.card_id=c.id),'[]'::jsonb),
 'card_assignees',coalesce((select jsonb_agg(jsonb_build_object('user_id',a.user_id,'profiles',jsonb_build_object('id',p.id,'full_name',p.full_name,'avatar_url',p.avatar_url)) order by a.user_id) from public.card_assignees a join public.profiles p on p.id=a.user_id where a.card_id=c.id),'[]'::jsonb),
 'comments',coalesce((select jsonb_agg(jsonb_build_object('id',m.id)) from public.comments m where m.card_id=c.id),'[]'::jsonb),
 'attachments',coalesce((select jsonb_agg(jsonb_build_object('id',a.id)) from public.attachments a where a.card_id=c.id),'[]'::jsonb))
 from public.cards c where c.id=target_card;
$function$;

CREATE OR REPLACE FUNCTION private.read_public_board(target_board uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.read_public_card(target_card uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.respond_board_invitation(invitation_id uuid, accept_invitation boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION private.revoke_board_invite_links(target_board uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare target public.boards%rowtype;
begin
  select * into target from public.boards where id=target_board for update;
  if auth.uid() is null or not found or target.owner_id<>auth.uid() then
    raise exception 'Chỉ chủ bảng được thu hồi liên kết mời.';
  end if;
  update private.board_invite_links set revoked_at=now() where board_id=target_board and revoked_at is null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.send_board_invitation(target_board uuid, recipient_email text, member_role text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.accept_board_invite_link(link_token text)
 RETURNS uuid
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.accept_board_invite_link(link_token); $function$;

CREATE OR REPLACE FUNCTION public.can_view_public_board(target_board uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select private.can_view_public_board(target_board); $function$;

CREATE OR REPLACE FUNCTION public.create_board_invite_link(target_board uuid, member_role text DEFAULT 'MEMBER'::text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.create_board_invite_link(target_board,member_role); $function$;

CREATE OR REPLACE FUNCTION public.fn_check_and_notify_due_dates()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    r_card RECORD;
    v_recipient_id UUID;
    v_formatted_due TEXT;
    v_total_notified INTEGER := 0;
    v_has_assignees BOOLEAN;
BEGIN
    -- Quét các thẻ có hạn chót trong vòng 24 giờ tới và chưa hoàn thành
    FOR r_card IN
        SELECT c.id AS card_id, c.board_id, c.title AS card_title, c.due_date, c.created_by
        FROM public.cards c
        WHERE c.due_date IS NOT NULL
          AND c.is_completed = FALSE
          AND c.due_date > NOW()
          AND c.due_date <= NOW() + INTERVAL '24 hours'
    LOOP
        v_has_assignees := FALSE;

        -- Định dạng thời gian hạn chót theo giờ Việt Nam
        v_formatted_due := to_char(r_card.due_date AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI "ngày" DD/MM/YYYY');

        -- 1. Gửi thông báo cho tất cả người phụ trách thẻ (card_assignees)
        FOR v_recipient_id IN
            SELECT DISTINCT user_id
            FROM public.card_assignees
            WHERE card_id = r_card.card_id
              AND user_id IS NOT NULL
        LOOP
            v_has_assignees := TRUE;

            -- Kiểm tra chống gửi trùng lặp thông báo trong vòng 24 giờ
            IF NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.user_id = v_recipient_id
                  AND n.card_id = r_card.card_id
                  AND n.type = 'REMINDER'
                  AND n.created_at >= NOW() - INTERVAL '24 hours'
            ) THEN
                INSERT INTO public.notifications (
                    user_id,
                    actor_id,
                    board_id,
                    card_id,
                    type,
                    title,
                    message,
                    is_read,
                    created_at
                ) VALUES (
                    v_recipient_id,
                    COALESCE(r_card.created_by, v_recipient_id),
                    r_card.board_id,
                    r_card.card_id,
                    'REMINDER',
                    'Nhắc nhở hạn chót công việc',
                    'Thẻ "' || COALESCE(r_card.card_title, 'Công việc') || '" sắp đến hạn chót vào ' || v_formatted_due || '.',
                    FALSE,
                    NOW()
                );
                v_total_notified := v_total_notified + 1;
            END IF;
        END LOOP;

        -- 2. Nếu thẻ không có người phụ trách nào, thông báo cho người tạo thẻ (created_by)
        IF NOT v_has_assignees AND r_card.created_by IS NOT NULL THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.user_id = r_card.created_by
                  AND n.card_id = r_card.card_id
                  AND n.type = 'REMINDER'
                  AND n.created_at >= NOW() - INTERVAL '24 hours'
            ) THEN
                INSERT INTO public.notifications (
                    user_id,
                    actor_id,
                    board_id,
                    card_id,
                    type,
                    title,
                    message,
                    is_read,
                    created_at
                ) VALUES (
                    r_card.created_by,
                    r_card.created_by,
                    r_card.board_id,
                    r_card.card_id,
                    'REMINDER',
                    'Nhắc nhở hạn chót công việc',
                    'Thẻ "' || COALESCE(r_card.card_title, 'Công việc') || '" sắp đến hạn chót vào ' || v_formatted_due || '.',
                    FALSE,
                    NOW()
                );
                v_total_notified := v_total_notified + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN v_total_notified;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_log_assignee_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_card_id UUID;
  v_board_id UUID;
  v_card_creator UUID;
  v_user_id UUID;
  v_target_user_id UUID;
  v_assignee_name TEXT;
BEGIN
  v_card_id := COALESCE(NEW.card_id, OLD.card_id);
  v_target_user_id := COALESCE(NEW.user_id, OLD.user_id);

  SELECT c.board_id, c.created_by
    INTO v_board_id, v_card_creator
    FROM public.cards c
   WHERE c.id = v_card_id;

  IF v_board_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  SELECT COALESCE(NULLIF(full_name, ''), email, 'Thành viên')
    INTO v_assignee_name
    FROM public.profiles
   WHERE id = v_target_user_id;

  v_user_id := COALESCE(
    auth.uid(),
    v_target_user_id,
    v_card_creator,
    (SELECT owner_id FROM public.boards WHERE id = v_board_id)
  );

  IF v_user_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'ASSIGNEE_ADDED',
      jsonb_build_object(
        'assignee_name', COALESCE(v_assignee_name, 'Thành viên'),
        'assignee_id', v_target_user_id
      )
    );
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'ASSIGNEE_REMOVED',
      jsonb_build_object(
        'assignee_name', COALESCE(v_assignee_name, 'Thành viên'),
        'assignee_id', v_target_user_id
      )
    );
    RETURN OLD;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_log_attachment_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_card_id UUID;
  v_board_id UUID;
  v_card_creator UUID;
  v_user_id UUID;
BEGIN
  v_card_id := COALESCE(NEW.card_id, OLD.card_id);
  SELECT c.board_id, c.created_by
    INTO v_board_id, v_card_creator
    FROM public.cards c
   WHERE c.id = v_card_id;

  IF v_board_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  v_user_id := COALESCE(
    auth.uid(),
    CASE WHEN TG_OP = 'INSERT' THEN NEW.uploaded_by ELSE OLD.uploaded_by END,
    v_card_creator,
    (SELECT owner_id FROM public.boards WHERE id = v_board_id)
  );

  IF v_user_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'ATTACHMENT_ADDED',
      jsonb_build_object(
        'file_name', NEW.file_name,
        'file_type', COALESCE(NEW.file_type, '')
      )
    );
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'ATTACHMENT_DELETED',
      jsonb_build_object(
        'file_name', OLD.file_name,
        'file_type', COALESCE(OLD.file_type, '')
      )
    );
    RETURN OLD;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_log_card_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id UUID;
  v_board_id UUID;
  v_old_col_title TEXT;
  v_new_col_title TEXT;
BEGIN
  v_board_id := COALESCE(NEW.board_id, (SELECT board_id FROM public.columns WHERE id = NEW.column_id));
  IF v_board_id IS NULL THEN
    RETURN NEW;
  END IF;

  v_user_id := COALESCE(
    auth.uid(),
    NEW.created_by,
    (SELECT owner_id FROM public.boards WHERE id = v_board_id)
  );
  IF v_user_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    SELECT title INTO v_new_col_title FROM public.columns WHERE id = NEW.column_id;
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      NEW.id,
      v_user_id,
      'CARD_CREATED',
      jsonb_build_object(
        'card_title', NEW.title,
        'column_title', COALESCE(v_new_col_title, '')
      )
    );
  ELSIF TG_OP = 'UPDATE' THEN
    -- Đổi cột
    IF OLD.column_id IS DISTINCT FROM NEW.column_id THEN
      SELECT title INTO v_old_col_title FROM public.columns WHERE id = OLD.column_id;
      SELECT title INTO v_new_col_title FROM public.columns WHERE id = NEW.column_id;
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        'CARD_MOVED',
        jsonb_build_object(
          'card_title', NEW.title,
          'from_column', COALESCE(v_old_col_title, ''),
          'to_column', COALESCE(v_new_col_title, '')
        )
      );
    END IF;

    -- Đổi trạng thái hoàn thành
    IF OLD.is_completed IS DISTINCT FROM NEW.is_completed THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        CASE WHEN NEW.is_completed THEN 'CARD_COMPLETED' ELSE 'CARD_REOPENED' END,
        jsonb_build_object('card_title', NEW.title)
      );
    END IF;

    -- Đổi tiêu đề thẻ
    IF OLD.title IS DISTINCT FROM NEW.title THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        'TITLE_UPDATED',
        jsonb_build_object(
          'old_title', OLD.title,
          'new_title', NEW.title
        )
      );
    END IF;

    -- Đổi mô tả thẻ
    IF COALESCE(TRIM(OLD.description), '') IS DISTINCT FROM COALESCE(TRIM(NEW.description), '') THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        'DESCRIPTION_UPDATED',
        jsonb_build_object(
          'card_title', NEW.title,
          'description', COALESCE(NEW.description, '')
        )
      );
    END IF;

    -- Đổi ngày bắt đầu
    IF OLD.start_date IS DISTINCT FROM NEW.start_date THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        CASE WHEN NEW.start_date IS NOT NULL THEN 'START_DATE_SET' ELSE 'START_DATE_REMOVED' END,
        jsonb_build_object(
          'card_title', NEW.title,
          'start_date', NEW.start_date
        )
      );
    END IF;

    -- Đổi ngày hết hạn
    IF OLD.due_date IS DISTINCT FROM NEW.due_date THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        CASE WHEN NEW.due_date IS NOT NULL THEN 'DUE_DATE_SET' ELSE 'DUE_DATE_REMOVED' END,
        jsonb_build_object(
          'card_title', NEW.title,
          'due_date', NEW.due_date
        )
      );
    END IF;

    -- Đổi ảnh bìa
    IF COALESCE(OLD.cover_url, '') IS DISTINCT FROM COALESCE(NEW.cover_url, '') THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        NEW.id,
        v_user_id,
        CASE WHEN NEW.cover_url IS NOT NULL AND NEW.cover_url <> '' THEN 'COVER_UPDATED' ELSE 'COVER_REMOVED' END,
        jsonb_build_object('card_title', NEW.title)
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_log_card_label_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_card_id UUID;
  v_label_id UUID;
  v_board_id UUID;
  v_card_creator UUID;
  v_user_id UUID;
  v_label_name TEXT;
BEGIN
  v_card_id := COALESCE(NEW.card_id, OLD.card_id);
  v_label_id := COALESCE(NEW.label_id, OLD.label_id);

  SELECT c.board_id, c.created_by
    INTO v_board_id, v_card_creator
    FROM public.cards c
   WHERE c.id = v_card_id;

  IF v_board_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  SELECT COALESCE(NULLIF(name, ''), 'Nhãn')
    INTO v_label_name
    FROM public.labels
   WHERE id = v_label_id;

  v_user_id := COALESCE(
    auth.uid(),
    v_card_creator,
    (SELECT owner_id FROM public.boards WHERE id = v_board_id)
  );

  IF v_user_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'LABEL_ADDED',
      jsonb_build_object('label_name', COALESCE(v_label_name, 'Nhãn'))
    );
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'LABEL_REMOVED',
      jsonb_build_object('label_name', COALESCE(v_label_name, 'Nhãn'))
    );
    RETURN OLD;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_log_subtask_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_card_id UUID;
  v_board_id UUID;
  v_card_creator UUID;
  v_user_id UUID;
BEGIN
  v_card_id := COALESCE(NEW.card_id, OLD.card_id);
  SELECT c.board_id, c.created_by
    INTO v_board_id, v_card_creator
    FROM public.cards c
   WHERE c.id = v_card_id;

  IF v_board_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  v_user_id := COALESCE(
    auth.uid(),
    v_card_creator,
    (SELECT owner_id FROM public.boards WHERE id = v_board_id)
  );

  IF v_user_id IS NULL THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'SUBTASK_ADDED',
      jsonb_build_object('subtask_title', NEW.title)
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.is_completed IS DISTINCT FROM NEW.is_completed THEN
      INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
      VALUES (
        v_board_id,
        v_card_id,
        v_user_id,
        CASE WHEN NEW.is_completed THEN 'SUBTASK_COMPLETED' ELSE 'SUBTASK_REOPENED' END,
        jsonb_build_object('subtask_title', NEW.title)
      );
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      v_board_id,
      v_card_id,
      v_user_id,
      'SUBTASK_DELETED',
      jsonb_build_object('subtask_title', OLD.title)
    );
    RETURN OLD;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_notify_on_board_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_board_title TEXT;
    v_actor_id UUID;
    v_actor_name TEXT;
BEGIN
    -- Lấy thông tin bảng
    SELECT title INTO v_board_title
    FROM public.boards
    WHERE id = NEW.board_id;

    -- Xác định actor_id (người mời hoặc owner của board)
    v_actor_id := auth.uid();
    IF v_actor_id IS NULL THEN
        SELECT created_by INTO v_actor_id FROM public.boards WHERE id = NEW.board_id;
    END IF;

    -- Bỏ qua nếu người được thêm là chính người thực hiện (tự tạo bảng)
    IF v_actor_id IS NOT NULL AND v_actor_id = NEW.user_id THEN
        RETURN NEW;
    END IF;

    -- Lấy tên hiển thị của người mời
    SELECT COALESCE(full_name, email, 'Chủ bảng') INTO v_actor_name
    FROM public.profiles
    WHERE id = v_actor_id;

    IF v_actor_name IS NULL THEN
        v_actor_name := 'Chủ bảng';
    END IF;

    -- Thêm thông báo
    INSERT INTO public.notifications (
        user_id,
        actor_id,
        board_id,
        card_id,
        type,
        title,
        message,
        is_read,
        created_at
    ) VALUES (
        NEW.user_id,
        COALESCE(v_actor_id, NEW.user_id),
        NEW.board_id,
        NULL,
        'BOARD_INVITATION',
        'Bạn được thêm vào bảng công việc',
        v_actor_name || ' đã thêm bạn vào bảng "' || COALESCE(v_board_title, 'Bảng công việc') || '"',
        FALSE,
        NOW()
    );

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_notify_on_card_assignee()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_board_id UUID;
    v_card_title TEXT;
    v_actor_id UUID;
    v_actor_name TEXT;
BEGIN
    -- Lấy thông tin card (board_id, title)
    SELECT board_id, title INTO v_board_id, v_card_title
    FROM public.cards
    WHERE id = NEW.card_id;

    -- Xác định actor_id
    v_actor_id := auth.uid();
    IF v_actor_id IS NULL THEN
        SELECT created_by INTO v_actor_id FROM public.cards WHERE id = NEW.card_id;
    END IF;

    -- Bỏ qua nếu tự gán chính mình
    IF v_actor_id IS NOT NULL AND v_actor_id = NEW.user_id THEN
        RETURN NEW;
    END IF;

    -- Lấy tên hiển thị của người thực hiện
    SELECT COALESCE(full_name, email, 'Một thành viên') INTO v_actor_name
    FROM public.profiles
    WHERE id = v_actor_id;

    IF v_actor_name IS NULL THEN
        v_actor_name := 'Một thành viên';
    END IF;

    -- Thêm thông báo vào bảng notifications
    INSERT INTO public.notifications (
        user_id,
        actor_id,
        board_id,
        card_id,
        type,
        title,
        message,
        is_read,
        created_at
    ) VALUES (
        NEW.user_id,
        COALESCE(v_actor_id, NEW.user_id),
        v_board_id,
        NEW.card_id,
        'CARD_ASSIGNED',
        'Bạn được phân công vào thẻ mới',
        v_actor_name || ' đã gán bạn vào thẻ "' || COALESCE(v_card_title, 'Công việc') || '"',
        FALSE,
        NOW()
    );

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_notify_on_card_completed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_actor_id UUID;
    v_actor_name TEXT;
    v_recipient RECORD;
BEGIN
    -- Chỉ xử lý khi trạng thái chuyển từ Chưa hoàn thành sang Hoàn thành
    IF (OLD.is_completed IS DISTINCT FROM NEW.is_completed AND NEW.is_completed = TRUE) THEN
        v_actor_id := auth.uid();
        IF v_actor_id IS NULL THEN
            v_actor_id := NEW.created_by;
        END IF;

        SELECT COALESCE(full_name, email, 'Một thành viên') INTO v_actor_name
        FROM public.profiles
        WHERE id = v_actor_id;

        IF v_actor_name IS NULL THEN
            v_actor_name := 'Một thành viên';
        END IF;

        -- Gửi thông báo tới người tạo thẻ và các thành viên phụ trách (trừ người thao tác)
        FOR v_recipient IN
            SELECT DISTINCT uid AS user_id FROM (
                SELECT created_by AS uid FROM public.cards WHERE id = NEW.id
                UNION
                SELECT user_id AS uid FROM public.card_assignees WHERE card_id = NEW.id
            ) all_users
            WHERE uid IS NOT NULL AND uid <> v_actor_id
        LOOP
            INSERT INTO public.notifications (
                user_id,
                actor_id,
                board_id,
                card_id,
                type,
                title,
                message,
                is_read,
                created_at
            ) VALUES (
                v_recipient.user_id,
                COALESCE(v_actor_id, v_recipient.user_id),
                NEW.board_id,
                NEW.id,
                'CARD_COMPLETED',
                'Thẻ công việc đã hoàn tất',
                v_actor_name || ' đã đánh dấu hoàn thành thẻ "' || COALESCE(NEW.title, 'Công việc') || '"',
                FALSE,
                NOW()
            );
        END LOOP;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_notify_on_comment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_board_id UUID;
    v_card_title TEXT;
    v_actor_id UUID;
    v_actor_name TEXT;
    v_member RECORD;
    v_assignee RECORD;
    v_mentioned_user_ids UUID[] := '{}';
BEGIN
    -- Lay thong tin card (board_id, title)
    SELECT board_id, title INTO v_board_id, v_card_title
    FROM public.cards
    WHERE id = NEW.card_id;

    -- Xac dinh actor_id (nguoi viet binh luan)
    v_actor_id := COALESCE(auth.uid(), NEW.user_id);

    -- Lay ten hien thi cua nguoi viet binh luan
    SELECT COALESCE(full_name, email, 'Một thành viên') INTO v_actor_name
    FROM public.profiles
    WHERE id = v_actor_id;

    IF v_actor_name IS NULL OR v_actor_name = '' THEN
        v_actor_name := 'Một thành viên';
    END IF;

    -- Buoc 1: Quet tat ca thanh vien trong Board de phat hien ai duoc nhac ten (@mention)
    FOR v_member IN
        SELECT DISTINCT p.id AS user_id, p.full_name, p.email
        FROM public.board_members bm
        JOIN public.profiles p ON bm.user_id = p.id
        WHERE bm.board_id = v_board_id
          AND p.id <> v_actor_id
    LOOP
        IF (v_member.full_name IS NOT NULL AND v_member.full_name <> '' AND NEW.content ILIKE '%' || '@' || v_member.full_name || '%')
           OR (v_member.email IS NOT NULL AND v_member.email <> '' AND NEW.content ILIKE '%' || '@' || v_member.email || '%')
        THEN
            v_mentioned_user_ids := array_append(v_mentioned_user_ids, v_member.user_id);

            INSERT INTO public.notifications (
                user_id,
                actor_id,
                board_id,
                card_id,
                comment_id,
                type,
                title,
                message,
                is_read,
                created_at
            ) VALUES (
                v_member.user_id,
                v_actor_id,
                v_board_id,
                NEW.card_id,
                NEW.id,
                'MENTIONED',
                v_actor_name || ' đã nhắc tên bạn trong thẻ "' || COALESCE(v_card_title, 'Công việc') || '"',
                NEW.content,
                FALSE,
                NOW()
            );
        END IF;
    END LOOP;

    -- Buoc 2: Gui thong bao COMMENT_ADDED cho cac thanh vien phu trach the
    FOR v_assignee IN
        SELECT DISTINCT user_id
        FROM public.card_assignees
        WHERE card_id = NEW.card_id
          AND user_id <> v_actor_id
          AND NOT (user_id = ANY(v_mentioned_user_ids))
    LOOP
        INSERT INTO public.notifications (
            user_id,
            actor_id,
            board_id,
            card_id,
            comment_id,
            type,
            title,
            message,
            is_read,
            created_at
        ) VALUES (
            v_assignee.user_id,
            v_actor_id,
            v_board_id,
            NEW.card_id,
            NEW.id,
            'COMMENT_ADDED',
            v_actor_name || ' đã bình luận trong thẻ "' || COALESCE(v_card_title, 'Công việc') || '"',
            NEW.content,
            FALSE,
            NOW()
        );
    END LOOP;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_trigger_push_notification()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_secret text;
BEGIN
  SELECT decrypted_secret INTO v_secret
  FROM vault.decrypted_secrets WHERE name = 'kanban_push_webhook_secret';
  IF v_secret IS NULL OR v_secret = '' THEN
    RAISE WARNING 'Chưa cấu hình xác thực nguồn gửi thông báo.';
    RETURN NEW;
  END IF;
  PERFORM net.http_post(
    url := 'https://<your-project-ref>.supabase.co/functions/v1/send-push-notification',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-kanban-webhook-secret', v_secret
    ),
    body := jsonb_build_object('record', jsonb_build_object(
      'id', NEW.id, 'user_id', NEW.user_id, 'title', NEW.title,
      'message', NEW.message, 'card_id', NEW.card_id,
      'board_id', NEW.board_id, 'type', NEW.type
    ))
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Không thể xếp lịch gửi thông báo đẩy.';
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_board_id_by_card(_card_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT c.board_id FROM public.cards c
  WHERE c.id = _card_id AND public.has_board_access(c.board_id)
  LIMIT 1;
$function$;

CREATE OR REPLACE FUNCTION public.get_dashboard_board_summaries()
 RETURNS TABLE(board_id uuid, total_tasks integer, done_tasks integer, members_count integer, is_starred boolean, member_previews jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  SELECT
    b.id AS board_id,
    COALESCE(card_stats.total_tasks, 0)::integer AS total_tasks,
    COALESCE(card_stats.done_tasks, 0)::integer AS done_tasks,
    COALESCE(member_stats.members_count, 0)::integer AS members_count,
    EXISTS (
      SELECT 1
      FROM public.board_stars bs
      WHERE bs.board_id = b.id
        AND bs.user_id = auth.uid()
    ) AS is_starred,
    COALESCE(preview_stats.member_previews, '[]'::jsonb) AS member_previews
  FROM public.boards b
  LEFT JOIN LATERAL (
    SELECT
      COUNT(*)::integer AS total_tasks,
      COUNT(*) FILTER (WHERE c.is_completed)::integer AS done_tasks
    FROM public.cards c
    JOIN public.columns col ON col.id = c.column_id
    WHERE c.board_id = b.id
      AND NOT col.is_archived
  ) card_stats ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(DISTINCT bm.user_id)::integer AS members_count
    FROM public.board_members bm
    WHERE bm.board_id = b.id
  ) member_stats ON true
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(
      jsonb_build_object(
        'name', top3.display_name,
        'avatar_url', top3.avatar_url
      )
      ORDER BY top3.joined_at, top3.id
    ) AS member_previews
    FROM (
      SELECT m.id, m.joined_at, m.display_name, m.avatar_url
      FROM (
        SELECT DISTINCT ON (bm.user_id)
          bm.id,
          bm.joined_at,
          COALESCE(
            NULLIF(BTRIM(p.full_name), ''),
            NULLIF(BTRIM(p.email), ''),
            'Thành viên'
          ) AS display_name,
          p.avatar_url
        FROM public.board_members bm
        LEFT JOIN public.profiles p ON p.id = bm.user_id
        WHERE bm.board_id = b.id
        ORDER BY bm.user_id, bm.joined_at, bm.id
      ) m
      ORDER BY m.joined_at, m.id
      LIMIT 3
    ) top3
  ) preview_stats ON true;
$function$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    display_name text := COALESCE(
        NULLIF(btrim(NEW.raw_user_meta_data->>'full_name'), ''),
        NULLIF(btrim(NEW.raw_user_meta_data->>'name'), ''),
        NULLIF(split_part(NEW.email, '@', 1), '')
    );
BEGIN
    INSERT INTO public.profiles AS profile (id, email, full_name, avatar_url)
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(display_name, 'Người dùng'),
        COALESCE(NEW.raw_user_meta_data->>'avatar_url', NEW.raw_user_meta_data->>'picture', '')
    )
    ON CONFLICT (id) DO UPDATE SET
        email = COALESCE(EXCLUDED.email, profile.email),
        full_name = COALESCE(display_name, profile.full_name),
        avatar_url = CASE
            WHEN profile.avatar_url IS NULL OR profile.avatar_url = ''
            THEN EXCLUDED.avatar_url
            ELSE profile.avatar_url
        END;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.has_board_access(_board_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.boards 
        WHERE id = _board_id AND owner_id = auth.uid()
    ) OR EXISTS (
        SELECT 1 FROM public.board_members 
        WHERE board_id = _board_id AND user_id = auth.uid()
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.is_owner_of_board(_board_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.boards 
        WHERE id = _board_id AND owner_id = auth.uid()
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.preview_board_invite_link(link_token text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.preview_board_invite_link(link_token); $function$;

CREATE OR REPLACE FUNCTION public.read_public_board(target_board uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select private.read_public_board(target_board); $function$;

CREATE OR REPLACE FUNCTION public.read_public_card(target_card uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select private.read_public_card(target_card); $function$;

CREATE OR REPLACE FUNCTION public.respond_board_invitation(invitation_id uuid, accept_invitation boolean)
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.respond_board_invitation(invitation_id,accept_invitation);
$function$;

CREATE OR REPLACE FUNCTION public.revoke_board_invite_links(target_board uuid)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.revoke_board_invite_links(target_board); $function$;

CREATE OR REPLACE FUNCTION public.send_board_invitation(target_board uuid, recipient_email text, member_role text DEFAULT 'MEMBER'::text)
 RETURNS uuid
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.send_board_invitation(target_board,recipient_email,member_role);
$function$;

CREATE OR REPLACE FUNCTION public.set_offline_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.clock_timestamp();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_profile_confirmed_email()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
    UPDATE public.profiles
    SET email = NEW.email, updated_at = now()
    WHERE id = NEW.id AND email IS DISTINCT FROM NEW.email;
    RETURN NEW;
END;
$function$;

-- 7. Triggers
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION handle_new_user();
CREATE TRIGGER sync_profile_confirmed_email AFTER UPDATE OF email, email_confirmed_at ON auth.users FOR EACH ROW WHEN (((new.email_confirmed_at IS NOT NULL) AND (NULLIF((new.email)::text, ''::text) IS NOT NULL) AND (((old.email)::text IS DISTINCT FROM (new.email)::text) OR (old.email_confirmed_at IS DISTINCT FROM new.email_confirmed_at)))) EXECUTE FUNCTION sync_profile_confirmed_email();
CREATE TRIGGER trg_assignees_activity_log AFTER INSERT OR DELETE ON public.card_assignees FOR EACH ROW EXECUTE FUNCTION fn_log_assignee_activity();
CREATE TRIGGER trg_attachments_activity_log AFTER INSERT OR DELETE ON public.attachments FOR EACH ROW EXECUTE FUNCTION fn_log_attachment_activity();
CREATE TRIGGER trg_boards_server_updated_at BEFORE INSERT OR UPDATE ON public.boards FOR EACH ROW EXECUTE FUNCTION set_offline_updated_at();
CREATE TRIGGER trg_card_labels_activity_log AFTER INSERT OR DELETE ON public.card_labels FOR EACH ROW EXECUTE FUNCTION fn_log_card_label_activity();
CREATE TRIGGER trg_cards_activity_log AFTER INSERT OR UPDATE ON public.cards FOR EACH ROW EXECUTE FUNCTION fn_log_card_activity();
CREATE TRIGGER trg_cards_server_updated_at BEFORE INSERT OR UPDATE ON public.cards FOR EACH ROW EXECUTE FUNCTION set_offline_updated_at();
CREATE TRIGGER trg_columns_server_updated_at BEFORE INSERT OR UPDATE ON public.columns FOR EACH ROW EXECUTE FUNCTION set_offline_updated_at();
CREATE TRIGGER trg_comments_server_updated_at BEFORE INSERT OR UPDATE ON public.comments FOR EACH ROW EXECUTE FUNCTION set_offline_updated_at();
CREATE TRIGGER trg_enforce_attachment_file_url BEFORE INSERT OR UPDATE OF card_id, file_url ON public.attachments FOR EACH ROW EXECUTE FUNCTION private.enforce_attachment_file_url();
CREATE TRIGGER trg_notify_on_board_member AFTER INSERT ON public.board_members FOR EACH ROW EXECUTE FUNCTION fn_notify_on_board_member();
CREATE TRIGGER trg_notify_on_card_assignee AFTER INSERT ON public.card_assignees FOR EACH ROW EXECUTE FUNCTION fn_notify_on_card_assignee();
CREATE TRIGGER trg_notify_on_card_completed AFTER UPDATE ON public.cards FOR EACH ROW EXECUTE FUNCTION fn_notify_on_card_completed();
CREATE TRIGGER trg_notify_on_comment AFTER INSERT ON public.comments FOR EACH ROW EXECUTE FUNCTION fn_notify_on_comment();
CREATE TRIGGER trg_push_on_notification_insert AFTER INSERT ON public.notifications FOR EACH ROW EXECUTE FUNCTION fn_trigger_push_notification();
CREATE TRIGGER trg_subtasks_activity_log AFTER INSERT OR DELETE OR UPDATE ON public.subtasks FOR EACH ROW EXECUTE FUNCTION fn_log_subtask_activity();

-- 8. Chính sách bảo mật RLS (Policies)
CREATE POLICY activity_logs_select_policy ON public.activity_logs AS PERMISSIVE FOR SELECT TO public USING (has_board_access(board_id));
CREATE POLICY attachments_delete_policy ON public.attachments AS PERMISSIVE FOR DELETE TO public USING (((uploaded_by = auth.uid()) OR is_owner_of_board(get_board_id_by_card(card_id))));
CREATE POLICY attachments_insert_policy ON public.attachments AS PERMISSIVE FOR INSERT TO public WITH CHECK (((uploaded_by = auth.uid()) AND has_board_access(get_board_id_by_card(card_id))));
CREATE POLICY attachments_public_board_select ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated USING (((bucket_id = 'attachments'::text) AND private.can_read_public_attachment(name)));
CREATE POLICY attachments_select_policy ON public.attachments AS PERMISSIVE FOR SELECT TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY attachments_valid_file_url_insert ON public.attachments AS RESTRICTIVE FOR INSERT TO public WITH CHECK (private.is_valid_attachment_path(card_id, file_url));
CREATE POLICY attachments_valid_file_url_update ON public.attachments AS RESTRICTIVE FOR UPDATE TO public USING (private.is_valid_attachment_path(card_id, file_url)) WITH CHECK (private.is_valid_attachment_path(card_id, file_url));
CREATE POLICY board_invitations_read ON public.board_invitations AS PERMISSIVE FOR SELECT TO authenticated USING (((invitee_id = ( SELECT auth.uid() AS uid)) OR is_owner_of_board(board_id)));
CREATE POLICY board_members_delete_policy ON public.board_members AS PERMISSIVE FOR DELETE TO public USING ((is_owner_of_board(board_id) OR (user_id = auth.uid())));
CREATE POLICY board_members_insert_policy ON public.board_members AS PERMISSIVE FOR INSERT TO public WITH CHECK ((is_owner_of_board(board_id) AND (user_id = ( SELECT auth.uid() AS uid)) AND ((role)::text = 'OWNER'::text)));
CREATE POLICY board_members_select_policy ON public.board_members AS PERMISSIVE FOR SELECT TO public USING (has_board_access(board_id));
CREATE POLICY board_members_update_policy ON public.board_members AS PERMISSIVE FOR UPDATE TO authenticated USING ((is_owner_of_board(board_id) AND (user_id <> ( SELECT auth.uid() AS uid)) AND ((role)::text <> 'OWNER'::text))) WITH CHECK ((is_owner_of_board(board_id) AND (user_id <> ( SELECT auth.uid() AS uid)) AND ((role)::text = ANY ((ARRAY['MEMBER'::character varying, 'OBSERVER'::character varying])::text[]))));
CREATE POLICY board_stars_delete_policy ON public.board_stars AS PERMISSIVE FOR DELETE TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY board_stars_insert_policy ON public.board_stars AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (((user_id = auth.uid()) AND has_board_access(board_id)));
CREATE POLICY board_stars_select_policy ON public.board_stars AS PERMISSIVE FOR SELECT TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY board_writer_delete ON public.attachments AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_delete ON public.card_assignees AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_delete ON public.card_labels AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_delete ON public.cards AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(board_id));
CREATE POLICY board_writer_delete ON public.columns AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(board_id));
CREATE POLICY board_writer_delete ON public.labels AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(board_id));
CREATE POLICY board_writer_delete ON public.subtasks AS RESTRICTIVE FOR DELETE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO authenticated USING (
CASE
    WHEN (bucket_id <> ALL (ARRAY['covers'::text, 'attachments'::text])) THEN true
    WHEN pg_input_is_valid((storage.foldername(name))[1], 'uuid'::text) THEN private.can_write_board(((storage.foldername(name))[1])::uuid)
    ELSE false
END);
CREATE POLICY board_writer_insert ON public.attachments AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_insert ON public.card_assignees AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_insert ON public.card_labels AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_insert ON public.cards AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_insert ON public.columns AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_insert ON public.labels AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_insert ON public.subtasks AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (
CASE
    WHEN (bucket_id <> ALL (ARRAY['covers'::text, 'attachments'::text])) THEN true
    WHEN pg_input_is_valid((storage.foldername(name))[1], 'uuid'::text) THEN private.can_write_board(((storage.foldername(name))[1])::uuid)
    ELSE false
END);
CREATE POLICY board_writer_update ON public.attachments AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id))) WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_update ON public.card_assignees AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id))) WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_update ON public.card_labels AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id))) WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_update ON public.cards AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(board_id)) WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_update ON public.columns AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(board_id)) WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_update ON public.labels AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(board_id)) WITH CHECK (private.can_write_board(board_id));
CREATE POLICY board_writer_update ON public.subtasks AS RESTRICTIVE FOR UPDATE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id))) WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY board_writer_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO authenticated USING (
CASE
    WHEN (bucket_id <> ALL (ARRAY['covers'::text, 'attachments'::text])) THEN true
    WHEN pg_input_is_valid((storage.foldername(name))[1], 'uuid'::text) THEN private.can_write_board(((storage.foldername(name))[1])::uuid)
    ELSE false
END) WITH CHECK (
CASE
    WHEN (bucket_id <> ALL (ARRAY['covers'::text, 'attachments'::text])) THEN true
    WHEN pg_input_is_valid((storage.foldername(name))[1], 'uuid'::text) THEN private.can_write_board(((storage.foldername(name))[1])::uuid)
    ELSE false
END);
CREATE POLICY boards_delete_policy ON public.boards AS PERMISSIVE FOR DELETE TO public USING ((owner_id = auth.uid()));
CREATE POLICY boards_insert_policy ON public.boards AS PERMISSIVE FOR INSERT TO public WITH CHECK (((auth.uid() IS NOT NULL) AND (owner_id = auth.uid())));
CREATE POLICY boards_select_policy ON public.boards AS PERMISSIVE FOR SELECT TO public USING (((owner_id = ( SELECT auth.uid() AS uid)) OR (id IN ( SELECT board_members.board_id
   FROM board_members
  WHERE (board_members.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY boards_update_policy ON public.boards AS PERMISSIVE FOR UPDATE TO public USING ((owner_id = auth.uid()));
CREATE POLICY card_assignees_delete_policy ON public.card_assignees AS PERMISSIVE FOR DELETE TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY card_assignees_insert_policy ON public.card_assignees AS PERMISSIVE FOR INSERT TO public WITH CHECK ((has_board_access(get_board_id_by_card(card_id)) AND (EXISTS ( SELECT 1
   FROM boards b
  WHERE ((b.id = get_board_id_by_card(card_assignees.card_id)) AND ((b.owner_id = card_assignees.user_id) OR (EXISTS ( SELECT 1
           FROM board_members m
          WHERE ((m.board_id = b.id) AND (m.user_id = card_assignees.user_id))))))))));
CREATE POLICY card_assignees_select_policy ON public.card_assignees AS PERMISSIVE FOR SELECT TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY card_checklists_create ON public.card_checklists AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY card_checklists_delete ON public.card_checklists AS PERMISSIVE FOR DELETE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY card_checklists_read ON public.card_checklists AS PERMISSIVE FOR SELECT TO authenticated USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY card_checklists_update ON public.card_checklists AS PERMISSIVE FOR UPDATE TO authenticated USING (private.can_write_board(get_board_id_by_card(card_id))) WITH CHECK (private.can_write_board(get_board_id_by_card(card_id)));
CREATE POLICY card_labels_delete_policy ON public.card_labels AS PERMISSIVE FOR DELETE TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY card_labels_insert_policy ON public.card_labels AS PERMISSIVE FOR INSERT TO public WITH CHECK ((has_board_access(get_board_id_by_card(card_id)) AND (EXISTS ( SELECT 1
   FROM labels l
  WHERE ((l.id = card_labels.label_id) AND (l.board_id = get_board_id_by_card(card_labels.card_id)))))));
CREATE POLICY card_labels_select_policy ON public.card_labels AS PERMISSIVE FOR SELECT TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY cards_delete_policy ON public.cards AS PERMISSIVE FOR DELETE TO public USING ((is_owner_of_board(board_id) OR (created_by = auth.uid())));
CREATE POLICY cards_insert_policy ON public.cards AS PERMISSIVE FOR INSERT TO public WITH CHECK ((has_board_access(board_id) AND ((created_by IS NULL) OR (created_by = auth.uid()))));
CREATE POLICY cards_select_policy ON public.cards AS PERMISSIVE FOR SELECT TO public USING (has_board_access(board_id));
CREATE POLICY cards_update_policy ON public.cards AS PERMISSIVE FOR UPDATE TO public USING (has_board_access(board_id));
CREATE POLICY columns_delete_policy ON public.columns AS PERMISSIVE FOR DELETE TO public USING (is_owner_of_board(board_id));
CREATE POLICY columns_insert_policy ON public.columns AS PERMISSIVE FOR INSERT TO public WITH CHECK (has_board_access(board_id));
CREATE POLICY columns_select_policy ON public.columns AS PERMISSIVE FOR SELECT TO public USING (has_board_access(board_id));
CREATE POLICY columns_update_policy ON public.columns AS PERMISSIVE FOR UPDATE TO public USING (has_board_access(board_id));
CREATE POLICY comments_delete_policy ON public.comments AS PERMISSIVE FOR DELETE TO authenticated USING ((((user_id = auth.uid()) AND has_board_access(get_board_id_by_card(card_id))) OR is_owner_of_board(get_board_id_by_card(card_id))));
CREATE POLICY comments_insert_policy ON public.comments AS PERMISSIVE FOR INSERT TO public WITH CHECK (((user_id = auth.uid()) AND has_board_access(get_board_id_by_card(card_id))));
CREATE POLICY comments_select_policy ON public.comments AS PERMISSIVE FOR SELECT TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY comments_update_policy ON public.comments AS PERMISSIVE FOR UPDATE TO authenticated USING (((user_id = auth.uid()) AND has_board_access(get_board_id_by_card(card_id)))) WITH CHECK (((user_id = auth.uid()) AND has_board_access(get_board_id_by_card(card_id))));
CREATE POLICY labels_delete_policy ON public.labels AS PERMISSIVE FOR DELETE TO public USING (is_owner_of_board(board_id));
CREATE POLICY labels_insert_policy ON public.labels AS PERMISSIVE FOR INSERT TO public WITH CHECK (has_board_access(board_id));
CREATE POLICY labels_select_policy ON public.labels AS PERMISSIVE FOR SELECT TO public USING (has_board_access(board_id));
CREATE POLICY labels_update_policy ON public.labels AS PERMISSIVE FOR UPDATE TO public USING (has_board_access(board_id));
CREATE POLICY notifications_delete_policy ON public.notifications AS PERMISSIVE FOR DELETE TO public USING ((user_id = auth.uid()));
CREATE POLICY notifications_select_policy ON public.notifications AS PERMISSIVE FOR SELECT TO public USING ((user_id = auth.uid()));
CREATE POLICY notifications_update_policy ON public.notifications AS PERMISSIVE FOR UPDATE TO public USING ((user_id = auth.uid()));
CREATE POLICY profile_avatars_insert ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));
CREATE POLICY profile_avatars_select ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated USING (((bucket_id = 'avatars'::text) AND (((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) OR (EXISTS ( SELECT 1
   FROM profiles profile
  WHERE (((profile.id)::text = (storage.foldername(objects.name))[1]) AND (profile.avatar_url = ('avatars/'::text || objects.name)) AND (EXISTS ( SELECT 1
           FROM boards board
          WHERE ((board.owner_id = profile.id) OR (EXISTS ( SELECT 1
                   FROM board_members member
                  WHERE ((member.board_id = board.id) AND (member.user_id = profile.id)))))))))))));
CREATE POLICY profiles_insert_policy ON public.profiles AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = id));
CREATE POLICY profiles_select_policy ON public.profiles AS PERMISSIVE FOR SELECT TO authenticated USING (private.can_view_profile(id));
CREATE POLICY profiles_update_policy ON public.profiles AS PERMISSIVE FOR UPDATE TO public USING ((auth.uid() = id));
CREATE POLICY storage_attachments_insert ON storage.objects AS PERMISSIVE FOR INSERT TO public WITH CHECK (((bucket_id = 'attachments'::text) AND (auth.uid() IS NOT NULL) AND has_board_access(((storage.foldername(name))[1])::uuid)));
CREATE POLICY storage_attachments_select ON storage.objects AS PERMISSIVE FOR SELECT TO public USING (((bucket_id = 'attachments'::text) AND (auth.uid() IS NOT NULL) AND has_board_access(((storage.foldername(name))[1])::uuid)));
CREATE POLICY storage_covers_insert ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (((bucket_id = 'covers'::text) AND has_board_access(((storage.foldername(name))[1])::uuid)));
CREATE POLICY storage_covers_select ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated USING (((bucket_id = 'covers'::text) AND (auth.uid() IS NOT NULL) AND ((pg_input_is_valid((storage.foldername(name))[1], 'uuid'::text) AND has_board_access(((storage.foldername(name))[1])::uuid)) OR private.can_read_public_cover(name))));
CREATE POLICY storage_objects_delete ON storage.objects AS PERMISSIVE FOR DELETE TO public USING (((auth.uid() = owner) OR ((bucket_id = ANY (ARRAY['covers'::text, 'attachments'::text])) AND is_owner_of_board(((storage.foldername(name))[1])::uuid))));
CREATE POLICY subtasks_delete_policy ON public.subtasks AS PERMISSIVE FOR DELETE TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY subtasks_insert_policy ON public.subtasks AS PERMISSIVE FOR INSERT TO public WITH CHECK (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY subtasks_select_policy ON public.subtasks AS PERMISSIVE FOR SELECT TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY subtasks_update_policy ON public.subtasks AS PERMISSIVE FOR UPDATE TO public USING (has_board_access(get_board_id_by_card(card_id)));
CREATE POLICY user_device_tokens_delete_own ON public.user_device_tokens AS PERMISSIVE FOR DELETE TO public USING ((auth.uid() = user_id));
CREATE POLICY user_device_tokens_insert_own ON public.user_device_tokens AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = user_id));
CREATE POLICY user_device_tokens_select_own ON public.user_device_tokens AS PERMISSIVE FOR SELECT TO public USING ((auth.uid() = user_id));
CREATE POLICY user_device_tokens_update_own ON public.user_device_tokens AS PERMISSIVE FOR UPDATE TO public USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));

-- 9. Cấu hình Storage Buckets
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES ('attachments', 'attachments', false, 20971520, NULL) ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES ('avatars', 'avatars', false, 2097152, '{image/jpeg,image/png,image/webp}'::text[]) ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES ('covers', 'covers', false, 5242880, '{image/jpeg,image/png,image/webp}'::text[]) ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 10. Supabase Realtime Publication
ALTER PUBLICATION supabase_realtime ADD TABLE public.activity_logs;
ALTER PUBLICATION supabase_realtime ADD TABLE public.board_members;
ALTER PUBLICATION supabase_realtime ADD TABLE public.boards;
ALTER PUBLICATION supabase_realtime ADD TABLE public.card_assignees;
ALTER PUBLICATION supabase_realtime ADD TABLE public.card_checklists;
ALTER PUBLICATION supabase_realtime ADD TABLE public.card_labels;
ALTER PUBLICATION supabase_realtime ADD TABLE public.cards;
ALTER PUBLICATION supabase_realtime ADD TABLE public.columns;
ALTER PUBLICATION supabase_realtime ADD TABLE public.comments;
ALTER PUBLICATION supabase_realtime ADD TABLE public.labels;
ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
ALTER PUBLICATION supabase_realtime ADD TABLE public.subtasks;
