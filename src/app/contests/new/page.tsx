import Link from "next/link";
import { redirect } from "next/navigation";
import ContestCreateForm from "@/components/ContestCreateForm";
import { getCurrentUser } from "@/lib/auth";

// 대회 개최 화면: 출제자만 (PRD CON-1). 응시자에게는 양식을 보이지 않는다(공고 2.4절).
export default async function NewContestPage() {
  const { user, profile } = await getCurrentUser();
  if (!user) redirect("/login");
  if (!profile) redirect("/onboarding");
  if (profile.role !== "setter") {
    return (
      <section>
        <h1 className="text-xl font-bold">대회 개최</h1>
        <p data-testid="result" className="mt-2 rounded bg-red-50 px-3 py-2 text-sm text-red-800">막힘: 출제자만 대회를 개최할 수 있습니다</p>
        <Link href="/" className="mt-3 inline-block underline">첫 화면으로</Link>
      </section>
    );
  }
  return (
    <section>
      <h1 className="text-xl font-bold">대회 개최</h1>
      <p className="mt-1 text-sm text-gray-600">저장하면 대회 화면으로 가서 자료와 문항을 넣습니다.</p>
      <ContestCreateForm />
      <Link href="/" className="mt-4 inline-block text-sm underline">첫 화면으로 돌아가기</Link>
    </section>
  );
}
