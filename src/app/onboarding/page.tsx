import { redirect } from "next/navigation";
import RoleForm from "@/components/RoleForm";
import { getCurrentUser } from "@/lib/auth";

// 첫 로그인 뒤 역할 선택 화면 (PRD ROLE-2). 이미 역할이 있으면 첫 화면으로 보낸다.
export default async function OnboardingPage() {
  const { user, profile } = await getCurrentUser();
  if (!user) redirect("/login");
  if (profile) redirect("/");
  const meta = user.user_metadata ?? {};
  const defaultName = String(meta.full_name ?? meta.name ?? meta.user_name ?? "").slice(0, 30);
  return (
    <section>
      <h1 className="text-xl font-bold">역할 정하기</h1>
      <p className="mt-2 text-sm text-gray-700">처음 로그인했습니다. 표시 이름과 역할을 정하세요.</p>
      <RoleForm defaultName={defaultName} />
    </section>
  );
}
