// Manda un correo a la dueña cuando alguien pide la prueba gratis del sistema para lotificadoras.
// La página manda solo el id de la solicitud. Los datos se leen con lotif_tomar_aviso, que los entrega
// una sola vez y solo para solicitudes de menos de 10 minutos (así no se puede abusar del aviso).
// Variables en Vercel: RESEND_API_KEY (clave de Resend) y AVISO_CORREO (correo de la dueña).

const SUPABASE_URL = process.env.SUPABASE_URL || "https://zjqogeateqsgortmswbt.supabase.co";
const SUPABASE_KEY = process.env.SUPABASE_ANON_KEY || "sb_publishable_6-XSGhoGL2aKdZkxnxOG7Q_1WjLTijN";
const RESEND_KEY = process.env.RESEND_API_KEY;
const CORREO = process.env.AVISO_CORREO || "lissbeltraniraheta@gmail.com";
const LINK = "https://ordena-tu-negocio.vercel.app/demo-lotes/#pruebas";

const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function handler(req, res) {
  if (req.method !== "POST") return res.status(405).json({ error: "Use POST" });
  const id = String((req.body && req.body.id) || "");
  if (!UUID.test(id)) return res.status(400).json({ error: "Solicitud no válida" });
  if (!RESEND_KEY) { console.log("[aviso] falta RESEND_API_KEY"); return res.status(200).json({ ok: false }); }

  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/lotif_tomar_aviso`, {
    method: "POST",
    headers: { apikey: SUPABASE_KEY, Authorization: `Bearer ${SUPABASE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_id: id }),
  });
  if (!r.ok) { console.log("[aviso] supabase", r.status, await r.text()); return res.status(200).json({ ok: false }); }
  const filas = await r.json();
  if (!Array.isArray(filas) || !filas.length) return res.status(200).json({ ok: false });
  const s = filas[0];

  const dig = String(s.telefono).replace(/\D/g, "");
  const wa = `https://wa.me/${dig.length === 8 ? "503" + dig : dig}`;
  const accion = s.tiene_cuenta ? 'Ya tiene cuenta: en Pruebas tóquele <b>"Activar 30 días"</b>.' : 'No tiene cuenta: en Pruebas tóquele <b>"Crear usuario"</b>.';
  const fila = (k, v) => `<tr><td style="padding:6px 10px 6px 0;color:#5f625a">${k}</td><td style="padding:6px 0"><b>${v}</b></td></tr>`;
  const html = `<div style="font-family:Arial,sans-serif;font-size:15px;color:#1d241f;max-width:520px">
<h2 style="color:#1e3a2b;margin:0 0 10px">Nueva solicitud de prueba gratis</h2>
<p style="margin:0 0 10px">Alguien pidió la prueba de 30 días del sistema para lotificadoras.</p>
<table style="border-collapse:collapse">${fila("Nombre", esc(s.nombre))}${s.lotificacion ? fila("Lotificación", esc(s.lotificacion)) : ""}${fila("WhatsApp", `<a href="${esc(wa)}">${esc(s.telefono)}</a>`)}${s.email ? fila("Correo de su cuenta", esc(s.email)) : ""}</table>
<p style="margin:14px 0">${accion}</p>
<p style="margin:18px 0"><a href="${LINK}" style="background:#1e3a2b;color:#fff;padding:10px 16px;border-radius:8px;text-decoration:none">Abrir Pruebas</a></p></div>`;

  const m = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${RESEND_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from: "Ordena tu Negocio <onboarding@resend.dev>",
      to: [CORREO],
      subject: `Nueva solicitud de prueba: ${String(s.lotificacion || s.nombre).slice(0, 60)}`,
      html,
    }),
  });
  if (!m.ok) { console.log("[aviso] resend", m.status, await m.text()); return res.status(200).json({ ok: false }); }
  return res.status(200).json({ ok: true });
}
