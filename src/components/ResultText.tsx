// 결과 안내(result). 한 화면에 하나만 둔다. 첫 낱말: 제출·지각·막힘·실패·저장 (공고 2.6.6항)
export default function ResultText({ text }: { text: string | null | undefined }) {
  if (!text) return null;
  const bad = text.startsWith("막힘") || text.startsWith("실패") || text.startsWith("지각");
  return (
    <p data-testid="result" role="status"
      className={`mt-2 rounded px-3 py-2 text-sm ${bad ? "bg-red-50 text-red-800" : "bg-green-50 text-green-800"}`}>
      {text}
    </p>
  );
}
