"use server";

import { revalidatePath } from "next/cache";
import { blockedMessage } from "@/lib/result";
import { createClient } from "@/lib/supabase/server";

// 응시 중 동작. 본인 응시인지, 제출 전인지, 이 응시의 문항인지는 모두 DB 함수가 검사한다.
// 클라이언트가 보낸 점수·시각은 받지 않는다(PRD SEC-4). 시각은 서버 시각만 쓴다(ATT-11).

// 선택지를 누를 때마다 저장 (ATT-4: 새로 고침해도 고른 답이 남는다)
export async function saveResponse(attemptId: string, questionId: string, choice: number): Promise<string | null> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_save_response", { p_attempt: attemptId, p_question: questionId, p_choice: choice });
  return error ? blockedMessage(error) : null;
}

// 화면 이탈 1회 기록 (ATT-14). 늘어난 횟수를 돌려준다.
export async function recordLeave(attemptId: string): Promise<number | null> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_record_leave", { p_attempt: attemptId });
  return error ? null : (data as number);
}

// 제출 (ATT-9~13). 결과 문구는 DB 함수가 정한다: 「제출: …」 또는 「지각: …」
export async function submitAnswers(_prev: string | null, formData: FormData): Promise<string | null> {
  const attemptId = String(formData.get("attempt_id") ?? "");
  const contestId = String(formData.get("contest_id") ?? "");
  let responses: unknown = [];
  try {
    responses = JSON.parse(String(formData.get("responses") ?? "[]"));
  } catch {
    return "막힘: 답안 형식이 잘못되었습니다";
  }
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_submit_attempt", { p_attempt: attemptId, p_responses: responses });
  revalidatePath(`/contests/${contestId}`);
  if (error) return blockedMessage(error);
  const row = Array.isArray(data) ? data[0] : null;
  return (row?.result as string) ?? "막힘: 제출 결과를 확인하지 못했습니다";
}
