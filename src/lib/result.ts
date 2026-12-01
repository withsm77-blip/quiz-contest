// DB 함수의 오류를 화면의 result 문구로 바꾼다.
// DB 함수는 규칙 위반을 「막힘: …」으로 알려 준다(공고 2.6.6항의 첫 낱말 규칙).
// 그 밖의 오류는 내부 내용을 드러내지 않고 「막힘」으로 통일한다.
export function blockedMessage(error: { message?: string } | null | undefined, fallback = "요청을 처리하지 못했습니다") {
  const msg = error?.message ?? "";
  if (msg.startsWith("막힘")) return msg;
  if (msg.includes("permission denied")) return "막힘: 권한이 없습니다";
  return `막힘: ${fallback}`;
}
