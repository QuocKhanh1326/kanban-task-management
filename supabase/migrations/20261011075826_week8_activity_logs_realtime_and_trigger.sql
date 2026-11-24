DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'activity_logs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.activity_logs;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.fn_log_card_activity()
RETURNS TRIGGER AS $$
DECLARE
  v_user_id UUID;
  v_old_col_title TEXT;
  v_new_col_title TEXT;
BEGIN
  v_user_id := COALESCE(auth.uid(), NEW.created_by);
  IF v_user_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    SELECT title INTO v_new_col_title FROM public.columns WHERE id = NEW.column_id;
    INSERT INTO public.activity_logs (board_id, card_id, user_id, action_type, details)
    VALUES (
      NEW.board_id,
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
        NEW.board_id,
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
        NEW.board_id,
        NEW.id,
        v_user_id,
        CASE WHEN NEW.is_completed THEN 'CARD_COMPLETED' ELSE 'CARD_REOPENED' END,
        jsonb_build_object('card_title', NEW.title)
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cards_activity_log ON public.cards;
CREATE TRIGGER trg_cards_activity_log
AFTER INSERT OR UPDATE ON public.cards
FOR EACH ROW
EXECUTE FUNCTION public.fn_log_card_activity();
