"use server";

import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { blockedMessage } from "@/lib/result";

// 이 요청이 들어온 사이트의 주소(로컬이면 http://localhost:3000, 배포면 https://….vercel.app)
async function siteOrigin() {
  const h = await headers();
  const host = h.get("x-forwarded-host") ?? h.get("host") ?? "localhost:3000";
  const proto = h.get("x-forwarded-proto") ?? (host.startsWith("localhost") ? "http" : "https");
  return `${proto}://${host}`;
}

// 채점용 이메일·비밀번호 로그인 (PRD AUTH-2)
export async function loginWithPassword(_prev: string | null, formData: FormData): Promise<string | null> {
  const email = String(formData.get("email") ?? "").trim();
  const password = String(formData.get("password") ?? "");
  if (!email || !password) return "막힘: 이메일과 비밀번호를 모두 넣으세요";
  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) return "막힘: 이메일 또는 비밀번호가 올바르지 않습니다";
  redirect("/");
}

// 깃허브 로그인 (PRD AUTH-1): 깃허브 인증 화면으로 보낸 뒤 /auth/callback으로 돌아온다
export async function loginWithGithub() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: "github",
    options: { redirectTo: `${await siteOrigin()}/auth/callback` },
  });
  if (error || !data.url) redirect("/login?error=github");
  redirect(data.url);
}

// 로그아웃 (PRD AUTH-3)
export async function logout() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/");
}

// 첫 로그인 뒤 역할 선택: 한 번만 (PRD ROLE-2, ROLE-3)
export async function chooseRole(_prev: string | null, formData: FormData): Promise<string | null> {
  const role = String(formData.get("role") ?? "");
  const displayName = String(formData.get("display_name") ?? "");
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_choose_role", { p_role: role, p_display_name: displayName });
  if (error) return blockedMessage(error);
  redirect("/");
}
