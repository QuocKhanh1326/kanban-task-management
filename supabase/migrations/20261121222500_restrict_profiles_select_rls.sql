-- Siết chặt quyền SELECT trên public.profiles để chặn cào danh sách email toàn hệ thống.
-- Người dùng đăng nhập chỉ được đọc hồ sơ của chính mình, người chung bảng,
-- tác giả bình luận/hoạt động trên bảng mình có quyền truy cập,
-- tác nhân trong thông báo gửi cho mình, hoặc đối tác trong cùng lời mời bảng.

CREATE OR REPLACE FUNCTION private.can_view_profile(_target_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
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
$$;

REVOKE ALL ON FUNCTION private.can_view_profile(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_view_profile(uuid) TO authenticated;

DROP POLICY IF EXISTS profiles_select_policy ON public.profiles;
CREATE POLICY profiles_select_policy
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (private.can_view_profile(id));
