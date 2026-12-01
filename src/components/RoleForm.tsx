"use client";

import { useActionState } from "react";
import { chooseRole } from "@/app/actions/auth";

export default function RoleForm({ defaultName }: { defaultName: string }) {
  const [result, action, pending] = useActionState(chooseRole, null);
  return (
    <form action={action} className="mt-4 flex flex-col gap-3">
      <label className="flex flex-col text-sm">
        표시 이름(순위표에 보이는 이름, 1~30자)
        <input name="display_name" required maxLength={30} defaultValue={defaultName}
          className="rounded border border-gray-400 px-2 py-1" />
      </label>
      <fieldset className="flex flex-col gap-1 text-sm">
        <legend className="font-medium">역할</legend>
        <label><input type="radio" name="role" value="player" required /> 응시자: 대회에 응시하고 순위를 겨룹니다</label>
        <label><input type="radio" name="role" value="setter" /> 출제자: 대회를 열고 문항을 냅니다</label>
      </fieldset>
      <p className="text-sm text-red-700">역할은 한 번 정하면 바꿀 수 없습니다.</p>
      <button type="submit" disabled={pending}
        className="rounded bg-blue-700 px-4 py-2 text-white hover:bg-blue-600 disabled:opacity-50">
        {pending ? "저장 중…" : "역할 정하기"}
      </button>
      {result && <p data-testid="result" role="alert" className="text-sm text-red-700">{result}</p>}
    </form>
  );
}
