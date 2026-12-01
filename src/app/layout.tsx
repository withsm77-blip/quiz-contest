import type { Metadata } from "next";
import Header from "@/components/Header";
import Footer from "@/components/Footer";
import "./globals.css";

export const metadata: Metadata = {
  title: "공정한 퀴즈 대회",
  description: "제한 시간 안에 문항을 풀고 순위를 겨루는 온라인 퀴즈 대회",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ko" className="h-full antialiased">
      <body className="flex min-h-full flex-col">
        <Header />
        <main className="mx-auto w-full max-w-3xl flex-1 p-4">{children}</main>
        <Footer />
      </body>
    </html>
  );
}
