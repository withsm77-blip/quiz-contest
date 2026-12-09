// 시각 해석 시험 (TEST-PLAN 4절). 서버 시간대가 UTC여도 한국 시각으로 읽는지 본다.
// 실행: npm test   (TZ를 바꿔서도 실행: 파워셸 $env:TZ="UTC"; npm test)
import { test } from "node:test";
import assert from "node:assert/strict";
import { parseKstInput, toDatetimeLocalKst } from "../src/lib/time.ts";

test("datetime-local 형식은 한국 시각으로 읽는다", () => {
  assert.equal(parseKstInput("2026-12-15T09:00")?.toISOString(), "2026-12-15T00:00:00.000Z");
});
test("오프셋이 있으면 그대로 읽는다", () => {
  assert.equal(parseKstInput("2026-12-15T09:00:00+09:00")?.toISOString(), "2026-12-15T00:00:00.000Z");
  assert.equal(parseKstInput("2026-12-15T00:00:00Z")?.toISOString(), "2026-12-15T00:00:00.000Z");
});
test("날짜가 바뀌는 시각(한국 00:30 = 전날 UTC 15:30)", () => {
  assert.equal(parseKstInput("2026-12-15T00:30")?.toISOString(), "2026-12-14T15:30:00.000Z");
});
test("잘못된 형식과 없는 날짜는 null", () => {
  for (const s of ["", "2026-12-15", "2026/12/15 09:00", "2026-02-30T09:00", "2026-12-15T25:00", "abc"]) {
    assert.equal(parseKstInput(s), null, s);
  }
});
test("화면 칸용 값으로 되돌리기", () => {
  assert.equal(toDatetimeLocalKst("2026-12-15T00:00:00.000Z"), "2026-12-15T09:00");
  assert.equal(toDatetimeLocalKst("2026-12-14T15:30:00.000Z"), "2026-12-15T00:30");
});
