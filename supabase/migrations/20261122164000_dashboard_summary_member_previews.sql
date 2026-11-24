-- Bổ sung danh sách xem trước tối đa 3 thành viên (tên và avatar_url)
-- vào RPC tóm tắt Dashboard để hiển thị ngay cụm avatar sau khi cài lại ứng dụng.

DROP FUNCTION IF EXISTS public.get_dashboard_board_summaries();

CREATE FUNCTION public.get_dashboard_board_summaries()
RETURNS TABLE (
  board_id uuid,
  total_tasks integer,
  done_tasks integer,
  members_count integer,
  is_starred boolean,
  member_previews jsonb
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
$$;

REVOKE ALL ON FUNCTION public.get_dashboard_board_summaries() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_dashboard_board_summaries() TO authenticated;
