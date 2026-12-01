import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";

// 서버(페이지, 서버 액션, 라우트)에서 쓰는 Supabase 클라이언트.
// 요청마다 새로 만들고, 로그인 쿠키로 사용자를 알아본다.
// publishable 키만 쓴다. secret 키는 이 앱 어디에서도 쓰지 않는다(DESIGN 1.2절).
export function supabaseEnv() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) {
    throw new Error("NEXT_PUBLIC_SUPABASE_URL, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY 환경 변수가 필요합니다");
  }
  return { url, key };
}

export async function createClient() {
  const { url, key } = supabaseEnv();
  const cookieStore = await cookies();
  return createServerClient(url, key, {
    cookies: {
      getAll() {
        return cookieStore.getAll();
      },
      setAll(cookiesToSet) {
        try {
          cookiesToSet.forEach(({ name, value, options }) => cookieStore.set(name, value, options));
        } catch {
          // 서버 컴포넌트에서는 쿠키를 쓸 수 없다. 세션 갱신은 src/proxy.ts가 맡는다.
        }
      },
    },
  });
}
