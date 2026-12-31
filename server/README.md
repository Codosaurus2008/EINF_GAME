# Putting Sunward online

GitHub shows the website and offers the download. A small server at Cloudflare (free plan) connects the friends.
Everything runs by itself (`.github/workflows/publish.yml`) - these things have to be done once, by hand:

1. **Website** - github.com/Codosaurus2008/EINF_GAME > Settings > Pages > Build and deployment > Source: **GitHub Actions**.
2. **Push** the project. Under *Actions* you see "Publish Sunward" at work: it builds the game for Windows, Mac and Linux, starts
   each one once on a computer of its kind and puts them under *Releases*. The first time takes longest.
   The website is then at <https://codosaurus2008.github.io/EINF_GAME/>.
3. **Friends** - make a free account at dash.cloudflare.com and open *Workers & Pages* once.
   - *Account ID*: shown on that page. *API token*: My Profile > API Tokens > Create Token > template **Edit Cloudflare Workers**.
   - In GitHub: Settings > Secrets and variables > Actions > New repository secret, twice:
     `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN`. Never write them into a file: the repository is public.
   - Actions > Publish Sunward > **Run workflow**.

## A new version

Raise `config/version` in `project.godot` (1.0.0 > 1.0.1) and push. Players see a note in the game that a new version is there.

## Trying the server on your own computer

`npm install`, `npm run dev`, and in a second window `npm test`. To let the game talk to it, start Godot with the environment
variable `SUNWARD_RADIO=http://127.0.0.1:8787`.

## What it stores

Call sign, a random code and the hash of a random key per player; freed planets, number of creatures, the strongest creature,
the team for friends; friendships, torches (one day), messages (six ready-made ones), results of fights (30 days).
"Leave the radio" in the game deletes all of it.
