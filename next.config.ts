import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // 캐시 컴포넌트(cacheComponents)와 부분 프리페치는 켜지 않는다(DESIGN 1.3절). Next.js 16에서 둘 다 기본값이 꺼짐이다.
  // 이 앱의 화면은 로그인 사용자와 현재 시각에 따라 달라지므로, 캐시된 화면이 다른
  // 사용자에게 보이면 정답이나 남의 데이터가 샐 수 있다. 모든 화면이 쿠키를 읽어 요청마다 새로 만들어진다.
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
