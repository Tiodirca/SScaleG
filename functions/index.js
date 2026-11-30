const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");

initializeApp();

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
const db = getFirestore();

const REGION = "southamerica-east1";
const MAX_REQUESTS_PER_USER_PER_DAY = 500;
const MAX_PDF_BYTES = 20 * 1024 * 1024;

const MODELS = {
  rapida: ["gemini-3.5-flash-lite", "gemini-3.8-flash"],
  precisa: ["gemini-3.8-flash", "gemini-3.5-flash-lite"],
};

const SYSTEM_INSTRUCTIONS = {
  observacoes:
    "Você é um classificador rigoroso de regras para escala de voluntários. Extraia todas as restrições explícitas, principalmente turno exclusivo, frequência por mês, dias indisponíveis e locais permitidos/proibidos. Não trate preferência como proibição. Não invente regras. Antes de responder, confira se cada regra do texto foi representada na chave JSON correta. Retorne somente JSON válido.",
  pdf:
    "Você extrai dados de escalas. Seja conservador: associe cada nome somente à data e à função comprovadas visualmente no PDF. Não invente dados. Retorne apenas JSON válido.",
};

function responderErro(res, status, codigo, mensagem) {
  return res.status(status).json({
    ok: false,
    codigo,
    mensagem,
  });
}

function limparJson(texto) {
  return String(texto || "")
    .replace(/^```json\s*/i, "")
    .replace(/^```\s*/, "")
    .replace(/\s*```$/, "")
    .trim();
}

async function registrarUsoDiario(uid) {
  const hoje = new Date().toISOString().slice(0, 10);
  const referencia = db.collection("_geminiApiUsage").doc(`${uid}_${hoje}`);
  const expira = new Date();
  expira.setUTCDate(expira.getUTCDate() + 30);

  return db.runTransaction(async (transacao) => {
    const snapshot = await transacao.get(referencia);
    const quantidadeAtual = snapshot.exists
      ? Number(snapshot.get("quantidade") || 0)
      : 0;

    if (quantidadeAtual >= MAX_REQUESTS_PER_USER_PER_DAY) {
      return false;
    }

    transacao.set(
      referencia,
      {
        uid,
        dia: hoje,
        quantidade: quantidadeAtual + 1,
        atualizadoEm: Timestamp.now(),
        expiraEm: Timestamp.fromDate(expira),
      },
      { merge: true },
    );

    return true;
  });
}

async function chamarModeloGemini({ modelo, prompt, tipo, pdfBase64 }) {
  const partes = [{ text: prompt }];
  if (tipo === "pdf") {
    partes.push({
      inlineData: {
        mimeType: "application/pdf",
        data: pdfBase64,
      },
    });
  }

  const thinkingLevel =
    modelo === "gemini-3.5-flash-lite" ? "MINIMAL" : "LOW";
  const timeoutMs = tipo === "pdf" ? 150000 : 45000;

  const resposta = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": GEMINI_API_KEY.value(),
      },
      body: JSON.stringify({
        systemInstruction: {
          parts: [{ text: SYSTEM_INSTRUCTIONS[tipo] }],
        },
        contents: [{ parts }],
        generationConfig: {
          responseMimeType: "application/json",
          maxOutputTokens: tipo === "pdf" ? 8192 : 2048,
          thinkingConfig: { thinkingLevel },
        },
      }),
      signal: AbortSignal.timeout(timeoutMs),
    },
  );

  const corpo = await resposta.json().catch(() => ({}));
  return { resposta, corpo };
}

async function gerarJsonComFallback({ estrategia, prompt, tipo, pdfBase64 }) {
  const modelos = MODELS[estrategia];
  let ultimaFalha = null;
  let totalTentativas = 0;

  for (let indice = 0; indice < modelos.length; indice += 1) {
    const modelo = modelos[indice];
    const maxTentativasNesteModelo = indice === 0 ? 2 : 1;

    for (let tentativa = 1; tentativa <= maxTentativasNesteModelo; tentativa += 1) {
      totalTentativas += 1;
      try {
        const { resposta, corpo } = await chamarModeloGemini({
          modelo,
          prompt,
          tipo,
          pdfBase64,
        });

        if (!resposta.ok) {
          ultimaFalha = {
            status: resposta.status,
            modelo,
            tentativa,
          };

          // Credencial inválida não será mascarada tentando outros modelos.
          if (resposta.status === 401 || resposta.status === 403) {
            const erro = new Error("A credencial Gemini foi recusada pelo Google.");
            erro.codigo = "GEMINI_CREDENTIAL_REJECTED";
            erro.status = resposta.status;
            throw erro;
          }

          // Quota 429 não é repetida no mesmo modelo: avança direto para o fallback.
          const temporario = [408, 429, 500, 502, 503, 504].includes(resposta.status);
          if (temporario && tentativa < maxTentativasNesteModelo && resposta.status !== 429) {
            await new Promise((resolve) => setTimeout(resolve, 900));
            continue;
          }
          break;
        }

        const partes = corpo?.candidates?.[0]?.content?.parts;
        const textoBruto = Array.isArray(partes)
          ? partes.map((parte) => parte?.text || "").join("\n").trim()
          : "";
        if (!textoBruto) {
          ultimaFalha = { status: 502, modelo, tentativa, motivo: "resposta vazia" };
          break;
        }

        let resultado;
        try {
          resultado = JSON.parse(limparJson(textoBruto));
        } catch (_erro) {
          ultimaFalha = { status: 502, modelo, tentativa, motivo: "JSON inválido" };
          break;
        }

        if (!resultado || typeof resultado !== "object" || Array.isArray(resultado)) {
          ultimaFalha = { status: 502, modelo, tentativa, motivo: "JSON não é objeto" };
          break;
        }

        return {
          resultado,
          textoBruto,
          modelo,
          tentativas: totalTentativas,
        };
      } catch (erro) {
        if (erro?.codigo === "GEMINI_CREDENTIAL_REJECTED") throw erro;
        ultimaFalha = {
          status: erro?.name === "TimeoutError" || erro?.name === "AbortError" ? 504 : 502,
          modelo,
          tentativa,
          motivo: erro?.name || "falha de comunicação",
        };
        // Timeout/falha de rede: não repete o mesmo pedido, tenta o modelo alternativo.
        break;
      }
    }
  }

  const erro = new Error("Todos os modelos Gemini falharam ou estão indisponíveis.");
  erro.codigo = "GEMINI_UNAVAILABLE";
  erro.status = ultimaFalha?.status || 503;
  erro.ultimaFalha = ultimaFalha;
  throw erro;
}

exports.consultarGemini = onRequest(
  {
    region: REGION,
    timeoutSeconds: 240,
    memory: "1GiB",
    maxInstances: 5,
    concurrency: 5,
    cors: true,
    secrets: [GEMINI_API_KEY],
  },
  async (req, res) => {
    res.set("Cache-Control", "no-store");

    if (req.method !== "POST") {
      return responderErro(res, 405, "METODO_INVALIDO", "Use uma solicitação POST.");
    }

    const autorizacao = req.get("authorization") || "";
    if (!autorizacao.startsWith("Bearer ")) {
      return responderErro(res, 401, "NAO_AUTENTICADO", "Autenticação obrigatória.");
    }

    let usuario;
    try {
      usuario = await getAuth().verifyIdToken(autorizacao.substring(7));
    } catch (_erro) {
      return responderErro(res, 401, "TOKEN_INVALIDO", "Sessão Firebase inválida. Entre novamente.");
    }

    const body = req.body || {};
    const tipo = body.tipo;
    const estrategia = body.estrategia;
    const prompt = body.prompt;
    const pdfBase64 = body.pdfBase64;

    if (!Object.prototype.hasOwnProperty.call(SYSTEM_INSTRUCTIONS, tipo)) {
      return responderErro(res, 400, "TIPO_INVALIDO", "Tipo de solicitação inválido.");
    }
    if (!Object.prototype.hasOwnProperty.call(MODELS, estrategia)) {
      return responderErro(res, 400, "ESTRATEGIA_INVALIDA", "Estratégia de modelo inválida.");
    }
    if (typeof prompt !== "string" || !prompt.trim() || prompt.length > 60000) {
      return responderErro(res, 400, "PROMPT_INVALIDO", "O texto enviado para análise é inválido ou muito longo.");
    }

    if (tipo === "pdf") {
      if (typeof pdfBase64 !== "string" || !pdfBase64.trim()) {
        return responderErro(res, 400, "PDF_AUSENTE", "O conteúdo do PDF não foi recebido.");
      }
      const bytesEstimados = Math.floor((pdfBase64.length * 3) / 4);
      if (bytesEstimados > MAX_PDF_BYTES) {
        return responderErro(res, 413, "PDF_MUITO_GRANDE", "O PDF excede o limite de 20 MB.");
      }
    } else if (pdfBase64 !== undefined) {
      return responderErro(res, 400, "PDF_NAO_PERMITIDO", "Não envie PDF nesta operação.");
    }

    try {
      const usoPermitido = await registrarUsoDiario(usuario.uid);
      if (!usoPermitido) {
        return responderErro(
          res,
          429,
          "LIMITE_DIARIO_ATINGIDO",
          "O limite diário de consultas Gemini deste usuário foi atingido. Tente novamente amanhã.",
        );
      }
    } catch (erro) {
      console.error("Falha ao registrar limite de uso Gemini:", erro?.message || erro);
      return responderErro(res, 503, "CONTROLE_DE_USO_INDISPONIVEL", "Não foi possível validar o limite de uso. Tente novamente.");
    }

    try {
      const retorno = await gerarJsonComFallback({
        estrategia,
        prompt,
        tipo,
        pdfBase64: tipo === "pdf" ? pdfBase64 : undefined,
      });

      return res.status(200).json({
        ok: true,
        resultado: retorno.resultado,
        textoBruto: retorno.textoBruto,
        modelo: retorno.modelo,
        tentativas: retorno.tentativas,
      });
    } catch (erro) {
      if (erro?.codigo === "GEMINI_CREDENTIAL_REJECTED") {
        console.error("A chave Gemini configurada no Secret Manager foi recusada.");
        return responderErro(res, 502, erro.codigo, "A credencial Gemini configurada no servidor foi recusada. Confira o segredo no Secret Manager.");
      }

      console.error("Falha ao consultar Gemini:", {
        codigo: erro?.codigo || "ERRO_GEMINI",
        status: erro?.status,
        ultimaFalha: erro?.ultimaFalha,
      });
      return responderErro(
        res,
        502,
        erro?.codigo || "GEMINI_UNAVAILABLE",
        "O Gemini não conseguiu concluir a análise. O aplicativo poderá usar a interpretação local.",
      );
    }
  },
);
