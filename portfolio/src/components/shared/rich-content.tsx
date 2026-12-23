import type { ContentBlock } from "@/lib/validations/content";

/** **bold** and [label](https://…) inside a block. Everything else is plain text, so nothing can inject markup. */
function inline(text: string) {
  return text.split(/(\*\*[^*]+\*\*|\[[^\]]+\]\(https?:\/\/[^\s)]+\))/g).map((part, i) => {
    if (part.startsWith("**") && part.endsWith("**") && part.length > 4) return <strong key={i}>{part.slice(2, -2)}</strong>;
    const link = part.match(/^\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)$/);
    if (link)
      return (
        <a key={i} href={link[2]} target="_blank" rel="noopener noreferrer" className="text-brand underline underline-offset-4">
          {link[1]}
        </a>
      );
    return part;
  });
}

export function Prose({ text, className }: { text: string; className?: string }) {
  return (
    <div className={className}>
      {text.split(/\n{2,}/).filter((p) => p.trim()).map((p, i) => (
        <p key={i} className="type-lead whitespace-pre-line text-ink/85 not-first:mt-4">{inline(p.trim())}</p>
      ))}
    </div>
  );
}

export function RichContent({ blocks }: { blocks: ContentBlock[] }) {
  return (
    <div className="space-y-5">
      {blocks.filter((b) => b.text.trim()).map((block, i) => {
        if (block.type === "heading") return <h3 key={i} className="type-heading pt-3">{block.text}</h3>;
        if (block.type === "quote")
          return <blockquote key={i} className="type-lead border-s-2 border-brand ps-5 text-ink">{inline(block.text)}</blockquote>;
        if (block.type === "list")
          return (
            <ul key={i} className="type-lead list-disc space-y-1.5 ps-5 text-ink/85 marker:text-brand">
              {block.text.split("\n").filter((l) => l.trim()).map((line, j) => <li key={j}>{inline(line.trim())}</li>)}
            </ul>
          );
        return <Prose key={i} text={block.text} />;
      })}
    </div>
  );
}
