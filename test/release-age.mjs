// SPDX-FileCopyrightText: The renovate-config Authors
// SPDX-License-Identifier: 0BSD

// Checks the release-age policy of the preset with Renovate's own preset resolver, package-rule
// matcher and release-age check, so glob semantics and defaults are Renovate's and not a guess.
//
//   npx --yes --package renovate@<version> -- node test/release-age.mjs [preset] [renovate dir]
//
// Without a directory it uses the renovate package whose CLI comes first on PATH, which is how
// `npx --package renovate@<version>` links it.
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { delimiter, dirname, join } from "node:path";
import { pathToFileURL } from "node:url";

const usage =
    "usage: npx --yes --package renovate@<version> -- node test/release-age.mjs [preset]\n" +
    "   or: node test/release-age.mjs <preset> <renovate package directory>";

function renovateDir() {
    for (const dir of (process.env.PATH ?? "").split(delimiter)) {
        const bin = join(dir, "renovate");
        if (!existsSync(bin)) continue;
        const target = realpathSync(bin);
        if (target.endsWith(join("renovate", "dist", "renovate.js"))) return dirname(dirname(target));
        return null;
    }
    return null;
}

const presetPath = process.argv[2] ?? "default.json";
const pkg = process.argv[3] ?? renovateDir();
if (!pkg || !existsSync(join(pkg, "dist", "util", "minimum-release-age.js"))) {
    console.error(usage);
    process.exit(2);
}
const load = (path) => import(pathToFileURL(join(pkg, "dist", path)).href);

const { getConfig } = await load("config/defaults.js");
const { resolveConfigPresets } = await load("config/presets/index.js");
const { getManagerConfig, applyDatasourceDefaultConfig } = await load("config/index.js");
const { mergeChildConfig } = await load("config/utils.js");
const { applyPackageRules } = await load("util/package-rules/index.js");
const { checkMinimumReleaseAge } = await load("util/minimum-release-age.js");

const preset = JSON.parse(readFileSync(presetPath, "utf8"));
const { config: resolved } = await resolveConfigPresets(preset);
const base = mergeChildConfig(getConfig(), resolved);

const hourAgo = new Date(Date.now() - 3600 * 1000).toISOString();
const cases = [
    ["first-party git-refs pin by URL", "regex", "git-refs", "https://github.com/metio/git-cliff-config", "digest", null, false, false],
    ["first-party submodule", "git-submodules", "git-refs", "https://github.com/metio/metio-hugo-theme.git", "digest", null, false, false],
    ["submodule hosted outside github.com/metio", "git-submodules", "git-refs", "https://codeberg.org/metio/metio-hugo-theme.git", "digest", null, false, false],
    ["first-party image", "helm-values", "docker", "ghcr.io/metio/jaas", "minor", hourAgo, false, false],
    ["first-party github release", "regex", "github-releases", "metio/jaas", "minor", hourAgo, false, false],
    ["look-alike owner keeps the soak", "regex", "git-refs", "https://github.com/metio-fork/git-cliff-config", "digest", null, true, false, "metio/git-cliff-config"],
    ["third-party image without timestamp ages in", "regex", "docker", "registry.k8s.io/kubectl", "minor", null, true, false],
    ["third-party image with fresh timestamp soaks", "regex", "docker", "docker.io/library/golang", "minor", hourAgo, true, true],
    ["third-party base image tag bump soaks", "dockerfile", "docker", "docker.io/library/golang", "minor", hourAgo, true, true],
    ["third-party base image digest skips the soak", "dockerfile", "docker", "gcr.io/distroless/static", "digest", null, false, false],
    ["third-party npm release soaks", "npm", "npm", "renovate", "minor", hourAgo, true, true],
];

let failed = 0;
for (const [name, manager, datasource, packageName, updateType, timestamp, soaks, pending, depName] of cases) {
    let config = getManagerConfig(base, manager);
    config = mergeChildConfig(config, { datasource, packageName, depName: depName ?? packageName, updateType });
    config = await applyDatasourceDefaultConfig(config);
    config = await applyPackageRules(config);
    // The branch worker falls back to timestamp-required when nothing sets the behaviour.
    const behaviour = config.minimumReleaseAgeBehaviour ?? "timestamp-required";
    const result = checkMinimumReleaseAge({ ...config, minimumReleaseAgeBehaviour: behaviour }, timestamp);
    const ok = result.minimumReleaseAgeMs > 0 === soaks && result.isPending === pending;
    if (!ok) failed++;
    console.log(
        `${ok ? "ok  " : "FAIL"} ${name}: minimumReleaseAge=${config.minimumReleaseAge ?? "none"} ` +
            `behaviour=${behaviour} soaks=${result.minimumReleaseAgeMs > 0} (want ${soaks}) ` +
            `pending=${result.isPending} (want ${pending})`,
    );
}
process.exit(failed ? 1 : 0);
