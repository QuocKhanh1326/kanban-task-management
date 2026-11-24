-- RA10: phạm vi đã được người dùng duyệt.
-- Không chứa bí mật. Không thêm bảng hoặc sửa dữ liệu nghiệp vụ.

-- Ảnh bìa vẫn đọc công khai; tải mới cần quyền trên bảng.
DROP POLICY storage_covers_public_all ON storage.objects;
DROP POLICY storage_covers_insert ON storage.objects;
CREATE POLICY storage_covers_insert ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'covers'
  AND public.has_board_access(((storage.foldername(name))[1])::uuid)
);
-- Giữ policy đọc và xóa hiện hành: chủ tệp hoặc chủ bảng theo storage_objects_delete.
-- Ứng dụng dùng upload với upsert=false, không cần quyền UPDATE đối tượng.

-- Thông báo và nhật ký được tạo bởi trigger SECURITY DEFINER, không nhận bản ghi từ client.
DROP POLICY notifications_insert_policy ON public.notifications;
DROP POLICY activity_logs_insert_policy ON public.activity_logs;
REVOKE INSERT ON public.notifications, public.activity_logs FROM anon, authenticated;

-- Chỉ lịch chạy và dịch vụ máy chủ được gọi tác vụ nhắc hạn.
REVOKE ALL ON FUNCTION public.fn_check_and_notify_due_dates() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_check_and_notify_due_dates() TO service_role;

-- Chốt đường tìm đối tượng cho các hàm đặc quyền còn thiếu cấu hình.
ALTER FUNCTION public.has_board_access(uuid) SET search_path = public, pg_temp;
ALTER FUNCTION public.is_owner_of_board(uuid) SET search_path = public, pg_temp;
ALTER FUNCTION public.get_board_id_by_card(uuid) SET search_path = public, pg_temp;
ALTER FUNCTION public.handle_new_user() SET search_path = public, pg_temp;
ALTER FUNCTION public.fn_notify_on_comment() SET search_path = public, pg_temp;
ALTER FUNCTION public.fn_trigger_push_notification() SET search_path = public, pg_temp;
ALTER FUNCTION public.fn_check_and_notify_due_dates() SET search_path = public, pg_temp;

-- Không để RPC trợ giúp tiết lộ mã bảng của thẻ ngoài quyền truy cập.
CREATE OR REPLACE FUNCTION public.get_board_id_by_card(_card_id uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
  SELECT c.board_id FROM public.cards c
  WHERE c.id = _card_id AND public.has_board_access(c.board_id)
  LIMIT 1;
$function$;

-- Quan hệ thẻ–nhãn phải cùng bảng, kể cả khi gửi request ngoài ứng dụng.
ALTER POLICY card_labels_insert_policy ON public.card_labels
WITH CHECK (
  public.has_board_access(public.get_board_id_by_card(card_id))
  AND EXISTS (
    SELECT 1 FROM public.labels l
    WHERE l.id = label_id AND l.board_id = public.get_board_id_by_card(card_id)
  )
);
-- Người được phân công phải là chủ bảng hoặc thành viên của bảng đó.
ALTER POLICY card_assignees_insert_policy ON public.card_assignees
WITH CHECK (
  public.has_board_access(public.get_board_id_by_card(card_id))
  AND EXISTS (
    SELECT 1 FROM public.boards b
    WHERE b.id = public.get_board_id_by_card(card_id)
      AND (
        b.owner_id = card_assignees.user_id
        OR EXISTS (
          SELECT 1 FROM public.board_members m
          WHERE m.board_id = b.id AND m.user_id = card_assignees.user_id
        )
      )
  )
);
