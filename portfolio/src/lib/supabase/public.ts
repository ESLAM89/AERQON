import "server-only";
import { createClient } from "@supabase/supabase-js";
import type { Database } from "@/types/database";
import { supabaseKey, supabaseUrl } from "@/lib/env";

/** Every admin save expires this tag, so visitors see changes on their next request. */
export const CONTENT_TAG = "content";

/** Anonymous client for public pages: row level security applies, responses are cached. */
export function publicClient() {
  return createClient<Database>(supabaseUrl, supabaseKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: {
      fetch: (input, init) =>
        fetch(input, { ...init, cache: "force-cache", next: { tags: [CONTENT_TAG], revalidate: 3600 } }),
    },
  });
}
