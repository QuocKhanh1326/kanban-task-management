CREATE TABLE IF NOT EXISTS public.card_dependencies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  board_id uuid NOT NULL REFERENCES public.boards(id) ON DELETE CASCADE,
  predecessor_card_id uuid NOT NULL REFERENCES public.cards(id) ON DELETE CASCADE,
  successor_card_id uuid NOT NULL REFERENCES public.cards(id) ON DELETE CASCADE,
  created_by uuid DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT card_dependencies_no_self CHECK (predecessor_card_id <> successor_card_id),
  CONSTRAINT card_dependencies_unique_edge UNIQUE (predecessor_card_id, successor_card_id)
);

CREATE INDEX IF NOT EXISTS idx_card_dependencies_board_id
  ON public.card_dependencies (board_id);

CREATE INDEX IF NOT EXISTS idx_card_dependencies_predecessor
  ON public.card_dependencies (predecessor_card_id);

CREATE INDEX IF NOT EXISTS idx_card_dependencies_successor
  ON public.card_dependencies (successor_card_id);

CREATE OR REPLACE FUNCTION public.fn_validate_card_dependency()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_pred_board uuid;
  v_succ_board uuid;
  v_has_cycle boolean;
BEGIN
  SELECT board_id INTO v_pred_board
  FROM public.cards
  WHERE id = NEW.predecessor_card_id;

  SELECT board_id INTO v_succ_board
  FROM public.cards
  WHERE id = NEW.successor_card_id;

  IF v_pred_board IS NULL OR v_succ_board IS NULL
     OR v_pred_board <> NEW.board_id
     OR v_succ_board <> NEW.board_id THEN
    RAISE EXCEPTION 'Hai thẻ phụ thuộc phải thuộc cùng một bảng';
  END IF;

  WITH RECURSIVE reachable(card_id) AS (
    SELECT NEW.successor_card_id
    UNION
    SELECT cd.successor_card_id
    FROM public.card_dependencies cd
    JOIN reachable r ON cd.predecessor_card_id = r.card_id
    WHERE cd.board_id = NEW.board_id
      AND (TG_OP = 'INSERT' OR cd.id <> NEW.id)
  )
  SELECT EXISTS (
    SELECT 1 FROM reachable WHERE card_id = NEW.predecessor_card_id
  ) INTO v_has_cycle;

  IF v_has_cycle THEN
    RAISE EXCEPTION 'Phụ thuộc tạo thành vòng lặp không hợp lệ';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_card_dependency ON public.card_dependencies;
CREATE TRIGGER trg_validate_card_dependency
  BEFORE INSERT OR UPDATE ON public.card_dependencies
  FOR EACH ROW
  EXECUTE FUNCTION public.fn_validate_card_dependency();

ALTER TABLE public.card_dependencies ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS card_dependencies_select_policy ON public.card_dependencies;
CREATE POLICY card_dependencies_select_policy
  ON public.card_dependencies
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (has_board_access(board_id));

DROP POLICY IF EXISTS card_dependencies_insert_policy ON public.card_dependencies;
CREATE POLICY card_dependencies_insert_policy
  ON public.card_dependencies
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (
    private.can_write_board(board_id)
    AND (created_by IS NULL OR created_by = (SELECT auth.uid()))
  );

DROP POLICY IF EXISTS card_dependencies_delete_policy ON public.card_dependencies;
CREATE POLICY card_dependencies_delete_policy
  ON public.card_dependencies
  AS PERMISSIVE
  FOR DELETE
  TO authenticated
  USING (private.can_write_board(board_id));

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'card_dependencies'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.card_dependencies;
  END IF;
END
$$;
