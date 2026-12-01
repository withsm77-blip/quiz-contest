import { createClient } from "@/lib/supabase/server";

export type Role = "setter" | "player";
export type Profile = { user_id: string; display_name: string; role: Role };

// 지금 로그인한 사용자와 그 프로필. 로그인하지 않았으면 user가 null, 역할을 정하지 않았으면 profile이 null.
export async function getCurrentUser() {
  const supabase = await createClient();
  const { data: userData } = await supabase.auth.getUser();
  const user = userData.user ?? null;
  if (!user) return { supabase, user: null, profile: null as Profile | null };
  const { data } = await supabase.rpc("qz_my_profile");
  const profile = (Array.isArray(data) && data.length > 0 ? data[0] : null) as Profile | null;
  return { supabase, user, profile };
}
