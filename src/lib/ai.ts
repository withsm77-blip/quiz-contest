// AI 문항 초안 (PRD Q-7, DESIGN 5절). 서버에서만 실행된다.
// 오픈라우터 키는 서버 환경 변수 OPENROUTER_API_KEY에만 둔다(NEXT_PUBLIC_을 붙이지 않음).

export type DraftQuestion = {
  body: string;
  choices: [string, string, string, string];
  correct_choice: number;
  criterion: string;
  evidence: string;
  evidence_source: string;
};

const PROMPT = `너는 퀴즈 출제 도우미다. 아래 「자료」만 근거로 4지선다 문항 초안을 최대 5개 만든다.
규칙:
- 각 문항의 정답 근거가 되는 문장을 자료에서 한 글자도 바꾸지 말고 그대로 복사해 evidence에 넣는다.
- 본문이나 선택지에 「가장」, 「최초」, 「최고」, 「제일」, 「최대」, 「최소」가 들어가면 criterion에 무엇으로 잰 것인지와 언제 기준인지를 적는다. 없으면 빈 문자열.
- evidence_source에는 자료의 출처를 적는다. 자료에 출처가 없으면 "출제자가 제공한 자료"라고 적는다.
- 선택지 4개는 서로 달라야 한다. correct_choice는 정답 선택지 번호(1~4)다.
- 실제 사람의 이름이나 학번은 쓰지 않는다.
- 다른 말 없이 JSON 배열만 출력한다. 형식:
[{"body":"…","choices":["…","…","…","…"],"correct_choice":1,"criterion":"","evidence":"…","evidence_source":"…"}]`;

function pickArray(text: string): unknown {
  const start = text.indexOf("[");
  const end = text.lastIndexOf("]");
  if (start < 0 || end <= start) throw new Error("JSON 배열이 없음");
  return JSON.parse(text.slice(start, end + 1));
}

function clean(item: unknown): DraftQuestion | null {
  if (!item || typeof item !== "object") return null;
  const o = item as Record<string, unknown>;
  const str = (v: unknown, max: number) => (typeof v === "string" ? v.trim().slice(0, max) : "");
  const choices = Array.isArray(o.choices) ? o.choices.map((c) => str(c, 200)) : [];
  const correct = Number(o.correct_choice);
  const body = str(o.body, 1000);
  if (!body || choices.length !== 4 || !Number.isInteger(correct) || correct < 1 || correct > 4) return null;
  return {
    body,
    choices: choices as DraftQuestion["choices"],
    correct_choice: correct,
    criterion: str(o.criterion, 1000),
    evidence: str(o.evidence, 2000),
    evidence_source: str(o.evidence_source, 500),
  };
}

// 실패하면 예외를 던진다. 호출한 쪽이 「실패: …」로 바꿔 보여 준다.
export async function generateDrafts(sourceText: string): Promise<DraftQuestion[]> {
  const key = process.env.OPENROUTER_API_KEY;
  if (!key) throw new Error("AI 키가 설정되어 있지 않음");
  if (!sourceText.trim()) throw new Error("자료가 비어 있음");
  const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: process.env.OPENROUTER_MODEL || "openai/gpt-4o-mini",
      messages: [
        { role: "system", content: PROMPT },
        { role: "user", content: `자료:\n${sourceText.slice(0, 12000)}` },
      ],
      temperature: 0.3,
    }),
    signal: AbortSignal.timeout(25_000),
  });
  if (!res.ok) throw new Error(`AI 서버 응답 ${res.status}`);
  const data = await res.json();
  const text: string = data?.choices?.[0]?.message?.content ?? "";
  const arr = pickArray(text);
  if (!Array.isArray(arr)) throw new Error("응답 형식 오류");
  const drafts = arr.map(clean).filter((d): d is DraftQuestion => d !== null).slice(0, 5);
  if (drafts.length === 0) throw new Error("쓸 수 있는 문항이 없음");
  return drafts;
}
