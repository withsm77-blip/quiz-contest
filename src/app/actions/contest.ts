"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { generateDrafts } from "@/lib/ai";
import { blockedMessage } from "@/lib/result";
import { createClient } from "@/lib/supabase/server";
import { parseKstInput } from "@/lib/time";

// 모든 규칙 검사는 DB 함수가 한다. 여기서는 입력을 정리해 넘기고, 결과를 result 문구로 바꾼다.
// 클라이언트가 보낸 setter_id 같은 값은 받지 않는다(PRD SEC-4).

function readTimes(formData: FormData) {
  const starts = parseKstInput(String(formData.get("starts_at") ?? ""));
  const ends = parseKstInput(String(formData.get("ends_at") ?? ""));
  return { starts, ends };
}

// 대회 개최 (PRD CON-1~4)
export async function createContest(_prev: string | null, formData: FormData): Promise<string | null> {
  const { starts, ends } = readTimes(formData);
  if (!starts || !ends) return "막힘: 시작 시각과 종료 시각을 올바른 형식으로 넣으세요";
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_create_contest", {
    p_title: String(formData.get("title") ?? ""),
    p_starts_at: starts.toISOString(),
    p_ends_at: ends.toISOString(),
  });
  if (error) return blockedMessage(error);
  revalidatePath("/");
  redirect(`/contests/${data}`);
}

// 대회 수정: 시작 전, 내 대회만 (PRD CON-6, 7)
async function updateContest(_prev: string | null, formData: FormData): Promise<string | null> {
  const contestId = String(formData.get("contest_id") ?? "");
  const { starts, ends } = readTimes(formData);
  if (!starts || !ends) return "막힘: 시작 시각과 종료 시각을 올바른 형식으로 넣으세요";
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_update_contest", {
    p_contest: contestId,
    p_title: String(formData.get("title") ?? ""),
    p_starts_at: starts.toISOString(),
    p_ends_at: ends.toISOString(),
  });
  if (error) return blockedMessage(error);
  revalidatePath(`/contests/${contestId}`);
  return "저장: 대회 정보를 고쳤습니다";
}

// 자료 저장 (PRD Q-4)
async function saveSourceText(contestId: string, text: string) {
  const supabase = await createClient();
  return supabase.rpc("qz_save_source", { p_contest: contestId, p_text: text });
}

// 출제자 화면의 모든 단추(source-save, ai-draft, question-save, question-approve, 승인 취소, 삭제, 대회 수정)는
// 이 함수 하나로 처리하고, 누른 단추의 name="intent" 값으로 할 일을 고른다.
// 화면의 result 칸을 하나로 유지하기 위해서다(result가 여러 개면 채점 프로그램이 어느 것을 볼지 모호해짐).
export async function setterFormAction(_prev: string | null, formData: FormData): Promise<string | null> {
  const contestId = String(formData.get("contest_id") ?? "");
  const intent = String(formData.get("intent") ?? "");
  const source = String(formData.get("source_text") ?? "");
  const supabase = await createClient();

  if (intent === "save-source") {
    const { error } = await saveSourceText(contestId, source);
    revalidatePath(`/contests/${contestId}`);
    return error ? blockedMessage(error) : "저장: 자료를 저장했습니다";
  }

  // 자료 칸에 글이 있으면 문항 저장·AI 초안 전에 함께 저장한다(공고 2.6.4항 source-save 설명)
  if (source.trim()) {
    const { error } = await saveSourceText(contestId, source);
    if (error) return blockedMessage(error);
  }

  if (intent === "ai-draft") {
    // 출제자 확인과 시작 전 확인은 DB 함수가 한다. 자료는 DB에 저장된 값을 다시 읽어 쓴다.
    const { data: rows, error } = await supabase.rpc("qz_get_contest", { p_contest: contestId });
    const contest = Array.isArray(rows) ? rows[0] : null;
    if (error || !contest?.is_owner) return "막힘: 내 대회가 아닙니다";
    // 시작한 대회에서는 AI를 부르기 전에 막는다(어차피 저장이 막히므로 AI 호출 비용만 낭비됨, 리뷰어 지적 5)
    if (new Date(contest.server_now) >= new Date(contest.starts_at)) return "막힘: 시작한 대회는 고칠 수 없습니다";
    try {
      const drafts = await generateDrafts(contest.source_text ?? "");
      let saved = 0;
      for (const d of drafts) {
        const { error: e } = await supabase.rpc("qz_add_question", {
          p_contest: contestId, p_body: d.body, p_choices: d.choices, p_correct: d.correct_choice,
          p_criterion: d.criterion, p_evidence: d.evidence, p_evidence_source: d.evidence_source, p_origin: "ai",
        });
        if (!e) saved++;
      }
      revalidatePath(`/contests/${contestId}`);
      if (saved === 0) throw new Error("초안을 저장하지 못함");
      return `저장: AI 초안 ${saved}개를 만들었습니다. 승인하기 전에 꼭 확인하세요`;
    } catch (e) {
      const reason = e instanceof Error ? e.message : "알 수 없는 오류";
      return `실패: AI 초안을 만들지 못했습니다(${reason}). 아래 「문항 직접 넣기」 칸에 문항을 직접 입력하세요`;
    }
  }

  if (intent === "save-question") {
    const choices = [1, 2, 3, 4].map((n) => String(formData.get(`choice_${n}`) ?? ""));
    const { error } = await supabase.rpc("qz_add_question", {
      p_contest: contestId,
      p_body: String(formData.get("body") ?? ""),
      p_choices: choices,
      p_correct: Number(formData.get("correct_choice") ?? 0),
      p_criterion: String(formData.get("criterion") ?? ""),
      p_evidence: String(formData.get("evidence") ?? ""),
      p_evidence_source: String(formData.get("evidence_source") ?? ""),
      p_origin: "manual",
    });
    revalidatePath(`/contests/${contestId}`);
    return error ? blockedMessage(error) : "저장: 문항을 초안으로 저장했습니다. 확인한 뒤 승인하세요";
  }
  if (intent === "approve" || intent === "unapprove" || intent === "delete-question") {
    const fn = { approve: "qz_approve_question", unapprove: "qz_unapprove_question", "delete-question": "qz_delete_question" }[intent];
    const { error } = await supabase.rpc(fn, { p_question: String(formData.get("question_id") ?? "") });
    revalidatePath(`/contests/${contestId}`);
    if (error) return blockedMessage(error);
    return { approve: "저장: 승인했습니다", unapprove: "저장: 승인을 취소했습니다", "delete-question": "저장: 문항을 삭제했습니다" }[intent];
  }

  if (intent === "update-contest") {
    return updateContest(null, formData);
  }
  return "막힘: 알 수 없는 요청입니다";
}

// 대회 삭제 (시작 전, D-3)
export async function deleteContest(formData: FormData) {
  const contestId = String(formData.get("contest_id") ?? "");
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_delete_contest", { p_contest: contestId });
  if (error) redirect(`/contests/${contestId}?blocked=delete`);
  revalidatePath("/");
  redirect("/");
}

// 응시 시작 (PRD ATT-1~3). 성공하면 응시 화면으로 간다.
export async function startAttempt(_prev: string | null, formData: FormData): Promise<string | null> {
  const contestId = String(formData.get("contest_id") ?? "");
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_start_attempt", { p_contest: contestId });
  if (error) return blockedMessage(error);
  redirect(`/contests/${contestId}/attempt`);
}
