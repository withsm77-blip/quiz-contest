import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "공정한 퀴즈 대회",
  description: "제한 시간 안에 문항을 풀고 순위를 겨루는 온라인 퀴즈 대회",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ko" className="h-full antialiased">
      <body className="min-h-full flex flex-col">{children}</body>
    </html>
  );
}
