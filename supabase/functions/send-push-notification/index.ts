import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
// Khóa Firebase chỉ được đọc từ bí mật của môi trường máy chủ.
function readServiceAccount() {
  const value = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
  if (!value) throw new Error("Chưa cấu hình thông tin xác thực Firebase.");
  return JSON.parse(value);
}

function pemToBinary(pem: string): Uint8Array {
  const b64 = pem
    .replace(/-----BEGIN (?:RSA )?PRIVATE KEY-----/, "")
    .replace(/-----END (?:RSA )?PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const raw = atob(b64);
  const binary = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) {
    binary[i] = raw.charCodeAt(i);
  }
  return binary;
}

async function getAccessToken(): Promise<string> {
  const serviceAccount = readServiceAccount();
  const binaryDer = pemToBinary(serviceAccount.private_key);
  const key = await crypto.subtle.importKey(
    "pkcs8",
    binaryDer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const payload = {
    iss: serviceAccount.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };

  const encodeBase64Url = (obj: unknown) => {
    const jsonStr = JSON.stringify(obj);
    return btoa(unescape(encodeURIComponent(jsonStr)))
      .replace(/=/g, "")
      .replace(/\+/g, "-")
      .replace(/\//g, "_");
  };

  const unsignedToken = `${encodeBase64Url(header)}.${encodeBase64Url(payload)}`;
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedToken)
  );

  let sigB64 = "";
  const bytes = new Uint8Array(signature);
  for (let i = 0; i < bytes.byteLength; i++) {
    sigB64 += String.fromCharCode(bytes[i]);
  }
  const encodedSig = btoa(sigB64)
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");

  const jwt = `${unsignedToken}.${encodedSig}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });

  const tokenData = await tokenRes.json();
  if (!tokenRes.ok) {
    throw new Error("Không thể xác thực dịch vụ gửi thông báo.");
  }
  return tokenData.access_token;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Phương thức không được hỗ trợ" }), {
      status: 405,
      headers: { "Content-Type": "application/json" },
    });
  }

  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  if (!secret) {
    return new Response("Chưa cấu hình xác thực nguồn gửi.", { status: 503 });
  }
  if (req.headers.get("x-kanban-webhook-secret") !== secret) {
    return new Response("Không có quyền gửi thông báo.", { status: 401 });
  }

  try {
    const body = await req.json();
    const notification = body.record || body;

    const userId = notification.user_id;
    const title = notification.title || "KBoard";
    const rawMessage = notification.message || "Bạn có thông báo mới";
    const cardId = notification.card_id || "";
    const boardId = notification.board_id || "";
    const type = notification.type || "GENERAL";
    const actorName = notification.actor_name || "";
    const actorAvatarUrl = notification.actor_avatar_url || "";
    const notificationId = notification.id || "";

    if (!userId) {
      return new Response(JSON.stringify({ error: "Thiếu mã người nhận" }), {
        status: 400,
        headers: { "Content-Type": "application/json" },
      });
    }

    const displayBody = rawMessage;

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const { data: devices, error: dbError } = await supabase
      .from("user_device_tokens")
      .select("token")
      .eq("user_id", userId);

    if (dbError) {
      return new Response(JSON.stringify({ error: "Không thể tải thiết bị nhận thông báo." }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }

    if (!devices || devices.length === 0) {
      return new Response(
        JSON.stringify({ message: "Không tìm thấy thiết bị nào của người dùng", sent: 0 }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    const accessToken = await getAccessToken();
    const serviceAccount = readServiceAccount();
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`;

    let sentCount = 0;
    const invalidTokens: string[] = [];

    for (const d of devices) {
      // Sử dụng Data-only message để ngăn chặn Android System tự động render thêm thông báo mặc định (chống trùng lặp 2 thông báo)
      const fcmPayload = {
        message: {
          token: d.token,
          data: {
            title: String(title),
            body: String(displayBody),
            message: String(rawMessage),
            user_id: String(userId),
            comment_id: String(notification.comment_id || ""),
            card_id: String(cardId),
            board_id: String(boardId),
            type: String(type),
            actor_name: String(actorName),
            actor_avatar_url: String(actorAvatarUrl),
            id: String(notificationId),
            notification_id: String(notificationId),
            click_action: "FLUTTER_NOTIFICATION_CLICK",
          },
          android: {
            priority: "high",
          },
        },
      };

      const fcmRes = await fetch(fcmUrl, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(fcmPayload),
      });

      if (fcmRes.ok) {
        sentCount++;
      } else {
        const errorJson = await fcmRes.json().catch(() => ({}));
        const status = errorJson?.error?.status;
        if (status === "UNREGISTERED" || errorJson?.error?.details?.some(
          (detail: { errorCode?: string }) => detail.errorCode === "UNREGISTERED"
        )) {
          invalidTokens.push(d.token);
        }
      }
    }

    if (invalidTokens.length > 0) {
      await supabase
        .from("user_device_tokens")
        .delete()
        .in("token", invalidTokens);
    }

    return new Response(
      JSON.stringify({
        success: true,
        total: devices.length,
        sent: sentCount,
        cleaned: invalidTokens.length,
      }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  } catch {
    console.error("Không thể gửi thông báo đẩy.");
    return new Response(JSON.stringify({ error: "Không thể gửi thông báo đẩy." }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
