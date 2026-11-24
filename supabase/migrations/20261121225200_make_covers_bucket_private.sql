-- Chuyển bucket covers sang riêng tư (public = false) và siết chặt policy SELECT:
-- chỉ thành viên có quyền truy cập bảng hoặc người đã đăng nhập xem bảng công khai đang hoạt động
-- mới được đọc đối tượng ảnh bìa trong bucket covers.

UPDATE storage.buckets
SET public = false
WHERE id = 'covers';

CREATE OR REPLACE FUNCTION private.can_read_public_cover(object_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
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
$$;

REVOKE ALL ON FUNCTION private.can_read_public_cover(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_read_public_cover(text) TO authenticated;

DROP POLICY IF EXISTS storage_covers_public_select ON storage.objects;
DROP POLICY IF EXISTS storage_covers_select ON storage.objects;

CREATE POLICY storage_covers_select
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'covers'
    AND auth.uid() IS NOT NULL
    AND (
      (
        pg_input_is_valid((storage.foldername(name))[1], 'uuid')
        AND has_board_access(((storage.foldername(name))[1])::uuid)
      )
      OR private.can_read_public_cover(name)
    )
  );
