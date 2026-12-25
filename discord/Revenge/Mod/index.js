(function () {
  const { registerCommand } = vendetta.commands;
  const { storage } = vendetta.plugin;
  const { findByProps } = vendetta.metro;
  const { React, ReactNative } = vendetta.metro.common;
  const { Forms } = vendetta.ui.components;
  const { useProxy } = vendetta.storage;

  storage.key ??= "";
  storage.base ??= "";
  storage.lang ??= "fr";

  let unregister;

  async function searchMods(game) {
    const url =
      storage.base +
      "?key=" + encodeURIComponent(storage.key) +
      "&lang=" + encodeURIComponent(storage.lang);
    const res = await fetch(url);
    if (!res.ok) throw new Error("HTTP " + res.status);
    const data = await res.json();
    const list = Array.isArray(data) ? data : data.mods || data.results || [];
    const norm = (t) =>
      String(t || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").trim();
    const q = norm(game);
    return list.filter((m) => norm(m.game).includes(q) || norm(m.title).includes(q));
  }

  function format(game, mods) {
    if (!mods.length) return `Aucun mod trouvé pour « ${game} ».`;
    return mods
      .slice(0, 15)
      .map((m) => {
        const link =
          (m.page_url && (m.page_url[storage.lang] || m.page_url.en)) ||
          m.download_url ||
          "";
        return `[**${m.title}**](${link})`;
      })
      .join("\n")
      .slice(0, 1990);
  }

  function Settings() {
    useProxy(storage);
    const { FormInput } = Forms;
    return React.createElement(
      ReactNative.ScrollView,
      null,
      React.createElement(FormInput, {
        title: "Clé API",
        value: storage.key,
        placeholder: "bart_...",
        onChange: (v) => (storage.key = v.trim()),
      }),
      React.createElement(FormInput, {
        title: "URL de l'API (ex: https://site/api/)",
        value: storage.base,
        onChange: (v) => (storage.base = v.trim()),
      }),
      React.createElement(FormInput, {
        title: "Langue (fr / en)",
        value: storage.lang,
        onChange: (v) => (storage.lang = v.trim()),
      })
    );
  }

  return {
    onLoad() {
      const messages = findByProps("sendBotMessage");
      const actions = findByProps("sendMessage", "receiveMessage");
      unregister = registerCommand({
        name: "mod",
        displayName: "mod",
        description: "Cherche un mod sur bart_2216 Modding",
        displayDescription: "Cherche un mod sur bart_2216 Modding",
        options: [
          {
            name: "game",
            displayName: "game",
            description: "Nom du jeu",
            displayDescription: "Nom du jeu",
            required: true,
            type: 3,
          },
          {
            name: "send",
            displayName: "send",
            description: "Envoyer le résultat dans le salon (sinon visible que par toi)",
            displayDescription: "Envoyer le résultat dans le salon",
            required: false,
            type: 5,
          },
        ],
        applicationId: "-1",
        inputType: 1,
        type: 1,
        execute: async (args, ctx) => {
          const game = args.find((a) => a.name === "game")?.value;
          const send = args.find((a) => a.name === "send")?.value;
          let text;
          if (!storage.key || !storage.base) {
            text = "Configure l'URL et la clé API dans les paramètres du plugin.";
          } else {
            try {
              text = format(game, await searchMods(game));
            } catch (e) {
              text = "Erreur API : " + (e?.message || e);
            }
          }
          if (send) {
            if (actions?.sendMessage) {
              actions.sendMessage(ctx.channel.id, { content: text, invalidEmojis: [], tts: false });
              return;
            }
            return { content: text };
          }
          if (messages?.sendBotMessage) messages.sendBotMessage(ctx.channel.id, text);
          else return { content: text };
        },
      });
    },
    onUnload() {
      unregister?.();
    },
    settings: Settings,
  };
})();
