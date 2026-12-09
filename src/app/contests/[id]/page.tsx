import Link from "next/link";
import { notFound } from "next/navigation";
import SetterArea, { type SetterQuestion } from "@/components/SetterArea";
import StartAttemptForm from "@/components/StartAttemptForm";
import { getCurrentUser } from "@/lib/auth";
import { formatKst, toDatetimeLocalKst } from "@/lib/time";

type ContestInfo = {
  id: string; title: string; starts_at: string; ends_at: string; reveal_at: string; server_now: string;
  setter_name: string; approved_count: number; is_owner: boolean; my_role: string | null;
  can_attempt: boolean; my_attempt_status: "none" | "in_progress" | "submitted"; source_text: string | null;
};

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function ContestPage({ params, searchParams }: PageProps<"/contests/[id]">) {
  const { id } = await params;
  const sp = await searchParams;
  if (!UUID_RE.test(id)) notFound();
  const { supabase, user } = await getCurrentUser();
  const { data } = await supabase.rpc("qz_get_contest", { p_contest: id });
  const c = (Array.isArray(data) ? data[0] : null) as ContestInfo | null;
  if (!c) notFound();

  const now = new Date(c.server_now).getTime();
  const started = now >= new Date(c.starts_at).getTime();
  const ended = now >= new Date(c.ends_at).getTime();
  const status = !started ? "시작 전" : !ended ? "진행 중" : "종료";

  let questions: SetterQuestion[] = [];
  if (c.is_owner) {
    const { data: qs } = await supabase.rpc("qz_setter_questions", { p_contest: id });
    questions = (qs ?? []) as SetterQuestion[];
  }

  return (
    <div className="flex flex-col gap-5">
      <section>
        <Link href="/" className="text-sm underline">← 대회 목록</Link>
        <h1 className="mt-1 text-2xl font-bold">{c.title}</h1>
        <p className="text-sm text-gray-700">출제자 {c.setter_name} · <span className="font-semibold">{status}</span></p>
        <dl className="mt-2 grid grid-cols-[8rem_1fr] gap-y-1 text-sm">
          <dt className="text-gray-600">시작 시각</dt><dd>{formatKst(c.starts_at)}</dd>
          <dt className="text-gray-600">종료 시각</dt><dd>{formatKst(c.ends_at)}</dd>
          <dt className="text-gray-600">정답 공개</dt><dd>{formatKst(c.reveal_at)} (종료 + 5분)</dd>
          <dt className="text-gray-600">승인한 문항</dt><dd>{c.approved_count}개</dd>
        </dl>
        <div className="mt-3 flex flex-wrap gap-3 text-sm">
          <Link href={`/contests/${id}/leaderboard`} data-testid="leaderboard-link" className="underline">순위표</Link>
          {c.is_owner && <Link href={`/contests/${id}/attempts`} className="underline">응시 목록</Link>}
        </div>
      </section>

      {sp.blocked === "delete" && (
        <p data-testid="result" className="rounded bg-red-50 px-3 py-2 text-sm text-red-800">막힘: 대회를 지울 수 없습니다</p>
      )}

      {c.is_owner && (
        <SetterArea
          contestId={id}
          title={c.title}
          startsLocal={toDatetimeLocalKst(c.starts_at)}
          endsLocal={toDatetimeLocalKst(c.ends_at)}
          sourceText={c.source_text ?? ""}
          questions={questions}
          started={started}
        />
      )}

      {!c.is_owner && user && c.can_attempt && (
        <section className="rounded border border-gray-300 p-4">
          <h2 className="font-semibold">응시</h2>
          {c.my_attempt_status === "none" && <StartAttemptForm contestId={id} />}
          {c.my_attempt_status === "in_progress" && (
            <div>
              <p className="text-sm">응시 중입니다. 같은 응시를 이어서 풉니다.</p>
              <Link href={`/contests/${id}/attempt`} className="mt-2 inline-block rounded bg-blue-700 px-4 py-2 text-white">이어 풀기</Link>
            </div>
          )}
          {c.my_attempt_status === "submitted" && (
            <div>
              <p className="text-sm">이미 답안을 제출했습니다. 다시 응시할 수 없습니다.</p>
              <Link href={`/contests/${id}/my-answers`} data-testid="my-answers-link" className="mt-2 inline-block underline">내 답안과 점수 보기</Link>
            </div>
          )}
        </section>
      )}

      {c.is_owner && (
        <p className="text-sm text-gray-600">자기가 만든 대회에는 응시할 수 없습니다.</p>
      )}
      {!user && (
        <p className="text-sm text-gray-600">응시하려면 <Link href="/login" className="underline">로그인</Link>하세요. 순위표는 로그인 없이 볼 수 있습니다.</p>
      )}
    </div>
  );
}
