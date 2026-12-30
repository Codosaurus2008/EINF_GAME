// The newest version and its size come from online.json (written when the game is published).
fetch("online.json", { cache: "no-cache" }).then((r) => r.json()).then((d) => {
	const parts = ["Free"];
	if (d.version) parts.push("version " + d.version);
	if (d.size) parts.push(Math.round(d.size / 1e6) + " MB");
	for (const p of document.querySelectorAll("[data-facts]")) {
		p.textContent = d.version ? parts.join(", ") + ". Windows 10 or 11." : "The first version is being built. Come back in an hour.";
	}
	if (!d.version) for (const a of document.querySelectorAll(".get")) a.href = "https://github.com/Codosaurus2008/EINF_GAME/releases";
}).catch(() => {});
