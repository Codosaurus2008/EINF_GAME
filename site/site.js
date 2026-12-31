// The big button is for the visitor's own computer. The newest version and the sizes come from online.json
// (written when the game is published).
const FILES = "https://github.com/Codosaurus2008/EINF_GAME/releases/latest/download/";
const OS = {
	windows: { name: "Windows", file: "Sunward-Windows.zip", needs: "Windows 10 or 11" },
	mac: { name: "Mac", file: "Sunward-Mac.zip", needs: "macOS 11 or newer" },
	linux: { name: "Linux", file: "Sunward-Linux.tar.gz", needs: "64 bits, Intel or AMD" },
};
const about = ((navigator.userAgentData && navigator.userAgentData.platform) || "") + " " + navigator.platform + " " + navigator.userAgent;
const touch = /Android|iPhone|iPad/i.test(about) || (/Mac/i.test(about) && navigator.maxTouchPoints > 1);
const mine = touch ? "windows" : /Mac/i.test(about) ? "mac" : /Linux|X11/i.test(about) ? "linux" : "windows";

const main = document.querySelector("[data-main]");
const facts = document.querySelector("[data-facts]");
main.href = FILES + OS[mine].file;
main.textContent = "Download for " + OS[mine].name;
facts.textContent = "Free. " + OS[mine].needs + ".";
document.querySelector("[data-others]").textContent = "Also for " + Object.keys(OS).filter((k) => k !== mine).map((k) => OS[k].name).join(" and ");
for (const d of document.querySelectorAll("[data-how]")) d.open = d.dataset.how === mine;

fetch("online.json", { cache: "no-cache" }).then((r) => r.json()).then((d) => {
	const sizes = d.sizes || { windows: d.size };
	const mb = (k) => Math.round(sizes[k] / 1e6) + " MB";
	facts.textContent = d.version ? "Free, version " + d.version + (sizes[mine] ? ", " + mb(mine) : "") + ". " + OS[mine].needs + "." : "The first version is being built. Come back in an hour.";
	for (const a of document.querySelectorAll("[data-os]")) {
		const k = a.dataset.os;
		if (sizes[k]) a.parentElement.querySelector(".facts").textContent = OS[k].needs + ", " + mb(k);
		else a.href = "https://github.com/Codosaurus2008/EINF_GAME/releases";
	}
	if (!sizes[mine]) main.href = "https://github.com/Codosaurus2008/EINF_GAME/releases";
}).catch(() => {});
