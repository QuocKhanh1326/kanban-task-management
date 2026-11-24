-- Siết chặt quyền UPDATE/DELETE trên public.comments:
-- tác giả chỉ được sửa/xóa bình luận của mình khi vẫn còn quyền truy cập bảng.
-- Chủ bảng vẫn giữ quyền xóa mọi bình luận trên bảng của mình.

DROP POLICY IF EXISTS comments_update_policy ON public.comments;
CREATE POLICY comments_update_policy
  ON public.comments
  FOR UPDATE
  TO authenticated
  USING (
    user_id = auth.uid()
    AND has_board_access(get_board_id_by_card(card_id))
  )
  WITH CHECK (
    user_id = auth.uid()
    AND has_board_access(get_board_id_by_card(card_id))
  );

DROP POLICY IF EXISTS comments_delete_policy ON public.comments;
CREATE POLICY comments_delete_policy
  ON public.comments
  FOR DELETE
  TO authenticated
  USING (
    (
      user_id = auth.uid()
      AND has_board_access(get_board_id_by_card(card_id))
    )
    OR is_owner_of_board(get_board_id_by_card(card_id))
  );
