/**
 * Tic-Tac — Vérification du numéro par code OTP envoyé sur WhatsApp
 * (WhatsApp Cloud API, modèle de catégorie « Authentification »).
 *
 * Le token WhatsApp reste côté serveur (secret WHATSAPP_TOKEN) : il ne doit
 * jamais être embarqué dans l'application.
 *
 *  - sendWhatsAppOtp   { phone, purpose }                 → envoie un code
 *  - verifyWhatsAppOtp { phone, code, purpose, ... }      → vérifie le code
 *      purpose = "signup" : crée le compte (téléphone + mot de passe)
 *      purpose = "reset"  : remplace le mot de passe
 *      purpose = "link"   : associe le numéro au compte connecté
 */
const crypto = require("crypto");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret, defineString } = require("firebase-functions/params");
const { setGlobalOptions } = require("firebase-functions/v2");
const admin = require("firebase-admin");

admin.initializeApp();
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

const WHATSAPP_TOKEN = defineSecret("WHATSAPP_TOKEN");
const PHONE_NUMBER_ID = defineString("WHATSAPP_PHONE_NUMBER_ID", {
  default: "1542549052255552",
});
const TEMPLATE_NAME = defineString("WHATSAPP_OTP_TEMPLATE", {
  default: "tictac_auth",
});
const TEMPLATE_LANG = defineString("WHATSAPP_OTP_LANG", { default: "fr" });

const CODE_TTL_MS = 10 * 60 * 1000; // code valable 10 minutes
const RESEND_DELAY_MS = 60 * 1000; // 1 envoi / minute
const MAX_SENDS_PER_HOUR = 5;
const MAX_ATTEMPTS = 5; // essais par code
const PURPOSES = ["signup", "reset", "link"];

const db = () => admin.firestore();
const auth = () => admin.auth();

// ─── Utilitaires ────────────────────────────────────────────────

/** Même normalisation que AuthService.normalizePhone côté Flutter. */
function normalizePhone(raw) {
  let p = String(raw || "").replace(/[^\d+]/g, "");
  if (!p.startsWith("+")) {
    if (p.startsWith("243")) p = "+" + p;
    else if (p.startsWith("0")) p = "+243" + p.substring(1);
    else p = "+243" + p;
  }
  if (!/^\+\d{9,15}$/.test(p)) {
    throw new HttpsError("invalid-argument", "Numéro de téléphone invalide.");
  }
  return p;
}

/** Identifiant technique du mot de passe (cf. AuthService.phoneLoginId). */
const loginEmail = (phone) => `${phone.replace(/\D/g, "")}@tel.tictac.app`;

const hashCode = (phone, code) =>
  crypto.createHash("sha256").update(`${phone}:${code}`).digest("hex");

function checkPurpose(purpose) {
  if (!PURPOSES.includes(purpose)) {
    throw new HttpsError("invalid-argument", "Requête invalide.");
  }
}

/** Compte Firebase existant pour ce numéro (par téléphone ou identifiant). */
async function findUser(phone) {
  for (const get of [
    () => auth().getUserByPhoneNumber(phone),
    () => auth().getUserByEmail(loginEmail(phone)),
  ]) {
    try {
      return await get();
    } catch (e) {
      if (e.code !== "auth/user-not-found") throw e;
    }
  }
  return null;
}

/** Vérifie que l'état du compte correspond à l'opération demandée. */
async function checkAccountState(phone, purpose, uid) {
  const user = await findUser(phone);
  if (purpose === "signup" && user) {
    throw new HttpsError(
      "already-exists",
      "Un compte existe déjà avec ce numéro. Connectez-vous."
    );
  }
  if (purpose === "reset" && !user) {
    throw new HttpsError(
      "not-found",
      "Aucun compte associé à ce numéro. Créez un compte."
    );
  }
  if (purpose === "link") {
    if (!uid) {
      throw new HttpsError("unauthenticated", "Vous devez être connecté.");
    }
    if (user && user.uid !== uid) {
      throw new HttpsError(
        "already-exists",
        "Ce numéro est déjà associé à un autre compte."
      );
    }
  }
  return user;
}

async function sendWhatsApp(phone, code) {
  const url = `https://graph.facebook.com/v21.0/${PHONE_NUMBER_ID.value()}/messages`;
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${WHATSAPP_TOKEN.value()}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      messaging_product: "whatsapp",
      to: phone.replace(/\D/g, ""),
      type: "template",
      template: {
        name: TEMPLATE_NAME.value(),
        language: { code: TEMPLATE_LANG.value() },
        components: [
          { type: "body", parameters: [{ type: "text", text: code }] },
          {
            // Bouton « Copier le code » des modèles d'authentification.
            type: "button",
            sub_type: "url",
            index: "0",
            parameters: [{ type: "text", text: code }],
          },
        ],
      },
    }),
  });
  if (res.ok) return;
  const body = await res.json().catch(() => ({}));
  const err = body.error || {};
  console.error("WhatsApp API error", res.status, JSON.stringify(err));
  // 131026 : numéro sans WhatsApp / message non délivrable
  if (err.code === 131026 || err.code === 131030) {
    throw new HttpsError(
      "failed-precondition",
      "Ce numéro n'a pas de compte WhatsApp actif."
    );
  }
  throw new HttpsError(
    "unavailable",
    "Impossible d'envoyer le code WhatsApp. Réessayez dans un instant."
  );
}

// ─── Envoi du code ──────────────────────────────────────────────

exports.sendWhatsAppOtp = onCall(
  { secrets: [WHATSAPP_TOKEN] },
  async (req) => {
    const { purpose } = req.data || {};
    checkPurpose(purpose);
    const phone = normalizePhone(req.data.phone);
    await checkAccountState(phone, purpose, req.auth?.uid);

    const ref = db().collection("otp_codes").doc(phone);
    const now = Date.now();
    const code = String(crypto.randomInt(0, 1000000)).padStart(6, "0");

    await db().runTransaction(async (tx) => {
      const prev = (await tx.get(ref)).data() || {};
      if (prev.lastSentAt && now - prev.lastSentAt < RESEND_DELAY_MS) {
        throw new HttpsError(
          "resource-exhausted",
          "Patientez une minute avant de redemander un code."
        );
      }
      const windowStart =
        prev.windowStart && now - prev.windowStart < 3600e3
          ? prev.windowStart
          : now;
      const sends = windowStart === prev.windowStart ? prev.sends || 0 : 0;
      if (sends >= MAX_SENDS_PER_HOUR) {
        throw new HttpsError(
          "resource-exhausted",
          "Trop de codes demandés. Réessayez dans une heure."
        );
      }
      tx.set(ref, {
        hash: hashCode(phone, code),
        purpose,
        uid: req.auth?.uid || null,
        expiresAt: now + CODE_TTL_MS,
        attempts: 0,
        lastSentAt: now,
        windowStart,
        sends: sends + 1,
      });
    });

    await sendWhatsApp(phone, code);
    return { ok: true };
  }
);

// ─── Vérification du code ───────────────────────────────────────

/** Consomme le code : lève une erreur si invalide, expiré ou épuisé. */
async function consumeCode(phone, code, purpose, uid) {
  const ref = db().collection("otp_codes").doc(phone);
  const ok = await db().runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data();
    if (!d || !d.hash || d.purpose !== purpose || (d.uid || null) !== (uid || null)) {
      throw new HttpsError("not-found", "Demandez un nouveau code.");
    }
    if (Date.now() > d.expiresAt) {
      tx.update(ref, { hash: null });
      throw new HttpsError(
        "deadline-exceeded",
        "Code expiré. Demandez un nouveau code."
      );
    }
    if (d.attempts >= MAX_ATTEMPTS) {
      tx.update(ref, { hash: null });
      throw new HttpsError(
        "resource-exhausted",
        "Trop d'essais. Demandez un nouveau code."
      );
    }
    const match = crypto.timingSafeEqual(
      Buffer.from(d.hash, "hex"),
      Buffer.from(hashCode(phone, code), "hex")
    );
    // Un code faux doit quand même enregistrer l'essai : on ne lève pas
    // l'erreur dans la transaction (elle annulerait l'écriture).
    tx.update(
      ref,
      match
        ? { hash: null, verifiedAt: Date.now() }
        : { attempts: d.attempts + 1 }
    );
    return match;
  });
  if (!ok) {
    throw new HttpsError(
      "permission-denied",
      "Code incorrect. Vérifiez le message WhatsApp reçu."
    );
  }
}

// ─── Nouveau mot de passe après vérification du code ────────────

exports.resetPasswordWithTicket = onCall(async (req) => {
  const phone = normalizePhone(req.data?.phone);
  const ticket = String(req.data?.ticket || "");
  const password = String(req.data?.password || "");
  if (password.length < 6) {
    throw new HttpsError(
      "invalid-argument",
      "Mot de passe : 6 caractères minimum."
    );
  }
  const ref = db().collection("otp_codes").doc(phone);
  const uid = await db().runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data() || {};
    const ok =
      /^[0-9a-f]{48}$/.test(ticket) &&
      d.ticketHash &&
      Date.now() <= d.ticketExpiresAt &&
      crypto.timingSafeEqual(
        Buffer.from(d.ticketHash, "hex"),
        Buffer.from(hashCode(phone, ticket), "hex")
      );
    if (!ok) {
      throw new HttpsError(
        "deadline-exceeded",
        "Vérification expirée. Recommencez « Mot de passe oublié »."
      );
    }
    tx.update(ref, { ticketHash: null, ticketUid: null });
    return d.ticketUid;
  });
  const user = await auth().getUser(uid);
  await auth().updateUser(uid, {
    password,
    email: loginEmail(phone),
    ...(user.phoneNumber ? {} : { phoneNumber: phone }),
  });
  await keepLegacyEmail(user, phone);
  return { ok: true };
});

/** Conserve l'ancien e-mail (comptes créés avant la connexion par numéro). */
async function keepLegacyEmail(user, phone) {
  if (!user.email || user.email === loginEmail(phone)) return;
  await db()
    .collection("users")
    .doc(user.uid)
    .set({ legacy_email: user.email }, { merge: true });
}

exports.verifyWhatsAppOtp = onCall(async (req) => {
  const { purpose, password, name } = req.data || {};
  checkPurpose(purpose);
  const phone = normalizePhone(req.data.phone);
  const code = String(req.data.code || "").trim();
  if (!/^\d{6}$/.test(code)) {
    throw new HttpsError("invalid-argument", "Entrez le code à 6 chiffres.");
  }
  if (purpose === "signup" && String(password || "").length < 6) {
    throw new HttpsError(
      "invalid-argument",
      "Mot de passe : 6 caractères minimum."
    );
  }
  const uid = req.auth?.uid;
  const user = await checkAccountState(phone, purpose, uid);
  await consumeCode(phone, code, purpose, uid);

  if (purpose === "signup") {
    await auth().createUser({
      phoneNumber: phone,
      email: loginEmail(phone),
      password,
      displayName: String(name || "").trim().slice(0, 80) || undefined,
    });
  } else if (purpose === "reset" && password) {
    // Compatibilité app ≤ 1.8.0 : mot de passe envoyé avec le code.
    if (String(password).length < 6) {
      throw new HttpsError(
        "invalid-argument",
        "Mot de passe : 6 caractères minimum."
      );
    }
    await auth().updateUser(user.uid, {
      password,
      email: loginEmail(phone),
      ...(user.phoneNumber ? {} : { phoneNumber: phone }),
    });
    await keepLegacyEmail(user, phone);
  } else if (purpose === "reset") {
    // Code bon : on délivre un ticket à usage unique (10 min) qui permet
    // ensuite de choisir le nouveau mot de passe (resetPasswordWithTicket).
    const ticket = crypto.randomBytes(24).toString("hex");
    await db()
      .collection("otp_codes")
      .doc(phone)
      .set(
        {
          ticketHash: hashCode(phone, ticket),
          ticketUid: user.uid,
          ticketExpiresAt: Date.now() + CODE_TTL_MS,
        },
        { merge: true }
      );
    return { ok: true, phone, ticket };
  } else {
    // L'identifiant devient le numéro : le mot de passe actuel du compte
    // sert désormais à la connexion « téléphone + mot de passe ».
    const me = await auth().getUser(uid);
    await auth().updateUser(uid, {
      phoneNumber: phone,
      email: loginEmail(phone),
    });
    await keepLegacyEmail(me, phone);
    await db()
      .collection("users")
      .doc(uid)
      .set({ phone, login_phone: phone }, { merge: true });
  }
  return { ok: true, phone };
});

// ─── Webhook WhatsApp : statuts de livraison ────────────────────
// À brancher dans l'app Meta : WhatsApp > Configuration > Webhook
// (URL de cette fonction + jeton WHATSAPP_VERIFY_TOKEN, champ « messages »).
// Les échecs de livraison (paiement, numéro sans WhatsApp, etc.) ne sont
// signalés par Meta que de cette façon.
const { onRequest } = require("firebase-functions/v2/https");
const VERIFY_TOKEN = defineSecret("WHATSAPP_VERIFY_TOKEN");

exports.whatsappWebhook = onRequest(
  { secrets: [VERIFY_TOKEN] },
  (req, res) => {
    if (req.method === "GET") {
      const ok =
        req.query["hub.mode"] === "subscribe" &&
        req.query["hub.verify_token"] === VERIFY_TOKEN.value();
      return ok
        ? res.status(200).send(req.query["hub.challenge"])
        : res.sendStatus(403);
    }
    for (const entry of req.body?.entry || []) {
      for (const change of entry.changes || []) {
        for (const st of change.value?.statuses || []) {
          const line = {
            status: st.status,
            to: String(st.recipient_id || "").replace(/\d(?=\d{4})/g, "*"),
            errors: st.errors,
          };
          if (st.status === "failed") console.error("WA delivery", line);
          else console.log("WA delivery", line);
        }
      }
    }
    res.sendStatus(200);
  }
);

// ─── Page d'aperçu partageable (Open Graph) ─────────────────────
//
// WhatsApp, Facebook et consorts n'exécutent pas JavaScript : pour qu'un
// lien partagé affiche photo + titre + description, il faut leur servir
// une page HTML contenant les balises Open Graph. Cette fonction rend
// cette page pour une annonce, puis redirige l'humain vers l'app.

const escapeHtml = (v) =>
  String(v || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");

/** Référence courte et lisible affichée dans le partage (ex. TT-4F9A2C). */
const shortRef = (id) =>
  "TT-" + String(id || "").replace(/[^a-zA-Z0-9]/g, "").slice(-6).toUpperCase();

const PLAY_URL =
  "https://play.google.com/store/apps/details?id=com.tictac.annonces";

exports.adPreview = onRequest(
  { region: "europe-west1", cors: true, invoker: "public" },
  async (req, res) => {
    const id = String(req.path || "").split("/").filter(Boolean).pop() || "";
    const base = `https://${req.hostname}`;
    const pageUrl = `${base}/adPreview/${encodeURIComponent(id)}`;

    let title = "Tic-Tac — Achetez & Vendez partout en RDC";
    let description =
      "Découvrez les petites annonces de Tic-Tac, votre place de marché 100% congolais.";
    let image = "";
    let price = "";
    let location = "";
    let ref = "";

    try {
      const snap = await db().collection("ads").doc(id).get();
      if (snap.exists) {
        const a = snap.data() || {};
        ref = shortRef(id);
        if (a.is_free) {
          price = "Gratuit";
        } else if (typeof a.price === "number") {
          const n = Math.round(a.price).toLocaleString("fr-FR");
          price = `${n} ${a.currency === "USD" ? "$" : "FC"}`;
          if (a.is_negotiable) price += " (négociable)";
        }
        location = a.location || a.city || "";
        const cat = a.category || "";
        title = `${a.title || "Annonce"} — ${location || "RDC"} — Réf. ${ref} | Tic-Tac`;
        const parts = [];
        if (cat) parts.push(cat);
        if (location) parts.push(location);
        if (price) parts.push(price);
        const head = parts.join(" · ");
        const body = String(a.description || "")
          .replace(/\s+/g, " ")
          .trim()
          .slice(0, 160);
        description = `${head}${head && body ? " — " : ""}${body ||
          "Découvrez cette annonce sur Tic-Tac et contactez le vendeur directement."}`;
        // Le document stocke les photos dans `photos[]` et la vignette
        // dans `image_url` (et non `images`/`image`).
        const imgs = Array.isArray(a.photos) ? a.photos : [];
        const first = a.image_url || (imgs.length ? imgs[0] : "");
        // Les data URI ne sont pas lisibles par les robots sociaux.
        if (typeof first === "string" && first.startsWith("http")) {
          image = first;
        }
      }
    } catch (e) {
      // On sert malgré tout une page générique plutôt qu'une erreur.
    }

    const safeTitle = escapeHtml(title);
    const safeDesc = escapeHtml(description);
    const safeImg = escapeHtml(image);

    res.set("Cache-Control", "public, max-age=300, s-maxage=600");
    res.status(200).send(`<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${safeTitle}</title>
<meta name="description" content="${safeDesc}">
<meta property="og:type" content="product">
<meta property="og:site_name" content="Tic-Tac">
<meta property="og:locale" content="fr_FR">
<meta property="og:title" content="${safeTitle}">
<meta property="og:description" content="${safeDesc}">
<meta property="og:url" content="${escapeHtml(pageUrl)}">
${safeImg ? `<meta property="og:image" content="${safeImg}">
<meta property="og:image:width" content="800">
<meta property="og:image:height" content="800">` : ""}
<meta name="twitter:card" content="${safeImg ? "summary_large_image" : "summary"}">
<meta name="twitter:title" content="${safeTitle}">
<meta name="twitter:description" content="${safeDesc}">
${safeImg ? `<meta name="twitter:image" content="${safeImg}">` : ""}
<style>
 body{margin:0;font-family:-apple-system,Roboto,"Segoe UI",sans-serif;
      background:#F5F7F5;color:#14281D;display:flex;min-height:100vh;
      align-items:center;justify-content:center;padding:24px}
 .card{background:#fff;border-radius:18px;max-width:420px;width:100%;
       overflow:hidden;box-shadow:0 6px 24px rgba(0,0,0,.08)}
 .ph{width:100%;aspect-ratio:1;object-fit:cover;display:block;background:#E8EEE9}
 .in{padding:18px 20px 22px}
 h1{font-size:18px;margin:0 0 6px;line-height:1.3}
 .meta{color:#5B6B60;font-size:13.5px;margin:0 0 10px}
 .price{color:#0E6B2D;font-weight:800;font-size:20px;margin:0 0 12px}
 .ref{display:inline-block;background:#EFF3F0;color:#5B6B60;font-size:11.5px;
      padding:3px 9px;border-radius:6px;margin-bottom:12px}
 p{font-size:14px;line-height:1.5;color:#3C4B42;margin:0 0 18px}
 a.btn{display:block;text-align:center;background:#0E6B2D;color:#fff;
       text-decoration:none;font-weight:700;padding:14px;border-radius:12px}
 a.btn2{display:block;text-align:center;background:#fff;color:#0E6B2D;
        text-decoration:none;font-weight:700;padding:13px;border-radius:12px;
        border:1.5px solid #0E6B2D;margin-top:10px}
 .brand{text-align:center;color:#5B6B60;font-size:12px;margin-top:14px}
</style>
</head>
<body>
 <div class="card">
  ${safeImg ? `<img class="ph" src="${safeImg}" alt="">` : ""}
  <div class="in">
   ${ref ? `<span class="ref">Réf. ${escapeHtml(ref)}</span>` : ""}
   <h1>${safeTitle}</h1>
   ${price ? `<div class="price">${escapeHtml(price)}</div>` : ""}
   ${location ? `<p class="meta">📍 ${escapeHtml(location)}</p>` : ""}
   <p>${safeDesc}</p>
   <a class="btn" id="open" href="tictac://annonce/${encodeURIComponent(id)}">Ouvrir dans l'application</a>
   <a class="btn2" href="${PLAY_URL}">Installer Tic-Tac</a>
   <div class="brand">Tic-Tac — Achetez &amp; Vendez partout en RDC</div>
  </div>
 </div>
<script>
(function () {
  // Les robots sociaux (WhatsApp, Facebook) ne doivent pas etre rediriges :
  // ils doivent lire les balises Open Graph pour composer l'apercu.
  var ua = navigator.userAgent || "";
  if (/bot|crawler|spider|facebookexternalhit|WhatsApp|Twitterbot|Slackbot/i.test(ua)) return;
  if (!/Android/i.test(ua)) return;

  var id = ${JSON.stringify(id)};
  var play = ${JSON.stringify(PLAY_URL)};

  // Intent Android : ouvre l'application si elle est installee,
  // sinon Android bascule de lui-meme vers la fiche Play Store.
  var intent = "intent://annonce/" + encodeURIComponent(id) +
    "#Intent;scheme=tictac;package=com.tictac.annonces;" +
    "S.browser_fallback_url=" + encodeURIComponent(play) + ";end";

  document.getElementById("open").setAttribute("href", intent);

  // Tentative automatique a l'arrivee, une seule fois.
  try {
    if (!sessionStorage.getItem("tt_tried")) {
      sessionStorage.setItem("tt_tried", "1");
      window.location.replace(intent);
    }
  } catch (e) {}
})();
</script>
</body>
</html>`);
  }
);
