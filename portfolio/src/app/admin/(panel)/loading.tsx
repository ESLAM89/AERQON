import { Skeleton } from "@/components/ui/skeleton";

export default function Loading() {
  return (
    <div role="status" aria-busy="true">
      <Skeleton className="mb-6 h-9 w-48" />
      <div className="space-y-3">{Array.from({ length: 6 }, (_, i) => <Skeleton key={i} className="h-18 rounded-card" />)}</div>
    </div>
  );
}
