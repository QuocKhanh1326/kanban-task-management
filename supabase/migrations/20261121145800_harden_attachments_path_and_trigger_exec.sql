-- Siết chặt bảo mật đường dẫn tệp đính kèm (chặn đọc chéo tệp giữa các bảng)
-- và thu hồi quyền EXECUTE trực tiếp thừa trên các hàm trigger SECURITY DEFINER.

CREATE OR REPLACE FUNCTION private.is_valid_attachment_path(
  _card_id uuid,
  _file_url text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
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
$$;

REVOKE ALL ON FUNCTION private.is_valid_attachment_path(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_valid_attachment_path(uuid, text) TO authenticated;

-- Chặn mọi thao tác INSERT/UPDATE trên public.attachments có file_url không thuộc đúng bảng/thẻ.
DROP POLICY IF EXISTS attachments_valid_file_url_insert ON public.attachments;
CREATE POLICY attachments_valid_file_url_insert
  ON public.attachments
  AS RESTRICTIVE
  FOR INSERT
  TO public
  WITH CHECK (private.is_valid_attachment_path(card_id, file_url));

DROP POLICY IF EXISTS attachments_valid_file_url_update ON public.attachments;
CREATE POLICY attachments_valid_file_url_update
  ON public.attachments
  AS RESTRICTIVE
  FOR UPDATE
  TO public
  USING (private.is_valid_attachment_path(card_id, file_url))
  WITH CHECK (private.is_valid_attachment_path(card_id, file_url));

-- Ràng buộc tầng trigger để chặn cả đường dẫn sai khi ghi trực tiếp.
CREATE OR REPLACE FUNCTION private.enforce_attachment_file_url()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.is_valid_attachment_path(NEW.card_id, NEW.file_url) THEN
    RAISE EXCEPTION 'Đường dẫn tệp đính kèm không thuộc bảng và thẻ đích.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_attachment_file_url() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_enforce_attachment_file_url ON public.attachments;
CREATE TRIGGER trg_enforce_attachment_file_url
  BEFORE INSERT OR UPDATE OF card_id, file_url
  ON public.attachments
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_attachment_file_url();

-- Phòng thủ theo chiều sâu khi đọc tệp đính kèm của bảng công khai:
-- bắt buộc object_name phải khớp tiền tố <board_id>/<card_id>/ của chính bảng công khai đó.
CREATE OR REPLACE FUNCTION private.can_read_public_attachment(object_name text)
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
$$;

REVOKE ALL ON FUNCTION private.can_read_public_attachment(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_read_public_attachment(text) TO authenticated;

-- Thu hồi quyền EXECUTE trực tiếp thừa trên các hàm trả về trigger trong schema public.
-- Giữ nguyên quyền của các hàm trợ giúp RLS (has_board_access, is_owner_of_board, get_board_id_by_card).
REVOKE EXECUTE ON FUNCTION public.fn_log_assignee_activity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_log_attachment_activity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_log_card_activity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_log_card_label_activity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_log_subtask_activity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_notify_on_board_member() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_notify_on_card_assignee() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_notify_on_card_completed() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_notify_on_comment() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.fn_trigger_push_notification() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_profile_confirmed_email() FROM PUBLIC, anon, authenticated;
