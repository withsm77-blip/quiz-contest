"use client";

import { useActionState } from "react";
import { startAttempt } from "@/app/actions/contest";
import ResultText from "@/components/ResultText";

export default function StartAttemptForm({ contestId }: { contestId: string }) {
  const [result, action, pending] = useActionState(startAttempt, null);
  return (
    <form action={action}>
      <input type="hidden" name="contest_id" value={contestId} />
      <button type="submit" disabled={pending} data-testid="start-attempt"
        className="rounded bg-blue-700 px-4 py-2 text-white hover:bg-blue-600 disabled:opacity-50">
        {pending ? "시작하는 중…" : "응시 시작(제한 시간 5분)"}
      </button>
      <p className="mt-1 text-sm text-gray-600">응시는 한 번만 할 수 있고, 시작하면 다시 시작할 수 없습니다.</p>
      <ResultText text={result} />
    </form>
  );
}
