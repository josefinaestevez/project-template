// Prints a Markdown table of Lighthouse scores per page from .lighthouse/reports.
// Shows the same aggregate the assertions use (median run) and reads the
// minimums from lighthouserc.json. In GitHub Actions it also writes the table
// to the job summary.
import { appendFileSync, readFileSync } from "node:fs";

const readJson = (path) => JSON.parse(readFileSync(path, "utf8"));

const { assertions } = readJson("lighthouserc.json").ci.assert;
const manifest = readJson(".lighthouse/reports/manifest.json");

const labels = {
  performance: "Performance",
  accessibility: "Accessibility",
  "best-practices": "Best practices",
  seo: "SEO",
};
const categories = Object.entries(labels).map(([key, label]) => ({
  key,
  label,
  min: Math.round(assertions[`categories:${key}`][1].minScore * 100),
}));

const cell = (score, min) => {
  if (score === null || score === undefined) return "n/a";
  const value = Math.round(score * 100);
  return value >= min ? `${value}` : `**${value}** ❌`;
};

// Pages are listed without the base path set by lighthouse.sh (BASE_PATH).
const basePath = (process.env.BASE_PATH ?? "/").replace(/\/$/, "");

const rows = manifest
  .filter((run) => run.isRepresentativeRun)
  .map((run) => {
    const page = new URL(run.url).pathname.replace(basePath, "") || "/";
    const scores = categories.map(({ key, min }) => cell(run.summary[key], min));
    return `| \`${page}\` | ${scores.join(" | ")} |`;
  });

const table = [
  "## Lighthouse scores",
  "",
  `| Page | ${categories.map(({ label, min }) => `${label} (≥ ${min})`).join(" | ")} |`,
  `| --- | ${categories.map(() => "---").join(" | ")} |`,
  ...rows,
  "",
].join("\n");

console.log(table);
if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, table);
}
