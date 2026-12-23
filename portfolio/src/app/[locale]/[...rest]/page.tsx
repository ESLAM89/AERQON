import { notFound } from "next/navigation";

export const generateStaticParams = () => [];

/** Unknown addresses inside a language get that language's 404 page. */
export default function UnknownPage() {
  notFound();
}
