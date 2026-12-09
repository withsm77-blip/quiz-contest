import Link from "next/link";
import { redirect } from "next/navigation";
import AttemptClient, { type AttemptQuestion } from "@/components/AttemptClient";
import { getCurrentUser } from "@/lib/auth";

type MyAttempt = {
  attempt_id: string; started_at: string; submitted_at: string | null; remaining_seconds: number;
  leave_count: number; is_late: boolean; score: number | null; questions: AttemptQuestion[];
};

// 응시 화면. 새로 고침하거나 다시 들어와도 같은 응시를 이어 푼다(ATT-4). 정답은 받지 않는다(ATT-6).
export default async function AttemptPage({ params }: PageProps<"/contests/[id]/attempt">) {
  const { id } = await params;
  const { supabase, user } = await getCurrentUser();
  if (!user) redirect("/login");
  const { data } = await supabase.rpc("qz_my_attempt", { p_contest: id });
  const a = (Array.isArray(data) ? data[0] : null) as MyAttempt | null;
  if (!a) redirect(`/contests/${id}`);

  if (a.submitted_at) {
    return (
      <section className="flex flex-col gap-2">
        <h1 className="text-xl font-bold">응시 완료</h1>
        <p>이미 답안을 제출했습니다. 제출한 답안은 고칠 수 없습니다.</p>
        <Link href={`/contests/${id}/my-answers`} data-testid="my-answers-link" className="underline">내 답안과 점수 보기</Link>
        <Link href={`/contests/${id}`} className="underline">대회 화면으로</Link>
      </section>
    );
  }
  return (
    <section>
      <h1 className="mb-3 text-xl font-bold">응시 중</h1>
      <AttemptClient contestId={id} attemptId={a.attempt_id} remainingSeconds={a.remaining_seconds}
        leaveCount={a.leave_count} questions={a.questions} />
    </section>
  );
}
