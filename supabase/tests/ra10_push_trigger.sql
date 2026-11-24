-- Cấp ra10.push_test_user bằng set_config trong cùng giao dịch trước khối DO.
-- Tạo fixture riêng. Ca lỗi chỉ đổi header của đúng request fixture trong outbox,
-- không đổi Vault, Edge Secrets, trigger hoặc request nghiệp vụ khác.
BEGIN;
DO $fixture$
DECLARE
  u uuid := nullif(current_setting('ra10.push_test_user',true),'')::uuid;
  b uuid := gen_random_uuid();
  good uuid := gen_random_uuid();
  bad uuid := gen_random_uuid();
  good_request bigint;
  bad_request bigint;
  n integer;
BEGIN
  IF u IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=u) THEN
    RAISE EXCEPTION 'Cần chọn đúng tài khoản thử được phép.';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.user_device_tokens WHERE user_id=u) THEN
    RAISE EXCEPTION 'Tài khoản thử chưa có token thiết bị.';
  END IF;
  INSERT INTO public.boards(id,title,owner_id)
    VALUES(b,'Kiểm thử SEC02 ' || b::text,u);
  INSERT INTO public.notifications(id,user_id,actor_id,board_id,type,title,message)
    VALUES
      (good,u,u,b,'GENERAL','Kiểm tra backend SEC-02','Kiểm tra trigger gửi push hợp lệ.'),
      (bad,u,u,b,'GENERAL','Kiểm tra lỗi backend SEC-02','Request này cố ý sai xác thực và không được gửi push.');
  SELECT count(*),min(id) INTO n,good_request FROM net.http_request_queue
    WHERE url='https://ohzmmhbffqzgvfnygdag.supabase.co/functions/v1/send-push-notification'
      AND convert_from(body,'UTF8')::jsonb->'record'->>'id'=good::text;
  IF n<>1 THEN RAISE EXCEPTION 'Trigger không tạo đúng một request hợp lệ.'; END IF;
  SELECT count(*),min(id) INTO n,bad_request FROM net.http_request_queue
    WHERE url='https://ohzmmhbffqzgvfnygdag.supabase.co/functions/v1/send-push-notification'
      AND convert_from(body,'UTF8')::jsonb->'record'->>'id'=bad::text;
  IF n<>1 THEN RAISE EXCEPTION 'Trigger không tạo đúng một request đối chứng.'; END IF;
  UPDATE net.http_request_queue
    SET headers=headers || jsonb_build_object('x-kanban-webhook-secret','ra10-invalid-' || bad::text)
    WHERE id=bad_request
      AND convert_from(body,'UTF8')::jsonb->'record'->>'id'=bad::text;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'Không khớp request fixture cần kiểm tra lỗi.'; END IF;
  PERFORM set_config('ra10.sec02_board',b::text,true);
  PERFORM set_config('ra10.sec02_good',good::text,true);
  PERFORM set_config('ra10.sec02_bad',bad::text,true);
  PERFORM set_config('ra10.sec02_good_request',good_request::text,true);
  PERFORM set_config('ra10.sec02_bad_request',bad_request::text,true);
END;
$fixture$;
SELECT json_build_object(
  'board_id',current_setting('ra10.sec02_board'),
  'good_notification',current_setting('ra10.sec02_good'),
  'bad_notification',current_setting('ra10.sec02_bad'),
  'good_request',current_setting('ra10.sec02_good_request')::bigint,
  'bad_request',current_setting('ra10.sec02_bad_request')::bigint
) AS fixture;
COMMIT;
