-- Siết chính sách UPDATE trên public.board_members:
-- Chỉ chủ bảng được đổi vai trò giữa MEMBER và OBSERVER cho thành viên khác,
-- không được sửa hàng của chính chủ bảng hoặc nâng quyền lên OWNER.
DROP POLICY IF EXISTS board_members_update_policy ON public.board_members;

CREATE POLICY board_members_update_policy ON public.board_members
  FOR UPDATE TO authenticated
  USING (
    is_owner_of_board(board_id)
    AND user_id <> (SELECT auth.uid())
    AND role <> 'OWNER'
  )
  WITH CHECK (
    is_owner_of_board(board_id)
    AND user_id <> (SELECT auth.uid())
    AND role IN ('MEMBER', 'OBSERVER')
  );
