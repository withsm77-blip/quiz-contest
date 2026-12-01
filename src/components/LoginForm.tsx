"use client";

import { useActionState } from "react";
import { loginWithGithub, loginWithPassword } from "@/app/actions/auth";

export default function LoginForm({ githubError = false }: { githubError?: boolean }) {
  const [result, action, pending] = useActionState(loginWithPassword, null);
  return (
    <section className="rounded border border-gray-300 p-4">
      <h2 className="text-lg font-semibold">로그인</h2>

      <form action={loginWithGithub} className="mt-3">
        <button type="submit" data-testid="login-github"
          className="w-full rounded bg-gray-900 px-4 py-2 text-white hover:bg-gray-700">
          깃허브로 로그인
        </button>
      </form>

      <p className="mt-4 text-sm text-gray-600">채점용 계정은 이메일과 비밀번호로 로그인합니다.</p>
      <form action={action} className="mt-2 flex flex-col gap-2">
        <label className="flex flex-col text-sm">
          이메일
          <input name="email" type="email" required autoComplete="username" data-testid="login-email"
            className="rounded border border-gray-400 px-2 py-1" />
        </label>
        <label className="flex flex-col text-sm">
          비밀번호
          <input name="password" type="password" required autoComplete="current-password" data-testid="login-password"
            className="rounded border border-gray-400 px-2 py-1" />
        </label>
        <button type="submit" disabled={pending} data-testid="login-submit"
          className="rounded bg-blue-700 px-4 py-2 text-white hover:bg-blue-600 disabled:opacity-50">
          {pending ? "로그인 중…" : "이메일로 로그인"}
        </button>
      </form>
      {(result || githubError) && (
        <p data-testid="result" role="alert" className="mt-2 text-sm text-red-700">
          {result ?? "막힘: 깃허브 로그인에 실패했습니다. 다시 시도하세요"}
        </p>
      )}
    </section>
  );
}
