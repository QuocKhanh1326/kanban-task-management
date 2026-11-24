-- 1. Cập nhật đầy đủ Trigger cho bảng public.cards (bắt cả sửa tiêu đề, mô tả, ngày bắt đầu, hạn chót, ảnh bìa, đổi cột, hoàn thành)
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
$$;

-- 2. Tạo hàm Trigger ghi log cho bảng public.card_labels (Gắn / Gỡ nhãn trên thẻ)
CREATE OR REPLACE FUNCTION public.fn_log_card_label_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
$$;

DROP TRIGGER IF EXISTS trg_card_labels_activity_log ON public.card_labels;
CREATE TRIGGER trg_card_labels_activity_log
AFTER INSERT OR DELETE ON public.card_labels
FOR EACH ROW
EXECUTE FUNCTION public.fn_log_card_label_activity();

-- 3. Chuẩn hóa REPLICA IDENTITY FULL cho activity_logs và comments để Realtime lọc theo card_id chính xác 100%
ALTER TABLE public.activity_logs REPLICA IDENTITY FULL;
ALTER TABLE public.comments REPLICA IDENTITY FULL;

