import Link from "next/link";
import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

type LbRow = { rank: number; display_name: string; score: number; elapsed_seconds: number };

// 순위표 (LB-1~6). 외부인도 본다. 이메일은 받지도 보이지도 않는다.
// rank, score, elapsed 칸에는 숫자만 쓴다(공고 2.6.8항).
export default async function LeaderboardPage({ params }: PageProps<"/contests/[id]/leaderboard">) {
  const { id } = await params;
  const supabase = await createClient();
  const { data: cs } = await supabase.rpc("qz_get_contest", { p_contest: id });
  const c = Array.isArray(cs) ? cs[0] : null;
  if (!c) notFound();
  const { data } = await supabase.rpc("qz_leaderboard", { p_contest: id });
  const rows = (data ?? []) as LbRow[];

  return (
    <section className="flex flex-col gap-3">
      <Link href={`/contests/${id}`} className="text-sm underline">← 대회 화면</Link>
      <h1 className="text-xl font-bold">순위표: {c.title}</h1>
      <p className="text-sm text-gray-600">제한 시간 안에 제출한 응시만 보입니다. 점수가 높을수록, 같으면 풀이 시간이 짧을수록 앞섭니다.</p>
      {rows.length === 0 ? (
        <p className="text-gray-600">아직 순위에 오른 응시가 없습니다.</p>
      ) : (
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-gray-400 text-left">
              <th className="p-2">순위</th><th className="p-2">이름</th><th className="p-2">점수(문항 수)</th><th className="p-2">풀이 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i} data-testid="leaderboard-row" className="border-b border-gray-200">
                <td className="p-2" data-testid="rank">{r.rank}</td>
                <td className="p-2" data-testid="name">{r.display_name}</td>
                <td className="p-2" data-testid="score">{r.score}</td>
                <td className="p-2" data-testid="elapsed">{r.elapsed_seconds}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
