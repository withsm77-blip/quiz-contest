// 모든 화면 아래쪽의 채점용 표지 (공고 2.6.9항, PRD UI-3)
// build-sha: Vercel이 빌드할 때 넣어 주는 커밋 번호의 앞 7자리. 로컬에서는 「local」.
export default function Footer() {
  const sha = (process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA ?? "local").slice(0, 7);
  return (
    <footer className="mt-auto border-t border-gray-300">
      <div className="mx-auto flex max-w-3xl justify-between gap-4 p-4 text-xs text-gray-600">
        <span>판 <span data-testid="build-sha">{sha}</span></span>
        <span data-testid="submitter">2492 전수민</span>
      </div>
    </footer>
  );
}
