import { execSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

execSync("npm run build:auth", {
    cwd: path.join(import.meta.dirname, ".."),
    env: { ...process.env, NEXT_PUBLIC_ENTE_IS_EXTENSION: "1" },
    stdio: "inherit",
});

const appDir = path.join(import.meta.dirname, "../apps/auth");
const extensionDir = path.join(appDir, "dist", "extension");
fs.rmSync(extensionDir, { recursive: true, force: true });
fs.mkdirSync(path.dirname(extensionDir), { recursive: true });
fs.renameSync(path.join(appDir, "out"), extensionDir);

fs.renameSync(
    path.join(extensionDir, "_next"),
    path.join(extensionDir, "next"),
);
fs.rmSync(path.join(extensionDir, "_headers"), { force: true });
fs.rmSync(path.join(extensionDir, "_redirects"), { force: true });

for (const entry of fs.readdirSync(extensionDir, {
    recursive: true,
    withFileTypes: true,
})) {
    if (!entry.isFile() || !/\.(html|js|css)$/.test(entry.name)) continue;
    const file = path.join(entry.parentPath, entry.name);
    const text = fs.readFileSync(file, "utf8");
    if (text.includes("/_next/"))
        fs.writeFileSync(file, text.replaceAll("/_next/", "/next/"));
}

fs.cpSync(path.join(appDir, "extension"), extensionDir, { recursive: true });

const popup = path.join(extensionDir, "auth.html");
fs.writeFileSync(
    popup,
    fs
        .readFileSync(popup, "utf8")
        .replace(
            "<head>",
            "<head><style>html,body{width:400px;height:600px;margin:0}</style>",
        ),
);
