"use client";

import { useActionState } from "react";
import { setterFormAction } from "@/app/actions/contest";
import ResultText from "@/components/ResultText";

export type SetterQuestion = {
  id: string; body: string; choices: string[]; correct_choice: number; approved: boolean;
  criterion: string; evidence: string; evidence_source: string; origin: "manual" | "ai"; problem: string | null;
};

type Props = {
  contestId: string;
  title: string;
  startsLocal: string;
  endsLocal: string;
  sourceText: string;
  questions: SetterQuestion[];
  started: boolean;
};

const input = "rounded border border-gray-400 px-2 py-1";

// 출제자(대회 주인) 화면. 모든 단추가 같은 액션을 쓰고 result 칸은 하나다.
export default function SetterArea({ contestId, title, startsLocal, endsLocal, sourceText, questions, started }: Props) {
  const [result, action, pending] = useActionState(setterFormAction, null);
  const drafts = questions.filter((q) => !q.approved);
  const approved = questions.filter((q) => q.approved);

  return (
    <div className="flex flex-col gap-6">
      <ResultText text={result} />

      {started ? (
        <p className="rounded bg-yellow-50 p-3 text-sm text-yellow-900">
          대회가 시작되어 대회 정보, 자료, 문항, 정답을 더 이상 바꿀 수 없습니다(공고 2.2절 3번).
        </p>
      ) : (
        <>
          <details className="rounded border border-gray-300 p-3">
            <summary className="cursor-pointer font-semibold">대회 정보 고치기(시작 전에만)</summary>
            <form action={action} className="mt-3 flex flex-col gap-2 text-sm">
              <input type="hidden" name="contest_id" value={contestId} />
              <label className="flex flex-col">대회 이름<input name="title" defaultValue={title} required className={input} /></label>
              <label className="flex flex-col">시작 시각(한국 시각)<input name="starts_at" type="datetime-local" defaultValue={startsLocal} required className={input} /></label>
              <label className="flex flex-col">종료 시각(한국 시각)<input name="ends_at" type="datetime-local" defaultValue={endsLocal} required className={input} /></label>
              <button name="intent" value="update-contest" disabled={pending}
                className="self-start rounded border border-gray-500 px-3 py-1 hover:bg-gray-100">대회 정보 저장</button>
            </form>
          </details>

          <form action={action} className="flex flex-col gap-4 rounded border border-gray-300 p-4">
            <input type="hidden" name="contest_id" value={contestId} />
            <section className="flex flex-col gap-2">
              <h2 className="font-semibold">1. 대회의 자료</h2>
              <p className="text-sm text-gray-600">문항의 근거 문장은 이 자료에 그대로 들어 있어야 승인할 수 있습니다.</p>
              <textarea name="source_text" defaultValue={sourceText} rows={6} data-testid="source-text"
                placeholder="자료 글을 붙여 넣으세요" className={input} />
              <div className="flex gap-2">
                <button name="intent" value="save-source" disabled={pending} data-testid="source-save"
                  className="rounded border border-gray-500 px-3 py-1 text-sm hover:bg-gray-100">자료 저장</button>
                <button name="intent" value="ai-draft" disabled={pending} data-testid="ai-draft"
                  className="rounded bg-purple-700 px-3 py-1 text-sm text-white hover:bg-purple-600 disabled:opacity-50">
                  {pending ? "처리 중…" : "AI로 문항 초안 만들기"}
                </button>
              </div>
            </section>

            <section className="flex flex-col gap-2">
              <h2 className="font-semibold">2. 문항 직접 넣기(초안으로 저장)</h2>
              <label className="flex flex-col text-sm">본문<textarea name="body" rows={2} data-testid="question-body" className={input} /></label>
              {[1, 2, 3, 4].map((n) => (
                <label key={n} className="flex flex-col text-sm">선택지 {n}
                  <input name={`choice_${n}`} data-testid={`question-choice-${n}`} className={input} />
                </label>
              ))}
              <label className="flex flex-col text-sm">정답(선택지 번호)
                <select name="correct_choice" defaultValue="1" data-testid="question-correct" className={input}>
                  {[1, 2, 3, 4].map((n) => <option key={n} value={n}>{n}</option>)}
                </select>
              </label>
              <label className="flex flex-col text-sm">판단 기준(「가장·최초·최고·제일·최대·최소」가 있으면 필수: 무엇으로 잰 것인지, 언제 기준인지)
                <input name="criterion" data-testid="question-criterion" className={input} />
              </label>
              <label className="flex flex-col text-sm">근거 문장(자료에서 그대로 복사)
                <textarea name="evidence" rows={2} data-testid="question-evidence" className={input} />
              </label>
              <label className="flex flex-col text-sm">근거의 출처(자료를 어디서 가져왔는지)
                <input name="evidence_source" data-testid="question-evidence-source" className={input} />
              </label>
              <button name="intent" value="save-question" disabled={pending} data-testid="question-save"
                className="self-start rounded bg-blue-700 px-4 py-1 text-white hover:bg-blue-600 disabled:opacity-50">문항 저장</button>
            </section>
          </form>
        </>
      )}

      <section>
        <h2 className="font-semibold">초안 {drafts.length}개</h2>
        <ul className="mt-2 flex flex-col gap-3">
          {drafts.map((q) => (
            <li key={q.id} className="rounded border border-gray-300 p-3">
              <QuestionView q={q} />
              {q.problem && <p className="mt-1 text-sm text-red-700">승인할 수 없는 이유: {q.problem}</p>}
              {!started && (
                <form action={action} className="mt-2 flex gap-2">
                  <input type="hidden" name="contest_id" value={contestId} />
                  <input type="hidden" name="question_id" value={q.id} />
                  <button name="intent" value="approve" disabled={pending} data-testid="question-approve"
                    className="rounded bg-green-700 px-3 py-1 text-sm text-white hover:bg-green-600 disabled:opacity-50">승인</button>
                  <button name="intent" value="delete-question" disabled={pending}
                    className="rounded border border-gray-500 px-3 py-1 text-sm hover:bg-gray-100">삭제</button>
                </form>
              )}
            </li>
          ))}
        </ul>
      </section>

      <section>
        <h2 className="font-semibold">승인한 문항 {approved.length}개 (응시하려면 5~20개 필요)</h2>
        <ul className="mt-2 flex flex-col gap-3">
          {approved.map((q) => (
            <li key={q.id} className="rounded border border-green-300 p-3">
              <QuestionView q={q} />
              {!started && (
                <form action={action} className="mt-2">
                  <input type="hidden" name="contest_id" value={contestId} />
                  <input type="hidden" name="question_id" value={q.id} />
                  <button name="intent" value="unapprove" disabled={pending} data-testid="question-unapprove"
                    className="rounded border border-gray-500 px-3 py-1 text-sm hover:bg-gray-100">승인 취소</button>
                </form>
              )}
            </li>
          ))}
        </ul>
      </section>
    </div>
  );
}

function QuestionView({ q }: { q: SetterQuestion }) {
  return (
    <div className="text-sm">
      <p className="font-medium">{q.body} {q.origin === "ai" && <span className="rounded bg-purple-100 px-1 text-xs">AI 초안</span>}</p>
      <ol className="ml-5 list-decimal">
        {q.choices.map((c, i) => (
          <li key={i} className={i + 1 === q.correct_choice ? "font-semibold text-green-800" : ""}>
            {c}{i + 1 === q.correct_choice && " (정답)"}
          </li>
        ))}
      </ol>
      <p className="text-gray-600">판단 기준: {q.criterion || "-"}</p>
      <p className="text-gray-600">근거: {q.evidence || "-"}</p>
      <p className="text-gray-600">출처: {q.evidence_source || "-"}</p>
    </div>
  );
}
