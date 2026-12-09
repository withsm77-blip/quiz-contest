import Link from "next/link";
import { redirect } from "next/navigation";
import { getCurrentUser } from "@/lib/auth";
import { formatKst } from "@/lib/time";

type Row = { position: number; body: string; my_choice: number | null; my_choice_text: string | null;
  correct_choice?: number; correct_choice_text?: string };
type MyAnswers = { attempt_id: string; submitted_at: string | null; score: number | null; is_late: boolean;
  elapsed_seconds: number | null; reveal_at: string; revealed: boolean; rows: Row[] };

// 내 답안 (SC-4~7). 정답은 DB 함수가 공개 시각 뒤에만 돌려준다.
// 공개 전에는 my-answer-row 안에 정답·맞고 틀림에 관한 글을 두지 않는다(공고 2.6.7항).
export default async function MyAnswersPage({ params }: PageProps<"/contests/[id]/my-answers">) {
  const { id } = await params;
  const { supabase, user } = await getCurrentUser();
  if (!user) redirect("/login");
  const { data } = await supabase.rpc("qz_my_answers", { p_contest: id });
  const m = (Array.isArray(data) ? data[0] : null) as MyAnswers | null;

  return (
    <section className="flex flex-col gap-3">
      <Link href={`/contests/${id}`} className="text-sm underline">← 대회 화면</Link>
      <h1 className="text-xl font-bold">내 답안</h1>
      {!m && <p>이 대회에 응시한 기록이 없습니다.</p>}
      {m && !m.submitted_at && (
        <p>아직 제출하지 않았습니다. <Link href={`/contests/${id}/attempt`} className="underline">응시 화면으로</Link></p>
      )}
      {m && m.submitted_at && (
        <>
          <p className="text-sm text-gray-700">
            {m.is_late ? "제한 시간이 지나 제출해 지각(0점)으로 처리되었습니다." : `풀이 시간 ${m.elapsed_seconds}초`}
          </p>
          <p className="text-sm text-gray-700">
            {m.revealed ? "정답이 공개되었습니다." : `문항별 정답은 ${formatKst(m.reveal_at)}에 공개됩니다.`}
          </p>
          <div data-testid="my-answers" className="rounded border border-gray-300 p-3">
            <p className="text-lg">점수 <span data-testid="my-score" className="font-bold">{m.score}</span>점</p>
            <ol className="mt-2 flex flex-col gap-2">
              {m.rows.map((r) => (
                <li key={r.position} data-testid="my-answer-row" className="rounded border border-gray-200 p-2 text-sm">
                  <p className="font-medium">{r.position}. {r.body}</p>
                  <p>내가 고른 답: <span data-testid="my-choice">{r.my_choice_text ?? "(고르지 않음)"}</span></p>
                  {m.revealed && r.correct_choice_text !== undefined && (
                    <p>정답: <span data-testid="correct-choice">{r.correct_choice_text}</span></p>
                  )}
                </li>
              ))}
            </ol>
          </div>
        </>
      )}
    </section>
  );
}
