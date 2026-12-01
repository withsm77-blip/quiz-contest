import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

// 깃허브 인증 뒤 돌아오는 곳. 받은 코드를 로그인 세션으로 바꾼 뒤 첫 화면으로 보낸다.
// 돌아갈 주소를 요청에서 받지 않는다(열린 리디렉트 방지, TEST-PLAN H-22).
// 역할을 아직 정하지 않았으면 첫 화면이 /onboarding으로 보낸다.
export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get("code");
  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(`${origin}/`);
  }
  return NextResponse.redirect(`${origin}/login?error=github`);
}
