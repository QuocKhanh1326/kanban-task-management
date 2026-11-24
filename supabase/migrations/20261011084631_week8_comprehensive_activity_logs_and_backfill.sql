-- 1. Cập nhật hàm Trigger ghi log cho bảng public.cards
CREATE OR REPLACE FUNCTION public.fn_log_card_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
  END IF;

  RETURN NEW;
END;
$$;

-- 2. Tạo hàm Trigger ghi log cho bảng public.attachments (Đính kèm / Xóa tệp)
CREATE OR REPLACE FUNCTION public.fn_log_attachment_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
$$;

DROP TRIGGER IF EXISTS trg_attachments_activity_log ON public.attachments;
CREATE TRIGGER trg_attachments_activity_log
AFTER INSERT OR DELETE ON public.attachments
FOR EACH ROW
EXECUTE FUNCTION public.fn_log_attachment_activity();

-- 3. Tạo hàm Trigger ghi log cho bảng public.subtasks (Việc cần làm)
CREATE OR REPLACE FUNCTION public.fn_log_subtask_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
$$;

DROP TRIGGER IF EXISTS trg_subtasks_activity_log ON public.subtasks;
CREATE TRIGGER trg_subtasks_activity_log
AFTER INSERT OR UPDATE OR DELETE ON public.subtasks
FOR EACH ROW
EXECUTE FUNCTION public.fn_log_subtask_activity();

-- 4. Tạo hàm Trigger ghi log cho bảng public.card_assignees (Thành viên thẻ)
CREATE OR REPLACE FUNCTION public.fn_log_assignee_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
$$;

DROP TRIGGER IF EXISTS trg_assignees_activity_log ON public.card_assignees;
CREATE TRIGGER trg_assignees_activity_log
AFTER INSERT OR DELETE ON public.card_assignees
FOR EACH ROW
EXECUTE FUNCTION public.fn_log_assignee_activity();

-- 5. Backfill dữ liệu lịch sử cho các thẻ, tệp đính kèm và việc cần làm hiện có
INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details, created_at)
SELECT
  c.board_id,
  c.id,
  COALESCE(c.created_by, b.owner_id),
  'CARD_CREATED',
  jsonb_build_object(
    'card_title', c.title,
    'column_title', COALESCE(col.title, '')
  ),
  c.created_at
FROM public.cards c
JOIN public.boards b ON b.id = c.board_id
LEFT JOIN public.columns col ON col.id = c.column_id
WHERE COALESCE(c.created_by, b.owner_id) IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.activity_logs al
    WHERE al.card_id = c.id AND al.action_type = 'CARD_CREATED'
  );

INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details, created_at)
SELECT
  c.board_id,
  a.card_id,
  COALESCE(a.uploaded_by, c.created_by, b.owner_id),
  'ATTACHMENT_ADDED',
  jsonb_build_object(
    'file_name', a.file_name,
    'file_type', COALESCE(a.file_type, '')
  ),
  a.created_at
FROM public.attachments a
JOIN public.cards c ON c.id = a.card_id
JOIN public.boards b ON b.id = c.board_id
WHERE COALESCE(a.uploaded_by, c.created_by, b.owner_id) IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.activity_logs al
    WHERE al.card_id = a.card_id
      AND al.action_type = 'ATTACHMENT_ADDED'
      AND al.details->>'file_name' = a.file_name
  );

INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details, created_at)
SELECT
  c.board_id,
  s.card_id,
  COALESCE(c.created_by, b.owner_id),
  'SUBTASK_ADDED',
  jsonb_build_object('subtask_title', s.title),
  s.created_at
FROM public.subtasks s
JOIN public.cards c ON c.id = s.card_id
JOIN public.boards b ON b.id = c.board_id
WHERE COALESCE(c.created_by, b.owner_id) IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.activity_logs al
    WHERE al.card_id = s.card_id
      AND al.action_type = 'SUBTASK_ADDED'
      AND al.details->>'subtask_title' = s.title
  );

