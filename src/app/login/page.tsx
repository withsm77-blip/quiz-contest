import { redirect } from "next/navigation";
import LoginForm from "@/components/LoginForm";
import { getCurrentUser } from "@/lib/auth";

export default async function LoginPage({ searchParams }: PageProps<"/login">) {
  const { user } = await getCurrentUser();
  if (user) redirect("/");
  const sp = await searchParams;
  return <LoginForm githubError={sp.error === "github"} />;
}
