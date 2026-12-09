"use client";

import { useActionState } from "react";
import { createContest } from "@/app/actions/contest";
import ResultText from "@/components/ResultText";

export default function ContestCreateForm() {
  const [result, action, pending] = useActionState(createContest, null);
  return (
    <form action={action} className="mt-4 flex flex-col gap-3">
      <label className="flex flex-col text-sm">
        대회 이름
        <input name="title" required maxLength={100} data-testid="contest-title"
          className="rounded border border-gray-400 px-2 py-1" />
      </label>
      <label className="flex flex-col text-sm">
        시작 시각(한국 시각, 지금 이후)
        <input name="starts_at" type="datetime-local" required data-testid="contest-starts"
          className="rounded border border-gray-400 px-2 py-1" />
      </label>
      <label className="flex flex-col text-sm">
        종료 시각(한국 시각, 시작 뒤 6분 이상 24시간 이하)
        <input name="ends_at" type="datetime-local" required data-testid="contest-ends"
          className="rounded border border-gray-400 px-2 py-1" />
      </label>
      <button type="submit" disabled={pending} data-testid="contest-save"
        className="rounded bg-blue-700 px-4 py-2 text-white hover:bg-blue-600 disabled:opacity-50">
        {pending ? "저장 중…" : "대회 저장"}
      </button>
      <ResultText text={result} />
    </form>
  );
}
