// حط بيانات مشروعك من Supabase > Project Settings > API
window.db = supabase.createClient('https://YOUR-PROJECT.supabase.co', 'YOUR-ANON-KEY');
window.$ = s => document.querySelector(s);
window.rpc = async (fn, args) => { const { data, error } = await db.rpc(fn, args); if (error) throw error; return data; };
