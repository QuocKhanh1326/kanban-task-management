SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE public.columns
  ADD CONSTRAINT columns_id_board_id_key UNIQUE (id, board_id);
ALTER TABLE public.cards
  ADD CONSTRAINT cards_column_board_fkey
  FOREIGN KEY (column_id, board_id) REFERENCES public.columns(id, board_id)
  ON DELETE CASCADE NOT VALID;
ALTER TABLE public.cards VALIDATE CONSTRAINT cards_column_board_fkey;
ALTER TABLE public.cards DROP CONSTRAINT cards_column_id_fkey;

CREATE FUNCTION public.set_offline_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.clock_timestamp();
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.set_offline_updated_at() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_boards_server_updated_at BEFORE INSERT OR UPDATE ON public.boards
FOR EACH ROW EXECUTE FUNCTION public.set_offline_updated_at();
CREATE TRIGGER trg_columns_server_updated_at BEFORE INSERT OR UPDATE ON public.columns
FOR EACH ROW EXECUTE FUNCTION public.set_offline_updated_at();
CREATE TRIGGER trg_cards_server_updated_at BEFORE INSERT OR UPDATE ON public.cards
FOR EACH ROW EXECUTE FUNCTION public.set_offline_updated_at();
CREATE TRIGGER trg_comments_server_updated_at BEFORE INSERT OR UPDATE ON public.comments
FOR EACH ROW EXECUTE FUNCTION public.set_offline_updated_at();
