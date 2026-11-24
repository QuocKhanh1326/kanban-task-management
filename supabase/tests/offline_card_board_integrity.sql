BEGIN;
CREATE TEMP TABLE offline_check_columns(id uuid PRIMARY KEY,board_id uuid NOT NULL,UNIQUE(id,board_id)) ON COMMIT DROP;
CREATE TEMP TABLE offline_check_cards(id uuid PRIMARY KEY,column_id uuid NOT NULL,board_id uuid NOT NULL) ON COMMIT DROP;
DO $test$ DECLARE definition text; BEGIN
FOR definition IN SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.cards'::regclass AND confrelid='public.columns'::regclass LOOP
EXECUTE 'ALTER TABLE pg_temp.offline_check_cards ADD ' || replace(replace(definition,'REFERENCES public.columns','REFERENCES pg_temp.offline_check_columns'),'REFERENCES columns','REFERENCES pg_temp.offline_check_columns');
END LOOP;
INSERT INTO pg_temp.offline_check_columns VALUES ('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002');
PERFORM set_config('offline_check.cross_board_rejected','false',true);
BEGIN
INSERT INTO pg_temp.offline_check_cards VALUES ('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000004');
EXCEPTION WHEN foreign_key_violation THEN PERFORM set_config('offline_check.cross_board_rejected','true',true);
END;
IF NOT current_setting('offline_check.cross_board_rejected')::boolean THEN
  RAISE EXCEPTION 'Khóa ngoại chấp nhận thẻ liên kết sai bảng.';
END IF;
END $test$;
SELECT current_setting('offline_check.cross_board_rejected')::boolean AS cross_board_rejected;
CREATE TEMP TABLE offline_timestamp_test (id integer PRIMARY KEY,updated_at timestamptz NOT NULL) ON COMMIT DROP;
CREATE TRIGGER offline_timestamp_guard BEFORE INSERT OR UPDATE ON offline_timestamp_test
FOR EACH ROW EXECUTE FUNCTION public.set_offline_updated_at();
INSERT INTO offline_timestamp_test VALUES (1, '2099-01-01T00:00:00Z');
DO $test$ BEGIN
IF (SELECT count(*) FROM pg_trigger WHERE tgfoid='public.set_offline_updated_at()'::regprocedure
  AND tgrelid IN ('public.boards'::regclass,'public.columns'::regclass,
    'public.cards'::regclass,'public.comments'::regclass) AND tgenabled IN ('O','A')) != 4 THEN
  RAISE EXCEPTION 'Thiếu trigger quản lý thời gian trên bảng nghiệp vụ.';
END IF;
IF (SELECT abs(extract(epoch FROM (clock_timestamp()-updated_at))) > 5 FROM offline_timestamp_test) THEN
  RAISE EXCEPTION 'Mốc tương lai của client chưa bị loại bỏ.';
END IF;
UPDATE offline_timestamp_test SET updated_at='1970-01-01T00:00:00Z';
IF (SELECT abs(extract(epoch FROM (clock_timestamp()-updated_at))) > 5 FROM offline_timestamp_test) THEN
  RAISE EXCEPTION 'Mốc quá khứ của client chưa bị loại bỏ.';
END IF;
END $test$;
SELECT true AS schema_and_timestamps_passed;
ROLLBACK;
