// Ajanda Travay : administratè a bay yon moun aksè, oswa li bay yon nouvo modpas pwovizwa.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const rep = (kò: unknown, status = 200) =>
  new Response(JSON.stringify(kò), { status, headers: { ...cors, "Content-Type": "application/json" } });

const modpasPwovizwa = () => {
  const l = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789"; // 54 karaktè, san 0/O, 1/l/i
  let s = "";
  while (s.length < 12) for (const b of crypto.getRandomValues(new Uint8Array(24))) if (b < 216 && s.length < 12) s += l[b % 54];
  return s + "-7k";
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return rep({ message: "POST sèlman" }, 405);
  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false, autoRefreshToken: false } });

    const jeton = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: ki } = await db.auth.getUser(jeton);
    if (!ki?.user) return rep({ message: "Konekte ankò." }, 401);
    const { data: chef } = await db.from("travay_manm").select("wol").eq("user_id", ki.user.id).eq("aktif", true).maybeSingle();
    if (chef?.wol !== "admin") return rep({ message: "Se administratè a sèlman ki ka fè sa." }, 403);

    const b = await req.json();

    if (b.aksyon === "modpas") {
      const { data: m } = await db.from("travay_manm").select("user_id").eq("id", Number(b.id)).maybeSingle();
      if (!m) return rep({ message: "Moun sa a pa egziste." }, 404);
      const modpas = modpasPwovizwa();
      const { error } = await db.auth.admin.updateUserById(m.user_id, { password: modpas, user_metadata: { dwe_chanje: true } });
      if (error) throw error;
      return rep({ modpas });
    }

    const imel = String(b.imel ?? "").trim().toLowerCase();
    const non = String(b.non ?? "").trim();
    const wol = String(b.wol ?? "");
    const depatman_id = b.depatman_id ? Number(b.depatman_id) : null;
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(imel)) return rep({ message: "Imel la pa bon." }, 400);
    if (non.length < 2) return rep({ message: "Ekri non moun nan." }, 400);
    if (!["admin", "responsab", "ajan"].includes(wol)) return rep({ message: "Chwazi yon wòl." }, 400);
    if (wol === "responsab" && !depatman_id) return rep({ message: "Chwazi depatman moun nan." }, 400);

    const { data: egziste, error: e1 } = await db.rpc("travay_jwenn_kont", { p_imel: imel });
    if (e1) throw e1;
    const modpas = modpasPwovizwa();
    let user_id = egziste as string | null;
    if (user_id) {
      const { data: deja } = await db.from("travay_manm").select("id").eq("user_id", user_id).maybeSingle();
      if (deja) return rep({ message: "Moun sa a nan ekip la deja." }, 409);
      // Kont ki te kreye san envitasyon : nou ranplase modpas la, konsa moun ki te kreye l la pa ka antre.
      const { error } = await db.auth.admin.updateUserById(user_id,
        { password: modpas, email_confirm: true, user_metadata: { name: non, dwe_chanje: true } });
      if (error) throw error;
    } else {
      const { data, error } = await db.auth.admin.createUser({
        email: imel, password: modpas, email_confirm: true, user_metadata: { name: non, dwe_chanje: true },
      });
      if (error) throw error;
      user_id = data.user.id;
    }
    const { error: e2 } = await db.from("travay_manm").insert({ user_id, imel, non, wol, depatman_id, kont_app: true });
    if (e2) {
      if (!egziste) await db.auth.admin.deleteUser(user_id!); // pa kite yon kont san aksè dèyè
      throw e2;
    }
    return rep({ modpas });
  } catch (e) {
    console.error(e);
    return rep({ message: "Gen yon pwoblèm sou sèvè a. Eseye ankò." }, 500);
  }
});
