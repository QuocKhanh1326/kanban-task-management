-- Đồng bộ trạng thái ghim sao bảng theo từng người dùng (board_stars)
-- và cung cấp RPC tóm tắt nhẹ cho Dashboard (tổng việc, việc đã xong, số thành viên, ghim sao)
-- để hiển thị tức thì sau khi cài lại ứng dụng mà không phải chờ tải toàn bộ thẻ.

CREATE TABLE IF NOT EXISTS public.board_stars (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  board_id uuid NOT NULL REFERENCES public.boards(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, board_id)
);

CREATE INDEX IF NOT EXISTS idx_board_stars_user_id ON public.board_stars (user_id);

ALTER TABLE public.board_stars ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS board_stars_select_policy ON public.board_stars;
CREATE POLICY board_stars_select_policy
  ON public.board_stars
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS board_stars_insert_policy ON public.board_stars;
CREATE POLICY board_stars_insert_policy
  ON public.board_stars
  FOR INSERT
  TO authenticated
  WITH CHECK (
    user_id = auth.uid()
    AND has_board_access(board_id)
  );

DROP POLICY IF EXISTS board_stars_delete_policy ON public.board_stars;
CREATE POLICY board_stars_delete_policy
  ON public.board_stars
  FOR DELETE
  TO authenticated
  USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.get_dashboard_board_summaries()
RETURNS TABLE (
  board_id uuid,
  total_tasks integer,
  done_tasks integer,
  members_count integer,
  is_starred boolean
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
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
    ) AS is_starred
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
  ) member_stats ON true;
$$;

REVOKE ALL ON FUNCTION public.get_dashboard_board_summaries() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_dashboard_board_summaries() TO authenticated;
