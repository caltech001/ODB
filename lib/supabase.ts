import { createClient } from "@supabase/supabase-js";

const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const supabaseKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";

/** False until .env.local holds a real project URL and publishable key. */
export const isSupabaseConfigured =
  /^https?:\/\//.test(supabaseUrl) &&
  supabaseKey !== "" &&
  supabaseKey !== "sb_publishable_your_key";

// createClient throws on an empty URL, which would hide the setup message on the
// home page and break builds that have no .env.local.
export const supabase = createClient(
  isSupabaseConfigured ? supabaseUrl : "http://localhost:54321",
  isSupabaseConfigured ? supabaseKey : "not-configured",
);
