(function () {
  const { registerCommand } = vendetta.commands;
  const { storage } = vendetta.plugin;
  const { findByProps } = vendetta.metro;
  const { React, ReactNative } = vendetta.metro.common;
  const { useProxy } = vendetta.storage;

  storage.key ??= "";
  storage.base ??= "";
  storage.lang ??= "fr";

  let unregs = [];

  const norm = (t) =>
    String(t || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").trim();

  async function searchMods(game) {
    const sep = storage.base.includes("?") ? "&" : "?";
    const url =
      storage.base + sep +
      "key=" + encodeURIComponent(storage.key) +
      "&lang=" + encodeURIComponent(storage.lang);
    const res = await fetch(url);
    if (!res.ok) throw new Error("HTTP " + res.status);
    const data = await res.json();
    const list = Array.isArray(data) ? data : data.mods || data.results || [];
    const q = norm(game);
    return list.filter((m) => norm(m.game).includes(q) || norm(m.title).includes(q));
  }

  function format(game, mods) {
    if (!mods.length) return `Aucun mod trouvé pour « ${game} ».`;
    return mods
      .slice(0, 15)
      .map((m) => {
        const pu = m.page_url;
        const link =
          (typeof pu === "string" ? pu : pu && (pu[storage.lang] || pu.en || pu.fr)) || "";
        return `[**${m.title}**](${link})`;
      })
      .join("\n")
      .slice(0, 1990);
  }

  function Field(props) {
    const { View, Text, TextInput } = ReactNative;
    return React.createElement(
      View,
      { style: { padding: 12 } },
      React.createElement(Text, { style: { color: "#fff", marginBottom: 6 } }, props.label),
      React.createElement(TextInput, {
        defaultValue: storage[props.k],
        placeholder: props.placeholder,
        placeholderTextColor: "#888",
        autoCapitalize: "none",
        autoCorrect: false,
        onChangeText: (v) => (storage[props.k] = v.trim()),
        style: { color: "#fff", backgroundColor: "#2b2d31", padding: 10, borderRadius: 8 },
      })
    );
  }

  function Settings() {
    useProxy(storage);
    return React.createElement(
      ReactNative.ScrollView,
      null,
      React.createElement(Field, { label: "URL de l'API", k: "base", placeholder: "https://site/api/" }),
      React.createElement(Field, { label: "Clé API", k: "key", placeholder: "bart_..." }),
      React.createElement(Field, { label: "Langue (fr / en)", k: "lang", placeholder: "fr" })
    );
  }

  const opt = (name, description, type, required) => ({
    name, displayName: name, description, displayDescription: description, required, type,
  });

  return {
    onLoad() {
      const messages = findByProps("sendBotMessage");
      const actions = findByProps("sendMessage", "receiveMessage");
      const reply = (ctx, text) => {
        if (messages?.sendBotMessage) messages.sendBotMessage(ctx.channel.id, text);
        else return { content: text };
      };
      const base = { applicationId: "-1", inputType: 1, type: 1 };

      const send = (ctx, text, pub) => {
        if (pub && actions?.sendMessage) {
          try {
            actions.sendMessage(ctx.channel.id, {
              content: text, tts: false, invalidEmojis: [], validNonShortcutEmojis: [],
            }, undefined, {});
            return;
          } catch (e) {
            text = "Envoi impossible : " + (e?.message || e);
          }
        }
        return reply(ctx, text);
      };

      unregs.push(
        registerCommand({
          ...base,
          name: "mod",
          displayName: "mod",
          description: "Cherche un mod",
          displayDescription: "Cherche un mod",
          options: [
            opt("game", "Nom du jeu", 3, true),
            opt("send", "true = envoyer dans le salon (sinon visible que par toi)", 5, false),
          ],
          execute: async (args, ctx) => {
            const game = args.find((a) => a.name === "game")?.value;
            const pub = args.find((a) => a.name === "send")?.value === true;
            let text;
            if (!storage.key || !storage.base) {
              text = "Configure l'API dans les paramètres du plugin.";
            } else {
              try {
                text = format(game, await searchMods(game));
              } catch (e) {
                text = "Erreur API : " + (e?.message || e);
              }
            }
            return send(ctx, text, pub);
          },
        })
      );
    },
    onUnload() {
      unregs.forEach((u) => u?.());
      unregs = [];
    },
    settings: Settings,
  };
})();
