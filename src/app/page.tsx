import Link from "next/link";
import { redirect } from "next/navigation";
import LoginForm from "@/components/LoginForm";
import { getCurrentUser } from "@/lib/auth";
import { formatKst } from "@/lib/time";

type ContestRow = { id: string; title: string; starts_at: string; ends_at: string; setter_name: string; status: string };
const STATUS_LABEL: Record<string, string> = { upcoming: "시작 전", running: "진행 중", ended: "종료" };

export default async function Home() {
  const { supabase, user, profile } = await getCurrentUser();
  if (user && !profile) redirect("/onboarding");

  const { data, error } = await supabase.rpc("qz_list_contests");
  const contests = (data ?? []) as ContestRow[];

  return (
    <div className="flex flex-col gap-6">
      {!user && <LoginForm />}

      <section>
        <div className="flex items-center justify-between">
          <h1 className="text-xl font-bold">대회 목록</h1>
          {profile?.role === "setter" && (
            <Link href="/contests/new" data-testid="contest-new"
              className="rounded bg-blue-700 px-3 py-1 text-sm text-white hover:bg-blue-600">
              대회 개최
            </Link>
          )}
        </div>
        {error && <p className="mt-2 text-sm text-red-700">대회 목록을 불러오지 못했습니다.</p>}
        {contests.length === 0 ? (
          <p className="mt-2 text-gray-600">아직 열린 대회가 없습니다.</p>
        ) : (
          <ul className="mt-2 divide-y divide-gray-200 rounded border border-gray-300">
            {contests.map((c) => (
              <li key={c.id} className="p-3">
                <Link href={`/contests/${c.id}`} data-testid="contest-link" className="font-medium text-blue-800 underline">
                  {c.title}
                </Link>
                <span className="ml-2 rounded bg-gray-100 px-2 text-xs">{STATUS_LABEL[c.status] ?? c.status}</span>
                <div className="text-sm text-gray-600">
                  {formatKst(c.starts_at)} ~ {formatKst(c.ends_at)} · 출제자 {c.setter_name}
                </div>
              </li>
            ))}
          </ul>
        )}
        <p className="mt-2 text-sm text-gray-600">대회를 누르면 대회 화면과 순위표를 볼 수 있습니다.</p>
      </section>
    </div>
  );
}
