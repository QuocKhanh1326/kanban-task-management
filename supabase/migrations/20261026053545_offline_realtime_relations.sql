DO $$
DECLARE item text;
BEGIN
  FOREACH item IN ARRAY ARRAY['boards','board_members','labels','card_labels','card_assignees']
  LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename=item) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', item);
    END IF;
  END LOOP;
END $$;
