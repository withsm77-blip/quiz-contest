import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // 캐시 컴포넌트와 부분 프리페치는 끈다(DESIGN 1.3절).
  // 이 앱의 화면은 로그인 사용자와 현재 시각에 따라 달라지므로, 캐시된 화면이 다른
  // 사용자에게 보이면 정답이나 남의 데이터가 샐 수 있다. 모든 화면을 요청마다 새로 만든다.
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
