// Site settings. This is the only file you need to change.
// While supabaseUrl and supabaseAnonKey are empty, the site runs in demo mode:
// data stays in your browser only, and any password opens the admin panel.

window.TASKS_CONFIG = {
  title: "Tasks",
  subtitle: "A shared to-do list. Suggest new tasks and add to existing ones. Everything appears after review.",

  // Both values are in Supabase: the Connect button at the top of the project, or Settings → API Keys.
  supabaseUrl: "https://wxybhhcucdzqylbwkhhb.supabase.co",      // for example "https://abcdefgh.supabase.co"
  supabaseAnonKey: "sb_publishable_8fveE1687Muy_WEx274oeA_whLIeewu"   // publishable key (sb_publishable_...) or the legacy anon key. NEVER secret / service_role!
};
