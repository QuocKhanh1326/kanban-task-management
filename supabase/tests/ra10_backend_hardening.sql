-- Kiểm tra RA10 trên máy chủ; dữ liệu thử chỉ tồn tại trong giao dịch và luôn rollback.
-- Không gửi push thực: pg_net chỉ bắt đầu request sau COMMIT.
BEGIN;
DO $test$
BEGIN
  IF has_table_privilege('authenticated','public.notifications','INSERT')
     OR has_table_privilege('authenticated','public.activity_logs','INSERT') THEN
    RAISE EXCEPTION 'Client vẫn có quyền tự tạo thông báo hoặc nhật ký.';
  END IF;
  IF has_function_privilege('anon','public.fn_check_and_notify_due_dates()','EXECUTE')
     OR has_function_privilege('authenticated','public.fn_check_and_notify_due_dates()','EXECUTE') THEN
    RAISE EXCEPTION 'Client vẫn gọi được tác vụ nhắc hạn.';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage'
      AND tablename='objects' AND policyname='storage_covers_public_all') THEN
    RAISE EXCEPTION 'Ảnh bìa vẫn có policy ghi công khai.';
  END IF;
END;
$test$;

DO $fixture$
DECLARE
  u uuid;
  outsider uuid;
  b uuid := gen_random_uuid();
  b2 uuid := gen_random_uuid();
  foreign_b uuid := gen_random_uuid();
  col uuid := gen_random_uuid();
  foreign_col uuid := gen_random_uuid();
  foreign_card uuid := gen_random_uuid();
  card uuid := gen_random_uuid();
  label uuid := gen_random_uuid();
  wrong_label uuid := gen_random_uuid();
BEGIN
  SELECT id INTO STRICT u FROM auth.users WHERE email='khanhhcafk@gmail.com';
  SELECT id INTO outsider FROM public.profiles WHERE id<>u LIMIT 1;
  IF outsider IS NULL THEN RAISE EXCEPTION 'Thiếu hồ sơ thử cho vai trò người ngoài.'; END IF;
  PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
  PERFORM set_config('ra10.user',u::text,true);
  PERFORM set_config('ra10.outsider',outsider::text,true);
  PERFORM set_config('ra10.board',b::text,true);
  PERFORM set_config('ra10.foreign_board',foreign_b::text,true);
  PERFORM set_config('ra10.card',card::text,true);
  PERFORM set_config('ra10.foreign_card',foreign_card::text,true);
  PERFORM set_config('ra10.label',label::text,true);
  PERFORM set_config('ra10.wrong_label',wrong_label::text,true);
  INSERT INTO public.boards(id,title,owner_id) VALUES
    (b,'Kiểm thử quyền RA10',u),(b2,'Kiểm thử nhãn khác bảng RA10',u),
    (foreign_b,'Kiểm thử không có quyền RA10',outsider);
  INSERT INTO public.columns(id,board_id,title,position) VALUES(col,b,'Cột kiểm thử',1),(foreign_col,foreign_b,'Cột ngoài quyền',1);
  INSERT INTO public.cards(id,board_id,column_id,title,position,created_by)
    VALUES(card,b,col,'Thẻ kiểm thử',1,u),(foreign_card,foreign_b,foreign_col,'Thẻ ngoài quyền',1,outsider);
  INSERT INTO public.labels(id,board_id,name,color_hex)
    VALUES(label,b,'Nhãn cùng bảng','#000000'),(wrong_label,b2,'Nhãn khác bảng','#000000');

  PERFORM set_config('ra10.own_notification',gen_random_uuid()::text,true);
  PERFORM set_config('ra10.other_notification',gen_random_uuid()::text,true);
  INSERT INTO public.notifications(id,user_id,actor_id,board_id,type,title,message,is_read) VALUES
    (current_setting('ra10.own_notification')::uuid,u,u,b,'GENERAL','Kiểm thử quyền RA10','Chỉ giữ trong giao dịch rollback',false),
    (current_setting('ra10.other_notification')::uuid,outsider,u,b,'GENERAL','Kiểm thử quyền RA10','Chỉ giữ trong giao dịch rollback',false);
END;
$fixture$;

SET LOCAL ROLE authenticated;
DO $check$
DECLARE
  c uuid := current_setting('ra10.card')::uuid;
  u uuid := current_setting('ra10.user')::uuid;
  outsider uuid := current_setting('ra10.outsider')::uuid;
  b uuid := current_setting('ra10.board')::uuid;
BEGIN
  IF public.get_board_id_by_card(c) IS DISTINCT FROM b THEN
    RAISE EXCEPTION 'Không đọc được thẻ trong bảng có quyền.';
  END IF;
  IF public.get_board_id_by_card(current_setting('ra10.foreign_card')::uuid) IS NOT NULL THEN
    RAISE EXCEPTION 'Helper làm lộ bảng của thẻ ngoài quyền.';
  END IF;
  INSERT INTO storage.objects(bucket_id,name,owner)
    VALUES('covers',b::text || '/' || c::text || '/ra10-test.png',u);
  BEGIN
    INSERT INTO storage.objects(bucket_id,name,owner)
      VALUES('covers',current_setting('ra10.foreign_board') || '/ra10-test.png',u);
    RAISE EXCEPTION 'Đã cho phép tải ảnh vào bảng ngoài quyền.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  INSERT INTO public.card_labels(card_id,label_id) VALUES(c,current_setting('ra10.label')::uuid);
  BEGIN
    INSERT INTO public.card_labels(card_id,label_id) VALUES(c,current_setting('ra10.wrong_label')::uuid);
    RAISE EXCEPTION 'Đã cho phép nhãn khác bảng.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  INSERT INTO public.card_assignees(card_id,user_id) VALUES(c,u);
  BEGIN
    INSERT INTO public.card_assignees(card_id,user_id) VALUES(c,outsider);
    RAISE EXCEPTION 'Đã cho phép phân công người ngoài bảng.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claims',json_build_object('sub',outsider,'role','authenticated')::text,true);
  IF public.get_board_id_by_card(c) IS NOT NULL THEN
    RAISE EXCEPTION 'Người chưa được mời đọc được helper của thẻ.';
  END IF;
  PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
  INSERT INTO public.board_members(board_id,user_id,role) VALUES(b,outsider,'MEMBER');
  INSERT INTO public.card_assignees(card_id,user_id) VALUES(c,outsider);
  -- Chuyển danh tính để kiểm tra người không có quyền trên thẻ khác.
  PERFORM set_config('request.jwt.claims',json_build_object('sub',outsider,'role','authenticated')::text,true);
  -- Sau khi đã mời, thành viên phải đọc được thẻ; không gây lỗi đệ quy RLS.
  IF public.get_board_id_by_card(c) IS DISTINCT FROM b THEN
    RAISE EXCEPTION 'Thành viên không đọc được thẻ.';
  END IF;
END;
$check$;
RESET ROLE;
SET LOCAL ROLE anon;
DO $anon$
BEGIN
  PERFORM set_config('request.jwt.claims','{}',true);
  IF public.get_board_id_by_card(current_setting('ra10.card')::uuid) IS NOT NULL THEN
    RAISE EXCEPTION 'Người chưa đăng nhập đọc được helper của thẻ.';
  END IF;
  BEGIN
    INSERT INTO storage.objects(bucket_id,name)
      VALUES('covers',current_setting('ra10.board') || '/ra10-anon-test.png');
    RAISE EXCEPTION 'Người chưa đăng nhập tải được ảnh bìa.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$anon$;
RESET ROLE;

-- Kiểm tra người nhận bằng RLS; trigger vẫn được thực thi nhưng toàn bộ queue sẽ rollback.
SET LOCAL ROLE authenticated;
DO $notifications$
DECLARE
  u uuid := current_setting('ra10.user')::uuid;
  other_user uuid := current_setting('ra10.outsider')::uuid;
  n integer;
BEGIN
  PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
  SELECT count(*) INTO n FROM public.notifications WHERE id=current_setting('ra10.own_notification')::uuid;
  IF n<>1 THEN RAISE EXCEPTION 'Người nhận không đọc được thông báo của mình.'; END IF;
  SELECT count(*) INTO n FROM public.notifications WHERE id=current_setting('ra10.other_notification')::uuid;
  IF n<>0 THEN RAISE EXCEPTION 'Đọc được thông báo người khác.'; END IF;
  UPDATE public.notifications SET is_read=true WHERE id=current_setting('ra10.own_notification')::uuid;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'Không đánh dấu được thông báo của mình.'; END IF;
  UPDATE public.notifications SET is_read=true WHERE id=current_setting('ra10.other_notification')::uuid;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>0 THEN RAISE EXCEPTION 'Sửa được thông báo người khác.'; END IF;
  DELETE FROM public.notifications WHERE id=current_setting('ra10.other_notification')::uuid;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>0 THEN RAISE EXCEPTION 'Xóa được thông báo người khác.'; END IF;
  DELETE FROM public.notifications WHERE id=current_setting('ra10.own_notification')::uuid;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'Không xóa được thông báo của mình.'; END IF;

  BEGIN
    INSERT INTO public.notifications(user_id,actor_id,board_id,type,title,message)
      VALUES(u,u,current_setting('ra10.board')::uuid,'GENERAL','Bản ghi phải bị chặn','Kiểm thử');
    RAISE EXCEPTION 'Client tự tạo được thông báo.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO public.activity_logs(board_id,user_id,action_type)
      VALUES(current_setting('ra10.board')::uuid,u,'RA10_TEST');
    RAISE EXCEPTION 'Client tự tạo được nhật ký.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claims',json_build_object('sub',other_user,'role','authenticated')::text,true);
  SELECT count(*) INTO n FROM public.notifications WHERE id=current_setting('ra10.other_notification')::uuid;
  IF n<>1 THEN RAISE EXCEPTION 'Người nhận thứ hai không đọc được thông báo.'; END IF;
  SELECT count(*) INTO n FROM public.notifications
    WHERE board_id=current_setting('ra10.board')::uuid
      AND user_id=other_user
      AND id<>current_setting('ra10.other_notification')::uuid;
  IF n<1 THEN RAISE EXCEPTION 'Trigger mời/phân công không tạo thông báo.'; END IF;
END;
$notifications$;
RESET ROLE;

-- Không lưu thành viên hoặc thông báo phát sinh từ fixture.
ROLLBACK;

