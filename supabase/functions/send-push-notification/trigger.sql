-- Hợp đồng trigger đang chạy: đọc bí mật từ Vault, không chứa giá trị bí mật.
-- Đây là định nghĩa để truy vết; không tự chạy chỉ vì sao chép tệp vào repo.
CREATE OR REPLACE FUNCTION public.fn_trigger_push_notification()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_secret text;
BEGIN
  SELECT decrypted_secret INTO v_secret
  FROM vault.decrypted_secrets WHERE name = 'kanban_push_webhook_secret';
  IF v_secret IS NULL OR v_secret = '' THEN
    RAISE WARNING 'Chưa cấu hình xác thực nguồn gửi thông báo.';
    RETURN NEW;
  END IF;
  PERFORM net.http_post(
    url := 'https://<your-project-ref>.supabase.co/functions/v1/send-push-notification',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-kanban-webhook-secret', v_secret
    ),
    body := jsonb_build_object('record', jsonb_build_object(
      'id', NEW.id, 'user_id', NEW.user_id, 'title', NEW.title,
      'message', NEW.message, 'card_id', NEW.card_id,
      'board_id', NEW.board_id, 'type', NEW.type
    ))
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Không thể xếp lịch gửi thông báo đẩy.';
  RETURN NEW;
END;
$function$

