import Link from "next/link";
import { redirect } from "next/navigation";
import { getCurrentUser } from "@/lib/auth";
import { blockedMessage } from "@/lib/result";
import { formatKst } from "@/lib/time";

type Row = { display_name: string; started_at: string; submitted_at: string | null; score: number | null;
  is_late: boolean; leave_count: number; elapsed_seconds: number | null };

// 출제자의 응시 목록 (ATT-15). 그 대회의 출제자만 본다(DB 함수가 검사).
export default async function AttemptsPage({ params }: PageProps<"/contests/[id]/attempts">) {
  const { id } = await params;
  const { supabase, user } = await getCurrentUser();
  if (!user) redirect("/login");
  const { data, error } = await supabase.rpc("qz_attempt_list", { p_contest: id });
  const rows = (data ?? []) as Row[];
  return (
    <section className="flex flex-col gap-3">
      <Link href={`/contests/${id}`} className="text-sm underline">← 대회 화면</Link>
      <h1 className="text-xl font-bold">응시 목록</h1>
      {error ? (
        <p data-testid="result" className="rounded bg-red-50 px-3 py-2 text-sm text-red-800">{blockedMessage(error)}</p>
      ) : rows.length === 0 ? (
        <p className="text-gray-600">아직 응시가 없습니다.</p>
      ) : (
        <>
          <p className="text-sm text-gray-600">화면을 벗어난 횟수가 많은 응시자에게는 앱 밖에서 상황을 확인할 수 있습니다. 이 횟수는 점수에 영향을 주지 않습니다.</p>
          <table className="w-full border-collapse text-sm">
            <thead>
              <tr className="border-b border-gray-400 text-left">
                <th className="p-2">응시자</th><th className="p-2">시작</th><th className="p-2">상태</th>
                <th className="p-2">점수</th><th className="p-2">화면 이탈(번)</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r, i) => (
                <tr key={i} className="border-b border-gray-200">
                  <td className="p-2">{r.display_name}</td>
                  <td className="p-2">{formatKst(r.started_at)}</td>
                  <td className="p-2">{!r.submitted_at ? "미제출" : r.is_late ? "지각 제출" : `제출(${r.elapsed_seconds}초)`}</td>
                  <td className="p-2">{r.score ?? "-"}</td>
                  <td className="p-2" data-testid="leave-count">{r.leave_count}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      )}
    </section>
  );
}
