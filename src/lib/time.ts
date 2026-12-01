// 시각 표시: 서버 시간대(Vercel은 UTC)와 상관없이 항상 한국 시각으로 보여 준다(PRD CON-5).
const KST_FORMAT = new Intl.DateTimeFormat("ko-KR", {
  timeZone: "Asia/Seoul",
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
  hour12: false,
});

export function formatKst(iso: string | null | undefined) {
  if (!iso) return "-";
  return KST_FORMAT.format(new Date(iso)) + " (한국 시각)";
}
