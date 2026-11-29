// Hands the page its public Supabase settings from Vercel environment variables.
// The anon (publishable) key is safe in the browser: row-level security in
// supabase/schema.sql decides what it can read and write.
module.exports = (req, res) => {
  const env = process.env;
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  res.end(JSON.stringify({
    url: env.SUPABASE_URL || env.NEXT_PUBLIC_SUPABASE_URL || "",
    anonKey: env.SUPABASE_ANON_KEY || env.NEXT_PUBLIC_SUPABASE_ANON_KEY || env.SUPABASE_PUBLISHABLE_KEY || env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || ""
  }));
};
