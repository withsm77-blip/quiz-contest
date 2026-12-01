import Link from "next/link";
import { logout } from "@/app/actions/auth";
import { getCurrentUser } from "@/lib/auth";

const ROLE_LABEL = { setter: "출제자", player: "응시자" } as const;

export default async function Header() {
  const { user, profile } = await getCurrentUser();
  return (
    <header className="border-b border-gray-300">
      <div className="mx-auto flex max-w-3xl items-center justify-between gap-4 p-4">
        <Link href="/" className="text-lg font-bold">공정한 퀴즈 대회</Link>
        {user ? (
          <div className="flex items-center gap-3 text-sm">
            <span>
              {profile ? `${profile.display_name} (${ROLE_LABEL[profile.role]})` : "역할 미정"}
            </span>
            <form action={logout}>
              <button type="submit" data-testid="logout" className="rounded border border-gray-400 px-3 py-1 hover:bg-gray-100">
                로그아웃
              </button>
            </form>
          </div>
        ) : (
          <Link href="/login" className="text-sm underline">로그인</Link>
        )}
      </div>
    </header>
  );
}
