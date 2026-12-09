"use client";

import Link from "next/link";
import { useActionState, useEffect, useRef, useState } from "react";
import { recordLeave, saveResponse, submitAnswers } from "@/app/actions/attempt";
import ResultText from "@/components/ResultText";

export type AttemptQuestion = {
  question_id: string;
  position: number;
  body: string;
  choices: { no: number; text: string }[]; // no: 섞기 전 번호
  my_choice: number | null;
};

type Props = {
  contestId: string;
  attemptId: string;
  remainingSeconds: number; // 서버가 계산한 남은 시간
  leaveCount: number;
  questions: AttemptQuestion[];
};

export default function AttemptClient({ contestId, attemptId, remainingSeconds, leaveCount, questions }: Props) {
  const [answers, setAnswers] = useState<Record<string, number>>(() =>
    Object.fromEntries(questions.filter((q) => q.my_choice).map((q) => [q.question_id, q.my_choice as number])),
  );
  const [remaining, setRemaining] = useState(remainingSeconds);
  const [leaves, setLeaves] = useState(leaveCount);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [result, action, pending] = useActionState(submitAnswers, null);
  const submitted = !!result && (result.startsWith("제출") || result.startsWith("지각"));
  const lastLeave = useRef(0);

  // 남은 시간 표시만 줄인다. 지각 판정은 서버 시각으로 한다(ATT-11, TEST-PLAN H-23).
  useEffect(() => {
    const t = setInterval(() => setRemaining((s) => Math.max(0, s - 1)), 1000);
    return () => clearInterval(t);
  }, []);

  // 화면 이탈 기록 (ATT-14). 다른 탭·창으로 옮겨 가면 1번. 탭 숨김과 창 포커스 잃음이 함께 일어나면 1초 안의 중복은 1번으로 센다.
  useEffect(() => {
    if (submitted) return;
    const onLeave = () => {
      const now = Date.now();
      if (now - lastLeave.current < 1000) return;
      lastLeave.current = now;
      recordLeave(attemptId).then((n) => { if (typeof n === "number") setLeaves(n); });
    };
    const onVisibility = () => { if (document.visibilityState === "hidden") onLeave(); };
    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("blur", onLeave);
    return () => {
      document.removeEventListener("visibilitychange", onVisibility);
      window.removeEventListener("blur", onLeave);
    };
  }, [attemptId, submitted]);

  function choose(questionId: string, no: number) {
    if (submitted) return;
    setAnswers((a) => ({ ...a, [questionId]: no }));
    saveResponse(attemptId, questionId, no).then(setSaveError);
  }

  const mm = Math.floor(remaining / 60);
  const ss = String(remaining % 60).padStart(2, "0");
  const responses = JSON.stringify(Object.entries(answers).map(([question_id, choice]) => ({ question_id, choice })));

  return (
    <div className="flex flex-col gap-4">
      <div className="sticky top-0 z-10 flex flex-wrap items-center justify-between gap-2 rounded border border-gray-300 bg-white p-3 text-sm">
        <span className={remaining === 0 ? "font-bold text-red-700" : "font-semibold"}>
          {remaining === 0 ? "제한 시간 5분이 지났습니다. 지금 제출하면 지각으로 0점 처리됩니다." : `남은 시간 ${mm}:${ss}`}
        </span>
        <span className="text-orange-800">응시 화면을 {leaves}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.</span>
      </div>

      <ol className="flex flex-col gap-4">
        {questions.map((q, i) => (
          <li key={q.question_id} data-testid="attempt-question" className="rounded border border-gray-300 p-3">
            <p className="font-medium">{i + 1}. {q.body}</p>
            <div className="mt-2 flex flex-col gap-1">
              {q.choices.map((c, k) => {
                const on = answers[q.question_id] === c.no;
                return (
                  <button key={c.no} type="button" data-testid="answer-choice" aria-pressed={on}
                    onClick={() => choose(q.question_id, c.no)} disabled={submitted}
                    className={`rounded border px-3 py-2 text-left ${on ? "border-blue-700 bg-blue-50 font-semibold" : "border-gray-300 hover:bg-gray-50"}`}>
                    {k + 1}) {c.text}
                  </button>
                );
              })}
            </div>
          </li>
        ))}
      </ol>
      {saveError && <p className="text-sm text-red-700">{saveError}</p>}

      <form action={action} className="flex flex-col gap-2">
        <input type="hidden" name="attempt_id" value={attemptId} />
        <input type="hidden" name="contest_id" value={contestId} />
        <input type="hidden" name="responses" value={responses} />
        <p className="text-sm text-gray-600">고른 문항 {Object.keys(answers).length} / {questions.length}. 제출한 답안은 고칠 수 없습니다.</p>
        <button type="submit" disabled={pending || submitted} data-testid="submit-answers"
          className="self-start rounded bg-blue-700 px-5 py-2 text-white hover:bg-blue-600 disabled:opacity-50">
          {pending ? "제출 중…" : "답안 제출"}
        </button>
        <ResultText text={result} />
        {submitted && (
          <Link href={`/contests/${contestId}/my-answers`} data-testid="my-answers-link" className="underline">내 답안과 점수 보기</Link>
        )}
      </form>
    </div>
  );
}
