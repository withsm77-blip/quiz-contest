// 시각 처리 (PRD CON-4, CON-5, DESIGN 4.3절)
// · 화면 표시: 서버 시간대(Vercel은 UTC)와 상관없이 항상 한국 시각으로 보여 준다.
// · 입력 해석: 오프셋이 없는 시각(datetime-local 칸의 값)은 한국 시각(+09:00)으로 읽는다.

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

// 2026-12-15T09:00, 2026-12-15T09:00:30 → +09:00으로 해석
// 2026-12-15T09:00:00+09:00, 2026-12-15T00:00:00Z → 적힌 오프셋대로 해석
// 그 밖의 형식이면 null
const LOCAL_RE = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?$/;
const OFFSET_RE = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})$/;

export function parseKstInput(text: string | null | undefined): Date | null {
  const s = (text ?? "").trim();
  let iso: string;
  if (LOCAL_RE.test(s)) {
    const m = s.match(LOCAL_RE)!;
    iso = `${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${m[6] ?? "00"}+09:00`;
  } else if (OFFSET_RE.test(s)) {
    iso = s;
  } else {
    return null;
  }
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return null;
  // 2026-02-30 같은 없는 날짜는 Date가 다음 달로 넘겨 버리므로, 한국 시각으로 되돌려 같은지 확인한다
  const back = toDatetimeLocalKst(d.toISOString());
  const head = s.slice(0, 16);
  if (LOCAL_RE.test(s) && back !== head) return null;
  return d;
}

// datetime-local 칸에 넣을 값(한국 시각, 분 단위): 2026-12-15T09:00
export function toDatetimeLocalKst(iso: string) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Seoul", year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", hour12: false,
    }).formatToParts(new Date(iso)).map((p) => [p.type, p.value]),
  );
  const hour = parts.hour === "24" ? "00" : parts.hour;
  return `${parts.year}-${parts.month}-${parts.day}T${hour}:${parts.minute}`;
}
