// Creates or updates the Uptime Kuma status page "glance", which the Glance
// widget reads. It holds every active monitor, grouped by its first tag.
// Run it again after adding or removing monitors. It changes no monitors.
//
//   docker cp scripts/kuma-status-page.js kuma:/tmp/
//   docker exec -it kuma node /tmp/kuma-status-page.js
const { createRequire } = require("module");
const readline = require("readline");
const { io } = createRequire(`${process.cwd()}/`)("socket.io-client");

const SLUG = "glance";

function ask(question, hidden = false) {
    return new Promise((resolve) => {
        const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
        rl.question(question, (answer) => {
            rl.close();
            if (hidden) console.log();
            resolve(answer.trim());
        });
        if (hidden) rl._writeToOutput = () => {};
    });
}

async function main() {
    const socket = io("http://localhost:3001", { transports: ["websocket"], reconnection: false });
    const call = (event, ...args) => socket.timeout(15000).emitWithAck(event, ...args);
    const check = (res, what) => {
        if (!res.ok) throw new Error(`${what}: ${res.msg}`);
        return res;
    };
    const monitorList = new Promise((resolve) => socket.once("monitorList", resolve));

    // Kuma ignores calls made before it has sent one of these
    const needsLogin = await new Promise((resolve, reject) => {
        socket.once("loginRequired", () => resolve(true));
        socket.once("autoLogin", () => resolve(false));
        socket.once("connect_error", reject);
        setTimeout(() => reject(new Error("No answer from Kuma")), 15000);
    });
    if (needsLogin) {
        const username = await ask("Kuma username: ");
        const password = await ask("Kuma password: ", true);
        let login = await call("login", { username, password, token: "" });
        if (login.tokenRequired) {
            login = await call("login", { username, password, token: await ask("2FA code: ") });
        }
        check(login, "Login failed");
    }

    const groups = {};
    const monitors = Object.values(await monitorList).filter((m) => m.active);
    for (const m of monitors.sort((a, b) => a.name.localeCompare(b.name))) {
        (groups[m.tags[0]?.name ?? "other"] ??= []).push({ id: m.id });
    }
    if (!monitors.length) throw new Error("No active monitors found");

    let page = await call("getStatusPage", SLUG);
    if (!page.ok) {
        check(await call("addStatusPage", "Glance", SLUG), "Could not create the page");
        page = check(await call("getStatusPage", SLUG), "Could not read the page");
    }
    const list = Object.keys(groups).sort().map((name) => ({ name, monitorList: groups[name] }));
    check(await call("saveStatusPage", SLUG, page.config, page.config.icon ?? "", list), "Could not save the page");

    for (const g of list) console.log(`${g.name}: ${g.monitorList.length} monitors`);
    console.log(`Done. See /status/${SLUG}`);
}

main().then(
    () => process.exit(0),
    (error) => {
        console.error(error.message);
        process.exit(1);
    }
);
